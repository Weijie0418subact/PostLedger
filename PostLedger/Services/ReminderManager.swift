import Foundation
import Observation
@preconcurrency import UserNotifications

/// Manages the daily 21:00 (9:00 PM) local notification reminder to record today's spending.
@MainActor
@Observable
final class ReminderManager {
    static let shared = ReminderManager()

    private enum Keys {
        static let enabled = "postledger.reminder.enabled"
        static let hour = "postledger.reminder.hour"
        static let minute = "postledger.reminder.minute"
        static let notificationID = "postledger.daily.2100.reminder"
        static let testNotificationID = "postledger.daily.test.reminder"
    }

    var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Keys.enabled)
        }
    }

    var hour: Int {
        didSet {
            UserDefaults.standard.set(hour, forKey: Keys.hour)
        }
    }

    var minute: Int {
        didSet {
            UserDefaults.standard.set(minute, forKey: Keys.minute)
        }
    }

    var authorizationStatus: UNAuthorizationStatus = .notDetermined
    var lastStatusMessage: String?

    var reminderDate: Date {
        get {
            var comps = Calendar.current.dateComponents([.year, .month, .day], from: .now)
            comps.hour = hour
            comps.minute = minute
            return Calendar.current.date(from: comps) ?? .now
        }
        set {
            let comps = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            hour = comps.hour ?? 21
            minute = comps.minute ?? 0
        }
    }

    var formattedTime: String {
        String(format: "%02d:%02d", hour, minute)
    }

    private init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Keys.enabled) == nil {
            defaults.set(true, forKey: Keys.enabled)
        }
        if defaults.object(forKey: Keys.hour) == nil {
            defaults.set(21, forKey: Keys.hour)
        }
        if defaults.object(forKey: Keys.minute) == nil {
            defaults.set(0, forKey: Keys.minute)
        }
        self.isEnabled = defaults.bool(forKey: Keys.enabled)
        self.hour = defaults.integer(forKey: Keys.hour)
        self.minute = defaults.integer(forKey: Keys.minute)
    }

    func refreshAuthorizationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    func ensureDefaultScheduleIfNeeded() async {
        await refreshAuthorizationStatus()
        guard isEnabled else {
            cancelDailyReminder()
            return
        }
        if authorizationStatus == .notDetermined {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            await refreshAuthorizationStatus()
            if granted {
                await scheduleDailyReminder()
            }
        } else if authorizationStatus == .authorized || authorizationStatus == .provisional {
            await scheduleDailyReminder()
        }
    }

    func requestAndSyncSchedule() async {
        if isEnabled {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            await refreshAuthorizationStatus()
            if granted {
                await scheduleDailyReminder()
                lastStatusMessage = "已設定每日 \(formattedTime) 提醒記帳。"
            } else {
                isEnabled = false
                lastStatusMessage = "未取得系統通知權限，請至 iPhone 設定開啟通知。"
            }
        } else {
            cancelDailyReminder()
            lastStatusMessage = "已關閉每日記帳提醒。"
        }
    }

    func resetToDefault9PM() async {
        isEnabled = true
        hour = 21
        minute = 0
        await requestAndSyncSchedule()
    }

    func scheduleDailyReminder() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Keys.notificationID])

        guard isEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = "郵袋記帳・晚間提醒"
        content.body = "晚上 9 點了！記得輸入今天的現金與銀行消費，並檢查待確認的載具發票喔。"
        content.sound = .default

        var dateComponents = DateComponents()
        dateComponents.hour = hour
        dateComponents.minute = minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(identifier: Keys.notificationID, content: content, trigger: trigger)
        do {
            try await center.add(request)
            lastStatusMessage = "每日 \(formattedTime) 提醒已排程。"
        } catch {
            lastStatusMessage = "排程失敗：\(error.localizedDescription)"
        }
    }

    func cancelDailyReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Keys.notificationID])
    }

    func sendTestNotification() async {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        await refreshAuthorizationStatus()
        guard granted else {
            lastStatusMessage = "請先允許通知權限再測試。"
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "郵袋記帳・測試通知"
        content.body = "這是每日 \(formattedTime) 記帳提醒的測試推播！"
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        let request = UNNotificationRequest(identifier: Keys.testNotificationID, content: content, trigger: trigger)
        do {
            try await UNUserNotificationCenter.current().add(request)
            lastStatusMessage = "已送出測試通知，將於 5 秒後顯示。"
        } catch {
            lastStatusMessage = "測試通知失敗：\(error.localizedDescription)"
        }
    }
}
