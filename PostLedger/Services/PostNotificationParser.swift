import Foundation
import SwiftData

/// Parsed representation of a Taiwan Post 「行動郵局」 notification.
struct ParsedPostNotification: Sendable, Equatable {
    let kind: TransactionKind
    let amount: Double
    let date: Date
    let merchant: String
    let accountTail: String?
    let suggestedCategory: String
    let suggestedIcon: String
    let isTransport: Bool
    let rawText: String
}

/// Result of persisting a parsed notification into the Bank wallet.
struct PostImportOutcome {
    let record: TransactionRecord
    let wasDuplicate: Bool
}

/// Parses Taiwan Post 「行動郵局」 push notifications into structured bank transactions.
struct PostNotificationParser: Sendable {
    private static let incomeKeywords: [String] = [
        "轉入", "存入", "入帳", "匯入", "薪資", "薪水", "獎金",
        "利息", "退款", "退費", "退刷", "撥入", "發放", "收款", "入款"
    ]

    private static let expenseKeywords: [String] = [
        "轉出", "扣款", "消費", "提款", "提領", "支付", "付款",
        "刷卡", "VISA", "金融卡", "台灣Pay", "台灣PAY", "街口",
        "LINE Pay", "一卡通MONEY", "繳費", "手續費", "匯出", "支出", "扣繳"
    ]

    static func parse(title: String?, body: String, receivedAt: Date = .now) -> ParsedPostNotification? {
        let cleanTitle = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let combined = [cleanTitle, cleanBody].filter { !$0.isEmpty }.joined(separator: " ")
        guard !combined.isEmpty else { return nil }

        guard let amount = extractAmount(from: combined), amount > 0 else {
            return nil
        }

        let kind = inferKind(from: combined)
        let parsedDate = extractDate(from: combined) ?? receivedAt
        let accountTail = extractAccountTail(from: combined)
        let merchant = extractMerchant(from: combined, kind: kind)
        let suggestion = inferCategory(from: combined, kind: kind)

        return ParsedPostNotification(
            kind: kind,
            amount: amount,
            date: parsedDate,
            merchant: merchant,
            accountTail: accountTail,
            suggestedCategory: suggestion.name,
            suggestedIcon: suggestion.icon,
            isTransport: suggestion.isTransport,
            rawText: combined
        )
    }

    /// Parses and inserts a Bank wallet transaction, avoiding duplicate imports within 120 seconds.
    @MainActor
    static func importNotification(
        title: String?,
        body: String,
        receivedAt: Date = .now,
        in context: ModelContext
    ) -> PostImportOutcome? {
        guard let parsed = parse(title: title, body: body, receivedAt: receivedAt) else {
            return nil
        }

        let rawOptional: String? = parsed.rawText
        let descriptor = FetchDescriptor<TransactionRecord>(
            predicate: #Predicate<TransactionRecord> { record in
                record.rawNotificationText == rawOptional
            },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        if let existing = try? context.fetch(descriptor).first,
           abs(existing.date.timeIntervalSince(parsed.date)) <= 120 {
            return PostImportOutcome(record: existing, wasDuplicate: true)
        }

        // Resolve target Bank account (prefer shortcut-designated visible bank; auto-create "中華郵政" if user hasn't added any bank yet).
        let wallets = (try? context.fetch(FetchDescriptor<WalletAccount>(
            sortBy: [SortDescriptor(\.createdAt)]
        ))) ?? []
        let bankWallets = wallets.filter { $0.walletType == .bank }
        let targetBank: WalletAccount
        if let preferred = bankWallets.first(where: { $0.showsOnDashboard && $0.receivesPostShortcut })
            ?? bankWallets.first(where: { $0.showsOnDashboard })
            ?? bankWallets.first {
            if !preferred.showsOnDashboard {
                preferred.isVisibleOnDashboard = true
            }
            targetBank = preferred
        } else {
            let created = WalletAccount(
                walletType: .bank,
                name: "中華郵政",
                initialBalance: 0,
                isVisibleOnDashboard: true,
                isShortcutTarget: true,
                sortOrder: 0
            )
            context.insert(created)
            targetBank = created
        }

        // Match against user's current CategoryItem list so custom icons/transport flags are respected.
        let categories = (try? context.fetch(FetchDescriptor<CategoryItem>())) ?? []
        let matchedCat = categories.first(where: { $0.name == parsed.suggestedCategory })

        let notePrefix = parsed.accountTail.map { "帳號末碼 \($0)" } ?? "行動郵局自動匯入"
        let record = TransactionRecord(
            walletType: .bank,
            kind: parsed.kind,
            amount: parsed.amount,
            date: parsed.date,
            categoryName: matchedCat?.name ?? parsed.suggestedCategory,
            categoryIcon: matchedCat?.icon ?? parsed.suggestedIcon,
            isTransport: matchedCat?.isTransport ?? parsed.isTransport,
            note: notePrefix,
            merchant: parsed.merchant,
            source: .postShortcut,
            rawNotificationText: parsed.rawText,
            needsReview: true,
            walletAccountID: targetBank.id,
            walletNameSnapshot: targetBank.name
        )
        context.insert(record)
        try? context.save()
        return PostImportOutcome(record: record, wasDuplicate: false)
    }

    // MARK: - Field Extractors

    static func extractAmount(from text: String) -> Double? {
        let patterns: [String] = [
            #"(?:新[臺台]幣|NTD|NT\$|\$)\s*([+-]?\d{1,3}(?:,\d{3})*(?:\.\d{1,2})?|[+-]?\d+(?:\.\d{1,2})?)\s*元?"#,
            #"(?:金額|消費|轉入|存入|入帳|匯入|轉出|扣款|提款|提領|付款|支付)[：:\s]*([+-]?\d{1,3}(?:,\d{3})*(?:\.\d{1,2})?|[+-]?\d+(?:\.\d{1,2})?)\s*元?"#,
            #"([+-]?\d{1,3}(?:,\d{3})+|\d+)\s*元"#
        ]

        for pattern in patterns {
            if let match = firstCapture(pattern: pattern, in: text) {
                let normalized = match
                    .replacingOccurrences(of: ",", with: "")
                    .replacingOccurrences(of: "+", with: "")
                    .replacingOccurrences(of: "-", with: "")
                if let value = Double(normalized), value > 0 {
                    return value
                }
            }
        }
        return nil
    }

    static func inferKind(from text: String) -> TransactionKind {
        let lower = text.lowercased()
        let hasIncome = incomeKeywords.contains { lower.contains($0.lowercased()) }
        let hasExpense = expenseKeywords.contains { lower.contains($0.lowercased()) }

        if hasIncome && !hasExpense {
            return .income
        }
        if hasExpense && !hasIncome {
            return .expense
        }
        if hasIncome && hasExpense {
            let firstIncomeIdx = incomeKeywords.compactMap { lower.range(of: $0.lowercased())?.lowerBound }.min()
            let firstExpenseIdx = expenseKeywords.compactMap { lower.range(of: $0.lowercased())?.lowerBound }.min()
            if let i = firstIncomeIdx, let e = firstExpenseIdx {
                return i < e ? .income : .expense
            }
        }

        if firstCapture(pattern: #"(?:NTD|NT\$|新[臺台]幣|金額[：:\s]*)\s*(\+)\d"#, in: text) != nil {
            return .income
        }
        return .expense
    }

    static func extractDate(from text: String) -> Date? {
        let patterns: [(String, String)] = [
            (#"(\d{4}/\d{1,2}/\d{1,2}\s+\d{1,2}:\d{2}(?::\d{2})?)"#, "yyyy/MM/dd HH:mm:ss"),
            (#"(\d{4}/\d{1,2}/\d{1,2}\s+\d{1,2}:\d{2})"#, "yyyy/MM/dd HH:mm"),
            (#"(\d{4}-\d{1,2}-\d{1,2}\s+\d{1,2}:\d{2})"#, "yyyy-MM-dd HH:mm")
        ]

        for (pattern, format) in patterns {
            if let captured = firstCapture(pattern: pattern, in: text) {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.timeZone = .current
                formatter.dateFormat = format
                if let date = formatter.date(from: captured) {
                    return date
                }
            }
        }
        return nil
    }

    static func extractAccountTail(from text: String) -> String? {
        let patterns = [
            #"(?:帳號|帳戶|局帳號|卡號)[^\d]{0,6}[*＊xX]*(\d{4,5})"#,
            #"[*＊]{2,}(\d{4,5})"#
        ]
        for pattern in patterns {
            if let tail = firstCapture(pattern: pattern, in: text) {
                return tail
            }
        }
        return nil
    }

    static func extractMerchant(from text: String, kind: TransactionKind) -> String {
        let merchantPatterns = [
            #"(?:特約商店|商店|商家|消費地點|摘要|備註|說明)[：:\s]*([^\n，,。()（）]{2,28})"#
        ]
        for pattern in merchantPatterns {
            if let captured = firstCapture(pattern: pattern, in: text) {
                return captured.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        let knownMerchants = [
            "台灣中油", "中油", "台塑石油", "全國加油",
            "台灣高鐵", "高鐵", "台鐵", "臺鐵", "台北捷運", "高雄捷運", "淡海輕軌", "高雄輕軌", "悠遊卡", "一卡通",
            "台灣電力", "台電", "中華電信", "台灣大哥大", "遠傳",
            "7-ELEVEN", "7-11", "全家", "萊爾富", "OK超商",
            "全聯", "家樂福", "好市多", "Costco",
            "50嵐", "迷客夏", "清心福全", "麻古", "星巴克", "可不可", "得正", "路易莎",
            "Uber", "55688", "台灣Pay", "LINE Pay", "街口支付"
        ]
        for item in knownMerchants where text.localizedCaseInsensitiveContains(item) {
            return item
        }

        return kind == .income ? "行動郵局入帳" : "行動郵局交易"
    }

    static func inferCategory(
        from text: String,
        kind: TransactionKind
    ) -> (name: String, icon: String, isTransport: Bool) {
        if kind == .income {
            if text.contains("薪") { return ("薪資／獎金", "banknote.fill", false) }
            if text.contains("息") { return ("利息／投資", "chart.line.uptrend.xyaxis", false) }
            if text.contains("退") { return ("退款／退費", "arrow.uturn.backward.circle.fill", false) }
            if text.contains("中獎") { return ("發票中獎", "sparkles", false) }
            return ("其他收入", "plus.circle.fill", false)
        }

        let rules: [(keywords: [String], name: String, icon: String, isTransport: Bool)] = [
            (["中油", "台塑", "全國加油", "加油", "油費", "山隆"], "油費", "fuelpump.fill", true),
            (["高鐵", "台灣高鐵", "THSR"], "高鐵", "train.side.front.car", true),
            (["台鐵", "臺鐵", "火車"], "台鐵", "train.side.rear.car", true),
            (["捷運", "北捷", "高捷", "桃捷", "中捷"], "捷運", "tram.fill.tunnel", true),
            (["輕軌", "淡海輕軌", "安坑輕軌", "高雄輕軌"], "輕軌", "tram.fill", true),
            (["公車", "客運", "統聯", "國光", "和欣", "葛瑪蘭", "悠遊卡", "一卡通", "車票"], "公車／客運", "bus.fill", true),
            (["停車", "eTag", "遠通", "過路費"], "停車／過路費", "parkingsign.circle.fill", true),
            (["Uber", "55688", "GoShare", "iRent", "WeMo", "計程車", "yoxi"], "計程車／共享運具", "car.fill", true),
            (["台電", "電力", "電費"], "電費", "bolt.fill", false),
            (["水費", "自來水", "瓦斯", "天然氣"], "水費／瓦斯費", "drop.fill", false),
            (["中華電信", "台灣大哥大", "遠傳", "電信", "網路"], "電信／網路費", "wifi", false),
            (["50嵐", "迷客夏", "清心", "麻古", "星巴克", "可不可", "得正", "手搖", "路易莎", "茶湯會", "龜記", "CoCo"], "飲料費", "cup.and.saucer.fill", false),
            (["早餐", "美而美", "拉亞", "麥味登", "永和豆漿"], "早餐費", "sunrise.fill", false),
            (["便當", "午餐", "自助餐"], "午餐費", "sun.max.fill", false),
            (["晚餐", "宵夜"], "晚餐費", "moon.stars.fill", false),
            (["全聯", "家樂福", "好市多", "Costco", "寶雅", "屈臣氏", "康是美"], "日用品", "cart.fill", false),
            (["手續費", "跨行", "稅"], "手續費／稅金", "doc.plaintext.fill", false)
        ]

        for rule in rules {
            if rule.keywords.contains(where: { text.localizedCaseInsensitiveContains($0) }) {
                return (rule.name, rule.icon, rule.isTransport)
            }
        }
        return ("其他支出", "ellipsis.circle.fill", false)
    }

    private static func firstCapture(pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges >= 2,
              let captureRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[captureRange])
    }
}
