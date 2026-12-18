import Foundation
import Observation
@preconcurrency import UserNotifications

/// Manages the daily local notification reminder to record daily spending and review carrier invoices.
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

    private(set) var isBatchUpdating = false

    var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Keys.enabled)
        }
    }

    var hour: Int {
        didSet {
            let clamped = min(max(hour, 0), 23)
            if hour != clamped { hour = clamped; return }
            UserDefaults.standard.set(hour, forKey: Keys.hour)
        }
    }

    var minute: Int {
        didSet {
            let clamped = min(max(minute, 0), 59)
            if minute != clamped { minute = clamped; return }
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
        self.hour = min(max(defaults.integer(forKey: Keys.hour), 0), 23)
        self.minute = min(max(defaults.integer(forKey: Keys.minute), 0), 59)
    }

    func applyRestoredPreferences(isEnabled: Bool, hour: Int, minute: Int) async {
        isBatchUpdating = true
        self.isEnabled = isEnabled
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
        isBatchUpdating = false
        if isEnabled {
            await scheduleDailyReminder()
        } else {
            cancelDailyReminder()
        }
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
        } else if authorizationStatus == .authorized || authorizationStatus == .provisional || authorizationStatus == .ephemeral {
            await scheduleDailyReminder()
        }
    }

    func requestAndSyncSchedule() async {
        guard !isBatchUpdating else { return }
        if isEnabled {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            await refreshAuthorizationStatus()
            if granted || authorizationStatus == .authorized || authorizationStatus == .provisional {
                await scheduleDailyReminder()
                lastStatusMessage = "已設定每日 \(formattedTime) 提醒記帳。"
            } else {
                isBatchUpdating = true
                isEnabled = false
                isBatchUpdating = false
                lastStatusMessage = "未取得系統通知權限，請至 iPhone「設定 → 通知」開啟郵袋記帳通知。"
            }
        } else {
            cancelDailyReminder()
            lastStatusMessage = "已關閉每日記帳提醒。"
        }
    }

    func resetToDefault9PM() async {
        isBatchUpdating = true
        isEnabled = true
        hour = 21
        minute = 0
        isBatchUpdating = false
        await requestAndSyncSchedule()
    }

    func scheduleDailyReminder() async {
        guard !isBatchUpdating else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Keys.notificationID])

        guard isEnabled else { return }

        await refreshAuthorizationStatus()
        if authorizationStatus == .denied {
            lastStatusMessage = "系統通知權限已關閉，請先至 iPhone「設定 → 通知」允許通知。"
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "郵袋記帳・每日記帳提醒"
        content.body = "現在是 \(formattedTime)，記得記錄今天的現金與銀行收支，並核對待確認的載具發票喔。"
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
        guard granted || authorizationStatus == .authorized || authorizationStatus == .provisional else {
            lastStatusMessage = "請先至系統設定允許通知權限再測試。"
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
