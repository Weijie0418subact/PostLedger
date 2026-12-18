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
                        sharedContainer.seedDefaultsIfNeeded(context: sharedContainer.modelContainer.mainContext)
                        await reminderManager.ensureDefaultScheduleIfNeeded()
                    }
                    .onOpenURL { url in
                        handleIncomingURL(url)
                    }
                    .alert("捷徑匯入結果", isPresented: Binding(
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
            guard let amountStr = queryItems["amount"], let amount = Double(amountStr), amount > 0 else { return }
            let wallet = WalletType(rawValue: queryItems["wallet"] ?? "") ?? .cash
            let kind = TransactionKind(rawValue: queryItems["kind"] ?? "") ?? .expense
            let effectiveKind: TransactionKind = (kind == .reconciliation || kind == .transfer) ? .expense : kind
            let category = queryItems["category"] ?? (effectiveKind == .income ? "其他收入" : "其他支出")
            let note = queryItems["note"] ?? ""

            let wallets = (try? context.fetch(FetchDescriptor<WalletAccount>(
                sortBy: [SortDescriptor(\.createdAt)]
            ))) ?? []
            let targetWallet: WalletAccount? = (wallet == .bank)
                ? (wallets.first(where: { $0.walletType == .bank && $0.showsOnDashboard && $0.receivesPostShortcut })
                    ?? wallets.first(where: { $0.walletType == .bank && $0.showsOnDashboard })
                    ?? wallets.first(where: { $0.walletType == .bank }))
                : wallets.first(where: { $0.walletType == .cash })

            let categories = (try? context.fetch(FetchDescriptor<CategoryItem>())) ?? []
            let matched = categories.first(where: { $0.name == category })
            let record = TransactionRecord(
                walletType: wallet,
                kind: effectiveKind,
                amount: amount,
                date: .now,
                categoryName: category,
                categoryIcon: matched?.icon ?? "tag.fill",
                isTransport: matched?.isTransport ?? WalletBalanceService.isTransportCategoryName(category),
                note: note,
                source: .manual,
                walletAccountID: targetWallet?.id,
                walletNameSnapshot: targetWallet?.name
            )
            context.insert(record)
            try? context.save()
            urlFeedbackMessage = "已記錄 \(record.displayWalletBadge)\(record.kind.displayName) \(CurrencyFormatter.format(amount))"

        default:
            break
        }
    }
}
