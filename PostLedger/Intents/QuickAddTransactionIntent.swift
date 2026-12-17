import AppIntents
import Foundation
import SwiftData

/// Quick shortcut intent to log a Bank or Cash transaction directly via Siri or Shortcuts.
struct QuickAddTransactionIntent: AppIntent {
    static let title: LocalizedStringResource = "快速記一筆"
    static let description = IntentDescription("快速將一筆收入或支出記入銀行或現金錢包。")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "錢包", default: .cash)
    var wallet: WalletType

    @Parameter(title: "收支類型", default: .expense)
    var kind: TransactionKind

    @Parameter(title: "金額")
    var amount: Double

    @Parameter(title: "分類名稱", default: "其他支出")
    var categoryName: String

    @Parameter(title: "備註")
    var note: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard amount > 0 else {
            return .result(dialog: "金額必須大於 0。")
        }

        let context = AppContainer.shared.modelContainer.mainContext
        AppContainer.shared.seedDefaultsIfNeeded(context: context)

        let effectiveKind: TransactionKind = (kind == .reconciliation || kind == .transfer) ? .expense : kind
        let resolvedCategoryName: String
        if categoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            resolvedCategoryName = effectiveKind == .income ? "其他收入" : "其他支出"
        } else {
            resolvedCategoryName = categoryName
        }

        let wallets = (try? context.fetch(FetchDescriptor<WalletAccount>(
            sortBy: [SortDescriptor(\.createdAt)]
        ))) ?? []

        let targetWallet: WalletAccount?
        if wallet == .bank {
            targetWallet = wallets.first(where: { $0.walletType == .bank && $0.showsOnDashboard && $0.receivesPostShortcut })
                ?? wallets.first(where: { $0.walletType == .bank && $0.showsOnDashboard })
                ?? wallets.first(where: { $0.walletType == .bank })
        } else {
            targetWallet = wallets.first(where: { $0.walletType == .cash })
        }

        let categories = (try? context.fetch(FetchDescriptor<CategoryItem>())) ?? []
        let matched = categories.first(where: { $0.name == resolvedCategoryName })

        let record = TransactionRecord(
            walletType: wallet,
            kind: effectiveKind,
            amount: amount,
            date: .now,
            categoryName: matched?.name ?? resolvedCategoryName,
            categoryIcon: matched?.icon ?? "tag.fill",
            isTransport: matched?.isTransport ?? WalletBalanceService.isTransportCategoryName(resolvedCategoryName),
            note: note ?? "",
            source: .manual,
            walletAccountID: targetWallet?.id,
            walletNameSnapshot: targetWallet?.name
        )
        context.insert(record)
        try? context.save()

        let badge = targetWallet?.name ?? wallet.shortName
        return .result(dialog: IntentDialog(stringLiteral: "已記入\(badge)\(effectiveKind.displayName) \(CurrencyFormatter.format(amount))（\(record.categoryName)）"))
    }
}
