import AppIntents
import Foundation
import SwiftData

/// iOS 27 App Intent designed to be triggered by Shortcuts' Notification Automation
/// whenever 「行動郵局」、「中國信託（Home Bank）」或「永豐銀行／DAWHO」 sends a transaction push notification.
struct ImportPostNotificationIntent: AppIntent {
    static let title: LocalizedStringResource = "匯入銀行推播通知（郵局／中信／永豐）"
    static let description = IntentDescription("自動解析行動郵局、中國信託（中信銀）與永豐銀行（含 DAWHO 大戶）推播通知的金額與轉入／轉出類型，並自動記入對應銀行錢包。")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "來源銀行", default: .auto)
    var bank: SupportedShortcutBank

    @Parameter(title: "通知標題")
    var notificationTitle: String?

    @Parameter(title: "通知內容")
    var notificationBody: String

    @Parameter(title: "通知時間")
    var receivedAt: Date?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = AppContainer.shared.modelContainer.mainContext
        AppContainer.shared.seedDefaultsIfNeeded(context: context)

        let timestamp = PostNotificationParser.sanitizeReceivedAt(receivedAt)
        guard let outcome = PostNotificationParser.importNotification(
            title: notificationTitle,
            body: notificationBody,
            receivedAt: timestamp,
            preferredBank: bank,
            in: context
        ) else {
            return .result(dialog: "無法從銀行推播通知辨識交易金額，請確認通知內容或改用手動記帳。")
        }

        if outcome.wasDuplicate {
            return .result(dialog: "偵測到重複的銀行推播通知，已略過重複入帳。")
        }

        let record = outcome.record
        let summary: String
        if let subName = outcome.matchedSubscriptionName {
            summary = "已自動帶入「\(subName) 訂閱費」（請開啟 App 確認）：記入「\(record.displayWalletBadge)」\(CurrencyFormatter.format(record.amount))（\(record.categoryName)）"
        } else {
            summary = "已自動記入「\(record.displayWalletBadge)」：\(record.kind.displayName) \(CurrencyFormatter.format(record.amount))（\(record.categoryName)）"
        }
        return .result(dialog: IntentDialog(stringLiteral: summary))
    }
}
