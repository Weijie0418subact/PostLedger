import AppIntents
import Foundation
import SwiftData

/// iOS 27 App Intent designed to be triggered by Shortcuts' Notification Automation
/// whenever 「行動郵局」 sends a balance-change push notification.
struct ImportPostNotificationIntent: AppIntent {
    static let title: LocalizedStringResource = "匯入行動郵局通知"
    static let description = IntentDescription("解析行動郵局推播通知的金額與轉入／轉出類型，並自動記入銀行錢包。")
    static let openAppWhenRun: Bool = false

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

        let timestamp = receivedAt ?? .now
        guard let outcome = PostNotificationParser.importNotification(
            title: notificationTitle,
            body: notificationBody,
            receivedAt: timestamp,
            in: context
        ) else {
            return .result(dialog: "無法從行動郵局通知辨識交易金額，請確認通知內容或改用手動記帳。")
        }

        if outcome.wasDuplicate {
            return .result(dialog: "偵測到重複的行動郵局通知，已略過重複入帳。")
        }

        let record = outcome.record
        let summary = "已自動記入銀行錢包：\(record.kind.displayName) \(CurrencyFormatter.format(record.amount))（\(record.categoryName)）"
        return .result(dialog: IntentDialog(stringLiteral: summary))
    }
}
