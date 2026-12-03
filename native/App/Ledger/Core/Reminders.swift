import SwiftUI
import UserNotifications
import GameCore
import Simulation

@MainActor
enum Reminders {
    private static let enabledKey: String = "remindersEnabled"
    private static let askedKey: String = "remindersAsked"
    private static let ids: [String] = ["ledger.expiry", "ledger.goal", "ledger.idle", "ledger.jv.urgent", "ledger.jv.planned"]

    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledKey)
            if !newValue { cancelAll() }
        }
    }

    static var needsAsk: Bool {
        enabled && !UserDefaults.standard.bool(forKey: askedKey) && !TestHooks.shared.urlsAllowed && !TestHooks.shared.noPrompts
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
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    static func schedule(_ plans: [SessionHooks.Reminder]) {
        cancelAll()
        guard enabled else { return }
        let center: UNUserNotificationCenter = UNUserNotificationCenter.current()
        for p in plans {
            let content: UNMutableNotificationContent = UNMutableNotificationContent()
            content.title = p.title
            content.body = p.body
            content.sound = .default
            let trigger: UNTimeIntervalNotificationTrigger = UNTimeIntervalNotificationTrigger(timeInterval: p.after, repeats: false)
            center.add(UNNotificationRequest(identifier: p.id, content: content, trigger: trigger)) { _ in }
        }
    }
}
