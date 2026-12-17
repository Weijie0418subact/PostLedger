import AppIntents

struct PostLedgerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ImportPostNotificationIntent(),
            phrases: [
                "匯入銀行通知到 \(.applicationName)",
                "匯入行動郵局通知到 \(.applicationName)",
                "用 \(.applicationName) 自動記帳銀行通知"
            ],
            shortTitle: "匯入銀行推播通知",
            systemImageName: "bell.badge.fill"
        )
        AppShortcut(
            intent: QuickAddTransactionIntent(),
            phrases: [
                "用 \(.applicationName) 快速記一筆",
                "在 \(.applicationName) 記帳"
            ],
            shortTitle: "快速記一筆",
            systemImageName: "plus.circle.fill"
        )
    }
}
