import Foundation
import SwiftData

/// Parsed representation of a Taiwan bank push notification
/// (行動郵局 / 中國信託 Home Bank / 永豐銀行 & DAWHO).
struct ParsedPostNotification: Sendable, Equatable {
    let detectedBank: SupportedShortcutBank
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

/// Result of persisting a parsed notification into the matched Bank wallet.
struct PostImportOutcome {
    let record: TransactionRecord
    let wasDuplicate: Bool
    let matchedSubscriptionName: String?
}

/// Parses Taiwan bank push notifications (行動郵局、中國信託、永豐銀行／DAWHO) into structured bank transactions.
struct PostNotificationParser: Sendable {
    private static let refundIncomeKeywords: [String] = [
        "退刷", "退款", "退費", "刷退"
    ]

    private static let incomeKeywords: [String] = [
        "轉入", "存入", "入帳", "匯入", "薪資", "薪水", "薪轉", "獎金",
        "利息", "配息", "股息", "退款", "退費", "退刷", "刷退", "撥入", "發放", "收款", "入款",
        "跨轉入", "回饋金", "現金回饋"
    ]

    private static let expenseKeywords: [String] = [
        "轉出", "扣款", "消費", "提款", "提領", "支付", "付款",
        "刷卡", "VISA", "Mastercard", "JCB", "金融卡", "信用卡",
        "台灣Pay", "台灣PAY", "街口", "LINE Pay", "Apple Pay", "一卡通MONEY",
        "繳費", "手續費", "匯出", "支出", "扣繳", "代扣", "授權"
    ]

    static func parse(
        title: String?,
        body: String,
        receivedAt: Date = .now,
        preferredBank: SupportedShortcutBank = .auto
    ) -> ParsedPostNotification? {
        let cleanTitle = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let combined = [cleanTitle, cleanBody].filter { !$0.isEmpty }.joined(separator: " ")
        guard !combined.isEmpty else { return nil }

        guard let amount = extractAmount(from: combined), amount.isFinite, amount > 0 else {
            return nil
        }

        let bank = detectBank(title: cleanTitle, body: cleanBody, preferred: preferredBank)
        let kind = inferKind(from: combined)
        let parsedDate = extractDate(from: combined, referenceDate: receivedAt) ?? receivedAt
        let accountTail = extractAccountTail(from: combined)
        let merchant = extractMerchant(from: cleanBody.isEmpty ? combined : cleanBody, kind: kind, bank: bank)
        let suggestion = inferCategory(from: combined, kind: kind)

        return ParsedPostNotification(
            detectedBank: bank,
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

    static func detectBank(
        title: String?,
        body: String,
        preferred: SupportedShortcutBank = .auto
    ) -> SupportedShortcutBank {
        if preferred != .auto {
            return preferred
        }
        let cleanTitle = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanTitle.isEmpty {
            let fromTitle = detectBank(from: cleanTitle, preferred: .auto)
            if fromTitle != .auto {
                return fromTitle
            }
        }
        return detectBank(from: body, preferred: .auto)
    }

    static func detectBank(
        from text: String,
        preferred: SupportedShortcutBank = .auto
    ) -> SupportedShortcutBank {
        if preferred != .auto {
            return preferred
        }
        let lower = text.lowercased()

        // Pass 1: Explicit, unambiguous bank / app names
        let explicitPostMarkers = ["行動郵局", "中華郵政", "存簿儲金", "局帳號", "郵局帳戶"]
        if explicitPostMarkers.contains(where: { lower.contains($0) }) {
            return .postOffice
        }

        let explicitCtbcMarkers = ["中國信託", "中信銀", "中信卡", "中信行動", "ctbc", "home bank", "homebank"]
        if explicitCtbcMarkers.contains(where: { lower.contains($0) }) {
            return .ctbc
        }

        let explicitSinopacMarkers = ["永豐銀行", "永豐銀", "永豐行動", "永豐信用卡", "永豐卡", "sinopac", "dawho", "大咖", "幣倍卡", "sport卡"]
        if explicitSinopacMarkers.contains(where: { lower.contains($0) }) {
            return .sinopac
        }

        // Pass 2: Short keywords guarded against common Taiwanese merchant false positives (e.g. 大戶屋, 中信園區, 永豐餘)
        if lower.contains("郵局") || lower.contains("郵政") {
            return .postOffice
        }

        let sanitizedForCtbc = lower
            .replacingOccurrences(of: "中信兄弟", with: "")
            .replacingOccurrences(of: "中信園區", with: "")
            .replacingOccurrences(of: "中信金融園區", with: "")
        if sanitizedForCtbc.contains("中信") {
            return .ctbc
        }

        let sanitizedForSinopac = lower
            .replacingOccurrences(of: "大戶屋", with: "")
            .replacingOccurrences(of: "永豐餘", with: "")
            .replacingOccurrences(of: "永豐棧", with: "")
        if sanitizedForSinopac.contains("永豐") || sanitizedForSinopac.contains("大戶") {
            return .sinopac
        }

        return .auto
    }

    /// Parses and inserts a Bank wallet transaction, automatically routing to Post Office / CTBC / SinoPac
    /// and avoiding duplicate push deliveries within 120 seconds.
    @MainActor
    static func importNotification(
        title: String?,
        body: String,
        receivedAt: Date = .now,
        preferredBank: SupportedShortcutBank = .auto,
        in context: ModelContext
    ) -> PostImportOutcome? {
        guard let parsed = parse(
            title: title,
            body: body,
            receivedAt: receivedAt,
            preferredBank: preferredBank
        ) else {
            return nil
        }

        let rawOptional: String? = parsed.rawText
        let descriptor = FetchDescriptor<TransactionRecord>(
            predicate: #Predicate<TransactionRecord> { record in
                record.rawNotificationText == rawOptional
            },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        if let existing = try? context.fetch(descriptor).first {
            let referenceAnchor = existing.createdAt ?? existing.date
            let compareTarget = existing.createdAt != nil ? receivedAt : parsed.date
            if abs(referenceAnchor.timeIntervalSince(compareTarget)) <= 120 {
                return PostImportOutcome(record: existing, wasDuplicate: true, matchedSubscriptionName: nil)
            }
        }

        // Resolve target Bank account matching detected bank (Post Office / CTBC / SinoPac).
        let wallets = (try? context.fetch(FetchDescriptor<WalletAccount>(
            sortBy: [SortDescriptor(\.createdAt)]
        ))) ?? []
        let targetBank = resolveTargetBank(for: parsed.detectedBank, in: wallets, context: context)

        // Check active subscription rules for exact billing day + amount match on expenses.
        let subscriptions = (try? context.fetch(FetchDescriptor<SubscriptionRule>(
            sortBy: [SortDescriptor(\.createdAt)]
        ))) ?? []
        let matchedSub = matchSubscription(for: parsed, rules: subscriptions)

        // Match against user's current CategoryItem list respecting income/expense direction.
        let wantIncome = (parsed.kind == .income)
        let categories = (try? context.fetch(FetchDescriptor<CategoryItem>(
            sortBy: [SortDescriptor(\.sortOrder)]
        ))) ?? []
        let desiredCategoryName = matchedSub?.categoryName ?? parsed.suggestedCategory
        let matchedCat = categories.first(where: { $0.name == desiredCategoryName && $0.isIncome == wantIncome })
            ?? categories.first(where: { $0.name == desiredCategoryName })

        let bankPrefix = parsed.detectedBank == .auto ? targetBank.name : parsed.detectedBank.shortName
        let baseNoteText: String
        if let tail = parsed.accountTail {
            baseNoteText = "\(bankPrefix) 末碼 \(tail)"
        } else {
            baseNoteText = "\(bankPrefix)自動匯入"
        }

        let finalMerchant: String
        let finalNote: String
        let finalIcon: String
        let finalIsTransport: Bool

        if let sub = matchedSub {
            finalMerchant = "\(sub.name) 訂閱費"
            let subDetail = "自動符合訂閱「\(sub.name)」（每月 \(sub.billingDay) 日・請確認）"
            finalNote = "\(subDetail)｜\(baseNoteText)"
            finalIcon = matchedCat?.icon ?? "tv.fill"
            finalIsTransport = matchedCat?.isTransport ?? false
        } else {
            finalMerchant = parsed.merchant
            finalNote = baseNoteText
            finalIcon = matchedCat?.icon ?? parsed.suggestedIcon
            finalIsTransport = !wantIncome && (matchedCat?.isTransport ?? parsed.isTransport)
        }

        let record = TransactionRecord(
            walletType: .bank,
            kind: parsed.kind,
            amount: parsed.amount,
            date: parsed.date,
            categoryName: matchedCat?.name ?? desiredCategoryName,
            categoryIcon: finalIcon,
            isTransport: finalIsTransport,
            note: finalNote,
            merchant: finalMerchant,
            source: .postShortcut,
            rawNotificationText: parsed.rawText,
            needsReview: true,
            walletAccountID: targetBank.id,
            walletNameSnapshot: targetBank.name,
            createdAt: receivedAt
        )
        context.insert(record)
        try? context.save()
        return PostImportOutcome(
            record: record,
            wasDuplicate: false,
            matchedSubscriptionName: matchedSub?.name
        )
    }

    /// Matches an expense notification against enabled monthly `SubscriptionRule`s
    /// by billing day of month (clamped to month length for 29-31) and exact amount.
    static func matchSubscription(
        for parsed: ParsedPostNotification,
        rules: [SubscriptionRule],
        calendar: Calendar = .current
    ) -> SubscriptionRule? {
        guard parsed.kind == .expense else { return nil }
        let txDay = calendar.component(.day, from: parsed.date)
        let daysInMonth = calendar.range(of: .day, in: .month, for: parsed.date)?.count ?? 31

        let matches = rules.filter { rule in
            guard rule.isEnabled, rule.amount > 0 else { return false }
            let effectiveDay = min(max(rule.billingDay, 1), daysInMonth)
            guard txDay == effectiveDay else { return false }
            return abs(parsed.amount - rule.amount) < 0.01
        }
        guard !matches.isEmpty else { return nil }
        if let nameHit = matches.first(where: { parsed.rawText.localizedCaseInsensitiveContains($0.name) }) {
            return nameHit
        }
        return matches.first
    }

    @MainActor
    private static func resolveTargetBank(
        for detectedBank: SupportedShortcutBank,
        in wallets: [WalletAccount],
        context: ModelContext
    ) -> WalletAccount {
        let bankWallets = wallets
            .filter { $0.walletType == .bank }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }

        func findMatching(keywords: [String]) -> WalletAccount? {
            let matchesName: (WalletAccount) -> Bool = { wallet in
                let lower = wallet.name.lowercased()
                return keywords.contains(where: { lower.contains($0.lowercased()) })
            }
            return bankWallets.first(where: { $0.showsOnDashboard && matchesName($0) })
                ?? bankWallets.first(where: matchesName)
        }

        switch detectedBank {
        case .ctbc, .sinopac:
            if let matched = findMatching(keywords: detectedBank.walletNameKeywords) {
                return matched
            }
            let nextOrder = (bankWallets.map(\.orderIndex).max() ?? -1) + 1
            let created = WalletAccount(
                walletType: .bank,
                name: detectedBank.defaultWalletName,
                initialBalance: 0,
                isVisibleOnDashboard: true,
                isShortcutTarget: bankWallets.isEmpty,
                sortOrder: nextOrder
            )
            context.insert(created)
            return created

        case .postOffice:
            if let matched = findMatching(keywords: detectedBank.walletNameKeywords) {
                return matched
            }
            if let preferred = bankWallets.first(where: { $0.showsOnDashboard && $0.receivesPostShortcut })
                ?? bankWallets.first(where: { $0.showsOnDashboard })
                ?? bankWallets.first {
                return preferred
            }
            let created = WalletAccount(
                walletType: .bank,
                name: "中華郵政",
                initialBalance: 0,
                isVisibleOnDashboard: true,
                isShortcutTarget: true,
                sortOrder: 0
            )
            context.insert(created)
            return created

        case .auto:
            if let preferred = bankWallets.first(where: { $0.showsOnDashboard && $0.receivesPostShortcut })
                ?? bankWallets.first(where: { $0.showsOnDashboard })
                ?? bankWallets.first {
                return preferred
            }
            let created = WalletAccount(
                walletType: .bank,
                name: "中華郵政",
                initialBalance: 0,
                isVisibleOnDashboard: true,
                isShortcutTarget: true,
                sortOrder: 0
            )
            context.insert(created)
            return created
        }
    }

    // MARK: - Field Extractors

    static func extractAmount(from text: String) -> Double? {
        // Strip balance clauses, zero-fee clauses, and explicit foreign-currency clauses so notifications
        // never capture remaining account balances or USD/JPY amounts as TWD transaction amounts.
        let sanitized = strippingBalancesAndZeroFee(from: text)
        return matchAmountPatterns(in: sanitized)
    }

    private static func strippingBalancesAndZeroFee(from text: String) -> String {
        var result = text
        let stripPatterns = [
            #"(?:目前|帳戶|可用|活儲|活存|儲金|最新)?餘額(?:為)?[：:\s]*(?:新[臺台]幣|TWD|NTD|NT\$|TW\$|(?<![A-Za-z])\$)?\s*[+-]?(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d{1,2})?\s*元?"#,
            #"手續費[：:\s]*(?:新[臺台]幣|TWD|NTD|NT\$|TW\$|(?<![A-Za-z])\$)?\s*0(?:\.00?)?\s*元?"#,
            #"(?:USD|US\$|JPY|JP¥|EUR|HKD|HK\$|GBP|AUD|AU\$|CAD|CA\$|SGD|SG\$|KRW|CNY|RMB)\s*[+-]?(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d{1,2})?"#
        ]
        for pattern in stripPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(result.startIndex..<result.endIndex, in: result)
                result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: " ")
            }
        }
        return result
    }

    private static func matchAmountPatterns(in text: String) -> Double? {
        let numberToken = #"([+-]?\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|[+-]?\d+(?:\.\d{1,2})?)"#
        let patterns: [String] = [
            // 1. Explicit TWD currency marker (excluding US$, HK$, etc.)
            #"(?:新[臺台]幣|TWD|NTD|NT\$|TW\$|(?<![A-Za-z])\$)\s*"# + numberToken + #"(?![/:\-年])\s*元?"#,
            // 2. Explicit "金額" field label
            #"(?:交易|消費|扣款|刷卡|轉帳|提款|入帳)?金額(?:為)?[：:\s]*"# + numberToken + #"(?![/:\-年月號%折])"#,
            // 3. Number explicitly followed by "元" (handles "消費：50嵐 65元" -> 65)
            numberToken + #"\s*元"#,
            // 4. Fallback action verb followed by standalone number (not attached to brand characters like 50嵐 / 85度C / 7-11)
            #"(?:刷卡消費|消費|刷卡|轉入|存入|入帳|匯入|轉出|扣款|提款|提領|付款|支付|匯出)(?:為)?[：:\s]*"# + numberToken + #"(?![\d/:\-年月號%折A-Za-z\u4E00-\u9FFF])"#
        ]

        for pattern in patterns {
            if let match = firstCapture(pattern: pattern, in: text) {
                let normalized = match
                    .replacingOccurrences(of: ",", with: "")
                    .replacingOccurrences(of: "+", with: "")
                    .replacingOccurrences(of: "-", with: "")
                if let value = Double(normalized), value.isFinite, value > 0 {
                    return value
                }
            }
        }
        return nil
    }

    static func inferKind(from text: String) -> TransactionKind {
        let lower = text.lowercased()

        // Explicit card refunds ("消費退刷" / "退款") are income even though they may also mention "消費" or "刷卡".
        if refundIncomeKeywords.contains(where: { lower.contains($0.lowercased()) }) {
            return .income
        }

        // Ignore generic "手續費0元" / "免手續費" when deciding expense vs income.
        let cleanedForKind = strippingBalancesAndZeroFee(from: text)
            .replacingOccurrences(of: "免手續費", with: "")
            .replacingOccurrences(of: "無手續費", with: "")
        let cleanedLower = cleanedForKind.lowercased()

        let hasIncome = incomeKeywords.contains { cleanedLower.contains($0.lowercased()) }
        let hasExpense = expenseKeywords.contains { cleanedLower.contains($0.lowercased()) }

        if hasIncome && !hasExpense {
            return .income
        }
        if hasExpense && !hasIncome {
            return .expense
        }
        if hasIncome && hasExpense {
            let firstIncomeIdx = incomeKeywords.compactMap { cleanedLower.range(of: $0.lowercased())?.lowerBound }.min()
            let firstExpenseIdx = expenseKeywords.compactMap { cleanedLower.range(of: $0.lowercased())?.lowerBound }.min()
            if let i = firstIncomeIdx, let e = firstExpenseIdx {
                return i < e ? .income : .expense
            }
        }

        if firstCapture(pattern: #"(?:TWD|NTD|NT\$|TW\$|新[臺台]幣|金額[：:\s]*)\s*(\+)\d"#, in: text) != nil {
            return .income
        }
        return .expense
    }

    private static func gregorianCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        return cal
    }

    /// Guards incoming Shortcuts `receivedAt` timestamps against invalid/uninitialized dates (e.g., 1970 or 2001).
    static func sanitizeReceivedAt(_ date: Date?, now: Date = .now) -> Date {
        guard let date else { return now }
        let cal = gregorianCalendar()
        let year = cal.component(.year, from: date)
        let currentYear = cal.component(.year, from: now)
        guard year >= 2020 && year <= currentYear + 1 else {
            return now
        }
        // Reject timestamps unrealistically far in the future (> 1 day ahead of wall clock).
        if date.timeIntervalSince(now) > 86400 {
            return now
        }
        return date
    }

    /// Retroactively computes a repaired date for previously imported shortcut records whose date was corrupted
    /// by ROC-year misparsing (e.g. `0115/...` -> year 0115, `115/12/21` -> `2/21`, or ROC-calendar year 3937).
    static func repairedShortcutDate(
        currentDate: Date,
        rawNotificationText: String?,
        createdAt: Date?,
        now: Date = .now
    ) -> Date? {
        let cal = gregorianCalendar()
        let currentYear = cal.component(.year, from: now)
        let storedYear = cal.component(.year, from: currentDate)
        let anchor = sanitizeReceivedAt(createdAt, now: now)

        // Case 1: Stored year is clearly corrupted (< 2000 such as year 0115, or > currentYear + 1 such as 3937).
        if storedYear < 2000 || storedYear > currentYear + 1 {
            if let raw = rawNotificationText, !raw.isEmpty,
               let reparsed = extractDate(from: raw, referenceDate: anchor) {
                return reparsed
            }
            // Direct ROC year shift fallback (e.g. 0115 -> 2026) when raw text is unavailable.
            if (100...250).contains(storedYear) {
                var comps = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: currentDate)
                comps.year = storedYear + 1911
                if let shifted = cal.date(from: comps) {
                    return shifted
                }
            }
            return anchor
        }

        // Case 2: Raw notification text parses to a different date with the fixed ROC/Gregorian parser
        // that is strictly closer to the notification's arrival timestamp (e.g. `115/12/21` previously parsed as `2/21`).
        if let raw = rawNotificationText, !raw.isEmpty,
           let reparsed = extractDate(from: raw, referenceDate: anchor) {
            let diffBetweenStoredAndReparsed = abs(reparsed.timeIntervalSince(currentDate))
            if diffBetweenStoredAndReparsed > 86400 {
                let storedDist = abs(currentDate.timeIntervalSince(anchor))
                let reparsedDist = abs(reparsed.timeIntervalSince(anchor))
                if reparsedDist + 3600 < storedDist {
                    return reparsed
                }
            }
        }

        return nil
    }

    private static func buildValidatedDate(
        rawYear: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int,
        second: Int = 0,
        referenceDate: Date
    ) -> Date? {
        guard (1...12).contains(month),
              (1...31).contains(day),
              (0...23).contains(hour),
              (0...59).contains(minute),
              (0...59).contains(second) else {
            return nil
        }

        let cal = gregorianCalendar()
        let refYear = cal.component(.year, from: referenceDate)

        // Normalize ROC years (3-digit `115` or 4-digit zero-padded `0115`) and 2-digit Gregorian years (`26`).
        let normalizedYear: Int
        if (100...250).contains(rawYear) {
            normalizedYear = rawYear + 1911
        } else if (20...49).contains(rawYear) {
            normalizedYear = rawYear + 2000
        } else {
            normalizedYear = rawYear
        }

        guard normalizedYear >= 2000 && normalizedYear <= refYear + 1 else {
            return nil
        }

        var comps = DateComponents()
        comps.calendar = cal
        comps.timeZone = .current
        comps.year = normalizedYear
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = second

        guard let date = cal.date(from: comps) else { return nil }
        // Verify no calendar rollover (e.g., Feb 30 rolling into March).
        let verify = cal.dateComponents([.year, .month, .day], from: date)
        guard verify.year == normalizedYear, verify.month == month, verify.day == day else {
            return nil
        }
        return date
    }

    private static func firstIntCaptures(pattern: String, in text: String, count: Int) -> [Int?]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > count else {
            return nil
        }
        var results: [Int?] = []
        for idx in 1...count {
            let groupRange = match.range(at: idx)
            if groupRange.location != NSNotFound, let swiftRange = Range(groupRange, in: text) {
                results.append(Int(text[swiftRange]))
            } else {
                results.append(nil)
            }
        }
        return results
    }

    static func extractDate(from text: String, referenceDate: Date = .now) -> Date? {
        let cal = gregorianCalendar()
        let refComps = cal.dateComponents([.year, .hour, .minute, .second], from: referenceDate)
        let refYear = refComps.year ?? 2026

        // 1. 4-digit year + time (Gregorian e.g. 2026/12/21 14:20 OR zero-padded ROC e.g. 0115/12/21 14:20)
        let fourDigitDateTimePatterns = [
            #"(?<!\d)(\d{4})[/\-\.](\d{1,2})[/\-\.](\d{1,2})(?:\s*\([^)]*\))?\s+(\d{1,2}):(\d{2})(?::(\d{2}))?"#,
            #"(?<!\d)(\d{4})年\s*(\d{1,2})月\s*(\d{1,2})日(?:\s*\([^)]*\))?\s*(\d{1,2}):(\d{2})(?::(\d{2}))?"#
        ]
        for pattern in fourDigitDateTimePatterns {
            if let caps = firstIntCaptures(pattern: pattern, in: text, count: 6),
               let y = caps[0], let m = caps[1], let d = caps[2], let h = caps[3], let min = caps[4],
               let date = buildValidatedDate(
                   rawYear: y, month: m, day: d, hour: h, minute: min, second: caps[5] ?? 0,
                   referenceDate: referenceDate
               ) {
                return date
            }
        }

        // 2. 3-digit Taiwan ROC year + time (e.g. 115/12/21 14:20, 115-12-21 14:20:30, 115.12.21 14:20, 民國115年12月21日 14:20)
        let rocThreeDigitDateTimePatterns = [
            #"(?<!\d)(?:民國\s*)?(\d{3})[/\-\.](\d{1,2})[/\-\.](\d{1,2})(?:\s*\([^)]*\))?\s+(\d{1,2}):(\d{2})(?::(\d{2}))?"#,
            #"(?<!\d)(?:民國\s*)?(\d{3})年\s*(\d{1,2})月\s*(\d{1,2})日(?:\s*\([^)]*\))?\s*(\d{1,2}):(\d{2})(?::(\d{2}))?"#
        ]
        for pattern in rocThreeDigitDateTimePatterns {
            if let caps = firstIntCaptures(pattern: pattern, in: text, count: 6),
               let y = caps[0], (100...250).contains(y),
               let m = caps[1], let d = caps[2], let h = caps[3], let min = caps[4],
               let date = buildValidatedDate(
                   rawYear: y, month: m, day: d, hour: h, minute: min, second: caps[5] ?? 0,
                   referenceDate: referenceDate
               ) {
                return date
            }
        }

        // 3. 2-digit Gregorian year + time (e.g. 26/12/21 14:20)
        let twoDigitDateTimePattern = #"(?<!\d)(\d{2})[/\-](\d{1,2})[/\-](\d{1,2})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?"#
        if let caps = firstIntCaptures(pattern: twoDigitDateTimePattern, in: text, count: 6),
           let y = caps[0], (20...49).contains(y),
           let m = caps[1], let d = caps[2], let h = caps[3], let min = caps[4],
           let date = buildValidatedDate(
               rawYear: y, month: m, day: d, hour: h, minute: min, second: caps[5] ?? 0,
               referenceDate: referenceDate
           ) {
            return date
        }

        // 4. Yearless "MM/dd HH:mm", "MM-dd HH:mm", or "M月d日 HH:mm" (CTBC / SinoPac / DAWHO).
        // Negative lookbehind `(?<![\d/\-\.])` guarantees we never partially match inside a 3-digit ROC date.
        // Handle New Year rollover (e.g. "12/31 23:59" delivered on "01/01 00:01") by rolling back 1 year.
        let yearlessDateTimePatterns = [
            #"(?<![\d/\-\.])(\d{1,2})[/\-](\d{1,2})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?"#,
            #"(?<![\d年])(\d{1,2})月\s*(\d{1,2})日\s*(\d{1,2}):(\d{2})(?::(\d{2}))?"#
        ]
        for pattern in yearlessDateTimePatterns {
            if let caps = firstIntCaptures(pattern: pattern, in: text, count: 5),
               let m = caps[0], let d = caps[1], let h = caps[2], let min = caps[3],
               let candidate = buildValidatedDate(
                   rawYear: refYear, month: m, day: d, hour: h, minute: min, second: caps[4] ?? 0,
                   referenceDate: referenceDate
               ) {
                if candidate.timeIntervalSince(referenceDate) > 86400 * 7,
                   let previousYearDate = buildValidatedDate(
                       rawYear: refYear - 1, month: m, day: d, hour: h, minute: min, second: caps[4] ?? 0,
                       referenceDate: referenceDate
                   ) {
                    return previousYearDate
                }
                return candidate
            }
        }

        // 5. Date-only formats without time (4-digit Gregorian/zero-padded ROC or 3-digit ROC); inherit time of day from referenceDate.
        // Guard against promotional/expiry dates far in the future or past (> 1 day ahead or > 30 days old).
        let dateOnlyPatterns: [(String, Bool)] = [
            (#"(?<!\d)(\d{4})[/\-\.](\d{1,2})[/\-\.](\d{1,2})(?!\d)"#, false),
            (#"(?<!\d)(\d{4})年\s*(\d{1,2})月\s*(\d{1,2})日"#, false),
            (#"(?<!\d)(?:民國\s*)?(\d{3})[/\-\.](\d{1,2})[/\-\.](\d{1,2})(?!\d)"#, true),
            (#"(?<!\d)(?:民國\s*)?(\d{3})年\s*(\d{1,2})月\s*(\d{1,2})日"#, true)
        ]
        for (pattern, isStrictROC) in dateOnlyPatterns {
            if let caps = firstIntCaptures(pattern: pattern, in: text, count: 3),
               let y = caps[0], (!isStrictROC || (100...250).contains(y)),
               let m = caps[1], let d = caps[2],
               let date = buildValidatedDate(
                   rawYear: y,
                   month: m,
                   day: d,
                   hour: refComps.hour ?? 12,
                   minute: refComps.minute ?? 0,
                   second: refComps.second ?? 0,
                   referenceDate: referenceDate
               ) {
                let delta = date.timeIntervalSince(referenceDate)
                if delta <= 86400 && delta >= -86400 * 30 {
                    return date
                }
            }
        }

        return nil
    }

    static func extractAccountTail(from text: String) -> String? {
        let patterns = [
            #"(?:尾數|尾號|尾碼|末四碼|末4碼|末五碼|末5碼|末碼)[^\d]{0,4}(\d{4,5})"#,
            #"(?:帳號|帳戶|局帳號|卡號)[^\d]{0,8}[*＊xX]*(\d{4,5})"#,
            #"[*＊]{2,}(\d{4,5})"#
        ]
        for pattern in patterns {
            if let tail = firstCapture(pattern: pattern, in: text) {
                return tail
            }
        }
        return nil
    }

    static func extractMerchant(
        from text: String,
        kind: TransactionKind,
        bank: SupportedShortcutBank = .auto
    ) -> String {
        let merchantPatterns = [
            #"(?:特約商店|特店名稱|特店|消費商店|商店|商家|消費地點|摘要|備註|說明)[：:\s]*([^\n，,。()（）]{2,28})"#,
            #"在([^\n，,。()（）\s]{2,24}?)(?:刷卡消費|刷卡|消費)"#
        ]
        for pattern in merchantPatterns {
            if let captured = firstCapture(pattern: pattern, in: text) {
                let trimmed = captured.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
        }

        let knownMerchants = [
            "台灣中油", "中油", "台塑石油", "全國加油",
            "台灣高鐵", "高鐵", "台鐵", "臺鐵", "台北捷運", "高雄捷運", "淡海輕軌", "高雄輕軌", "悠遊卡", "一卡通",
            "台灣電力", "台電", "中華電信", "台灣大哥大", "遠傳",
            "7-ELEVEN", "7-11", "全家", "萊爾富", "OK超商",
            "全聯福利中心", "全聯", "家樂福", "好市多", "Costco", "寶雅", "屈臣氏", "康是美",
            "50嵐", "85度C", "迷客夏", "清心福全", "麻古", "星巴克", "可不可", "得正", "路易莎",
            "大戶屋", "麥當勞", "肯德基", "摩斯漢堡", "Uber Eats", "foodpanda",
            "Uber", "55688", "台灣Pay", "LINE Pay", "Apple Pay", "街口支付", "蝦皮", "momo", "PChome"
        ]
        for item in knownMerchants where text.localizedCaseInsensitiveContains(item) {
            return item
        }

        switch bank {
        case .ctbc:
            return kind == .income ? "中國信託入帳" : "中國信託交易"
        case .sinopac:
            return kind == .income ? "永豐銀行入帳" : "永豐銀行交易"
        case .postOffice, .auto:
            return kind == .income ? "行動郵局入帳" : "行動郵局交易"
        }
    }

    static func inferCategory(
        from text: String,
        kind: TransactionKind
    ) -> (name: String, icon: String, isTransport: Bool) {
        if kind == .income {
            if ["薪資", "薪水", "薪轉", "獎金", "年終"].contains(where: text.contains) || text.contains("薪") {
                return ("薪資／獎金", "banknote.fill", false)
            }
            if ["利息", "配息", "股息", "孳息", "投資收益"].contains(where: text.contains) {
                return ("利息／投資", "chart.line.uptrend.xyaxis", false)
            }
            if ["退刷", "退款", "退費", "刷退", "退稅"].contains(where: text.contains) {
                return ("退款／退費", "arrow.uturn.backward.circle.fill", false)
            }
            if text.contains("中獎") {
                return ("發票中獎", "sparkles", false)
            }
            return ("其他項目", "plus.circle.fill", false)
        }

        // Remove "手續費0元" / "免手續費" before matching fee category so zero-fee interbank transfers aren't misclassified.
        let cleaned = strippingBalancesAndZeroFee(from: text)
            .replacingOccurrences(of: "免手續費", with: "")
            .replacingOccurrences(of: "無手續費", with: "")

        let rules: [(keywords: [String], name: String, icon: String, isTransport: Bool)] = [
            (["中油", "台塑", "全國加油", "加油", "油費", "山隆"], "油費", "fuelpump.fill", true),
            (["高鐵", "台灣高鐵", "THSR"], "高鐵", "train.side.front.car", true),
            (["台鐵", "臺鐵", "火車"], "台鐵", "train.side.rear.car", true),
            (["捷運", "北捷", "高捷", "桃捷", "中捷"], "捷運", "tram.fill.tunnel", true),
            (["輕軌", "淡海輕軌", "安坑輕軌", "高雄輕軌"], "輕軌", "tram.fill", true),
            (["公車", "客運", "統聯", "國光", "和欣", "葛瑪蘭", "悠遊卡", "一卡通", "車票"], "公車／客運", "bus.fill", true),
            (["停車", "eTag", "遠通", "過路費"], "停車／過路費", "parkingsign.circle.fill", true),
            (["Uber Eats", "foodpanda"], "晚餐費", "moon.stars.fill", false),
            (["Uber", "55688", "GoShare", "iRent", "WeMo", "計程車", "yoxi"], "計程車／共享運具", "car.fill", true),
            (["台電", "電力", "電費"], "電費", "bolt.fill", false),
            (["水費", "自來水", "瓦斯", "天然氣"], "水費／瓦斯費", "drop.fill", false),
            (["中華電信", "台灣大哥大", "遠傳", "電信", "網路"], "電信／網路費", "wifi", false),
            (["50嵐", "85度C", "迷客夏", "清心", "麻古", "星巴克", "可不可", "得正", "手搖", "路易莎", "茶湯會", "龜記", "CoCo"], "飲料費", "cup.and.saucer.fill", false),
            (["早餐", "美而美", "拉亞", "麥味登", "永和豆漿"], "早餐費", "sunrise.fill", false),
            (["便當", "午餐", "自助餐", "大戶屋"], "午餐費", "sun.max.fill", false),
            (["晚餐", "宵夜"], "晚餐費", "moon.stars.fill", false),
            (["全聯", "家樂福", "好市多", "Costco", "寶雅", "屈臣氏", "康是美"], "日用品", "cart.fill", false),
            (["手續費", "帳管費", "年費", "牌照稅", "燃料稅", "所得稅", "房屋稅", "地價稅", "綜所稅", "營業稅", "繳稅", "稅款"], "手續費／稅金", "doc.plaintext.fill", false)
        ]

        for rule in rules {
            if rule.keywords.contains(where: { cleaned.localizedCaseInsensitiveContains($0) }) {
                return (rule.name, rule.icon, rule.isTransport)
            }
        }
        return ("其他項目", "ellipsis.circle.fill", false)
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
