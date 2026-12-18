import AppIntents
import Foundation
import SwiftData

/// Quick shortcut intent to log a Bank or Cash transaction directly via Siri or Shortcuts.
struct QuickAddTransactionIntent: AppIntent {
    static let title: LocalizedStringResource = "快速記一筆"
    static let description = IntentDescription("快速將一筆收入或支出記入銀行帳戶或現金袋。")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "錢包類型", default: .cash)
    var wallet: WalletType

    @Parameter(title: "收支類型", default: .expense)
    var kind: QuickTransactionKind

    @Parameter(title: "金額")
    var amount: Double

    @Parameter(title: "收支分類", default: "其他項目")
    var categoryName: String

    @Parameter(title: "備註")
    var note: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard amount.isFinite, amount > 0 else {
            return .result(dialog: "金額必須為大於 0 的有效數字。")
        }

        let context = AppContainer.shared.modelContainer.mainContext
        AppContainer.shared.seedDefaultsIfNeeded(context: context)

        let effectiveKind = kind.transactionKind
        let trimmedCategory = categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedCategoryName = trimmedCategory.isEmpty ? "其他項目" : trimmedCategory

        let targetWallet = WalletBalanceService.resolveOrCreateTargetWallet(
            for: wallet,
            in: context
        )

        let wantIncome = (effectiveKind == .income)
        let categories = (try? context.fetch(FetchDescriptor<CategoryItem>(
            sortBy: [SortDescriptor(\.sortOrder)]
        ))) ?? []
        let matched = categories.first(where: { $0.name == resolvedCategoryName && $0.isIncome == wantIncome })
            ?? categories.first(where: { $0.name == resolvedCategoryName })

        let record = TransactionRecord(
            walletType: targetWallet.walletType,
            kind: effectiveKind,
            amount: amount,
            date: .now,
            categoryName: matched?.name ?? resolvedCategoryName,
            categoryIcon: matched?.icon ?? (wantIncome ? "plus.circle.fill" : "tag.fill"),
            isTransport: !wantIncome && (matched?.isTransport ?? WalletBalanceService.isTransportCategoryName(resolvedCategoryName)),
            note: (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            source: .manual,
            walletAccountID: targetWallet.id,
            walletNameSnapshot: targetWallet.name
        )
        context.insert(record)
        do {
            try context.save()
        } catch {
            return .result(dialog: IntentDialog(stringLiteral: "儲存記帳失敗：\(error.localizedDescription)"))
        }

        return .result(dialog: IntentDialog(stringLiteral: "已記入「\(targetWallet.name)」\(effectiveKind.displayName) \(CurrencyFormatter.format(amount))（\(record.categoryName)）"))
    }
}
