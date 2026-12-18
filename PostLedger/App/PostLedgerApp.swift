import SwiftData
import SwiftUI

@main
struct PostLedgerApp: App {
    private let sharedContainer = AppContainer.shared
    @State private var reminderManager = ReminderManager.shared
    @State private var themeManager = ThemeManager.shared
    @State private var showLaunchSplash = true
    @State private var urlFeedbackMessage: String?

    var body: some Scene {
        WindowGroup {
            ZStack {
                MainTabView()
                    .environment(reminderManager)
                    .environment(themeManager)
                    .modelContainer(sharedContainer.modelContainer)
                    .task {
                        let context = sharedContainer.modelContainer.mainContext
                        sharedContainer.seedDefaultsIfNeeded(context: context)
                        if let notice = sharedContainer.storeRecoveryNotice {
                            urlFeedbackMessage = notice
                        }
                        await reminderManager.ensureDefaultScheduleIfNeeded()
                        BackupService.shared.performAutoICloudBackupIfNeeded(context: context)
                    }
                    .onOpenURL { url in
                        handleIncomingURL(url)
                    }
                    .alert("系統通知", isPresented: Binding(
                        get: { urlFeedbackMessage != nil },
                        set: { if !$0 { urlFeedbackMessage = nil } }
                    )) {
                        Button("確定", role: .cancel) { urlFeedbackMessage = nil }
                    } message: {
                        Text(urlFeedbackMessage ?? "")
                    }

                if showLaunchSplash || themeManager.isShowingReplaySplash {
                    LaunchSplashView {
                        withAnimation(.easeOut(duration: 0.32)) {
                            showLaunchSplash = false
                            themeManager.isShowingReplaySplash = false
                        }
                    }
                    .transition(.opacity)
                    .zIndex(10)
                }
            }
        }
    }

    @MainActor
    private func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "postledger" else { return }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let queryItems = Dictionary(
            (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") },
            uniquingKeysWith: { _, new in new }
        )

        let context = sharedContainer.modelContainer.mainContext

        switch url.host?.lowercased() {
        case "import-post", "import-bank":
            let title = queryItems["title"]
            let body = queryItems["body"] ?? queryItems["text"] ?? ""
            let bankParam = (queryItems["bank"] ?? "").lowercased()
            let preferredBank: SupportedShortcutBank
            switch bankParam {
            case "post", "postoffice", "郵局", "中華郵政":
                preferredBank = .postOffice
            case "ctbc", "中信", "中國信託":
                preferredBank = .ctbc
            case "sinopac", "dawho", "永豐", "永豐銀", "永豐銀行":
                preferredBank = .sinopac
            default:
                preferredBank = .auto
            }

            guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                urlFeedbackMessage = "未收到銀行推播通知內容。"
                return
            }
            if let outcome = PostNotificationParser.importNotification(
                title: title,
                body: body,
                receivedAt: .now,
                preferredBank: preferredBank,
                in: context
            ) {
                if outcome.wasDuplicate {
                    urlFeedbackMessage = "已忽略重複的銀行通知。"
                } else if let subName = outcome.matchedSubscriptionName {
                    urlFeedbackMessage = "已自動帶入「\(subName) 訂閱費」（待確認）至「\(outcome.record.displayWalletBadge)」：\(CurrencyFormatter.format(outcome.record.amount))（\(outcome.record.categoryName)）"
                } else {
                    urlFeedbackMessage = "已自動入帳至「\(outcome.record.displayWalletBadge)」：\(outcome.record.kind.displayName) \(CurrencyFormatter.format(outcome.record.amount))（\(outcome.record.categoryName)）"
                }
            } else {
                urlFeedbackMessage = "無法從通知內容解析出金額，請改用手動記帳。"
            }

        case "add":
            guard let amountStr = queryItems["amount"],
                  let amount = CurrencyFormatter.parsePositiveAmount(amountStr) else {
                urlFeedbackMessage = "金額格式無效，請提供大於 0 的數字。"
                return
            }
            let wallet = WalletType(rawValue: queryItems["wallet"] ?? "") ?? .cash
            let rawKind = TransactionKind(rawValue: queryItems["kind"] ?? "") ?? .expense
            let effectiveKind: TransactionKind = (rawKind == .income) ? .income : .expense
            let rawCategory = (queryItems["category"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let category = rawCategory.isEmpty ? "其他項目" : rawCategory
            let note = (queryItems["note"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

            let targetWallet = WalletBalanceService.resolveOrCreateTargetWallet(
                for: wallet,
                in: context
            )

            let wantIncome = (effectiveKind == .income)
            let categories = (try? context.fetch(FetchDescriptor<CategoryItem>(
                sortBy: [SortDescriptor(\.sortOrder)]
            ))) ?? []
            let matched = categories.first(where: { $0.name == category && $0.isIncome == wantIncome })
                ?? categories.first(where: { $0.name == category })

            let record = TransactionRecord(
                walletType: targetWallet.walletType,
                kind: effectiveKind,
                amount: amount,
                date: .now,
                categoryName: matched?.name ?? category,
                categoryIcon: matched?.icon ?? (wantIncome ? "plus.circle.fill" : "tag.fill"),
                isTransport: !wantIncome && (matched?.isTransport ?? WalletBalanceService.isTransportCategoryName(category)),
                note: note,
                source: .manual,
                walletAccountID: targetWallet.id,
                walletNameSnapshot: targetWallet.name
            )
            context.insert(record)
            try? context.save()
            urlFeedbackMessage = "已記入「\(record.displayWalletBadge)」\(record.kind.displayName) \(CurrencyFormatter.format(amount))（\(record.categoryName)）"

        default:
            break
        }
    }
}
