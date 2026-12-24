import SwiftUI
import UserNotifications

@MainActor
enum Reminders {
    private static let askedKey: String = "remindersAsked"

    static var promptsAllowed: Bool {
        !TestHooks.shared.urlsAllowed && !TestHooks.shared.noPrompts
    }

    static var needsAsk: Bool {
        !PushAlerts.enabledCategories.isEmpty && !UserDefaults.standard.bool(forKey: askedKey) && promptsAllowed
    }

    static func markAsked() {
        UserDefaults.standard.set(true, forKey: askedKey)
    }

    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            if granted { DispatchQueue.main.async { PushAlerts.registerIfAllowed() } }
        }
    }

    static func cancelAll() {
        let center: UNUserNotificationCenter = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: PushPlanner.identifiers)
        center.removeDeliveredNotifications(withIdentifiers: PushPlanner.identifiers)
        PushAlerts.newsCancelled()
    }

    static func schedule(_ alerts: [LocalAlert], now: Date = Date()) {
        cancelAll()
        let center: UNUserNotificationCenter = UNUserNotificationCenter.current()
        for a in alerts {
            let content: UNMutableNotificationContent = UNMutableNotificationContent()
            content.title = a.title
            content.body = a.body
            content.sound = .default
            var info: [String: Any] = ["category": a.category.rawValue]
            if let m = a.message { info["message"] = m }
            if let page = a.page { info["page"] = page }
            content.userInfo = info
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, a.date.timeIntervalSince(now)), repeats: false)
            center.add(UNNotificationRequest(identifier: a.id, content: content, trigger: trigger)) { _ in }
        }
        center.getNotificationSettings { (s: UNNotificationSettings) in
            guard s.authorizationStatus == .authorized || s.authorizationStatus == .provisional else { return }
            DispatchQueue.main.async { PushAlerts.newsScheduled(alerts) }
        }
    }
}
