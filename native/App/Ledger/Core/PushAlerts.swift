import SwiftUI
import UIKit
import UserNotifications
import GameCore

enum PushCategory: String, CaseIterable, Identifiable, Sendable {
    case events, daily, board, sale, bid, auction, shares, supplier, delivery, contracts, franchise, gift, friends, messages, rank, race, money, property, rewards, city

    var id: String { rawValue }

    var isPlannedOnPhone: Bool { self == .events || self == .daily || self == .board || self == .money || self == .property || self == .rewards }

    var title: String {
        switch self {
        case .events: return "Decisions waiting"
        case .daily: return "Daily reminder"
        case .board: return "Board votes and offers"
        case .sale: return "Sales"
        case .bid: return "Offers and bids"
        case .auction: return "Auctions"
        case .shares: return "Share trades"
        case .supplier: return "Supplier requests"
        case .delivery: return "Supply deliveries"
        case .contracts: return "Leases and contracts"
        case .franchise: return "Franchise"
        case .gift: return "Friend gifts"
        case .friends: return "Friend requests"
        case .messages: return "Messages"
        case .rank: return "Rankings"
        case .race: return "Weekly race result"
        case .money: return "Tax, debt and insurance"
        case .property: return "Homes and building"
        case .rewards: return "Rewards"
        case .city: return "City, contests and projects"
        }
    }

    var glyph: String {
        switch self {
        case .events: return MBGlyph.warning
        case .daily: return MBGlyph.calendar
        case .board: return MBGlyph.ballotBox
        case .sale: return MBGlyph.till
        case .bid: return MBGlyph.handshake
        case .auction: return MBGlyph.auctionGavel
        case .shares: return MBGlyph.ventures
        case .supplier: return MBGlyph.suppliers
        case .delivery: return MBGlyph.opsBox
        case .contracts: return MBGlyph.licence
        case .franchise: return MBGlyph.stamp
        case .gift: return MBGlyph.people
        case .friends: return MBGlyph.person
        case .messages: return MBGlyph.inbox
        case .rank: return MBGlyph.rankPodium
        case .race: return MBGlyph.rivalsFlag
        case .money: return MBGlyph.bank
        case .property: return MBGlyph.homes
        case .rewards: return MBGlyph.goals
        case .city: return MBGlyph.building
        }
    }

    var detail: String {
        switch self {
        case .events: return "When a serious decision is waiting for you"
        case .daily: return "On days you have not played, at the time you pick"
        case .board: return "When a co-owner calls a vote, writes or makes you an offer"
        case .sale: return "When something you listed is bought"
        case .bid: return "When someone makes you an offer or answers yours"
        case .auction: return "When you are outbid, win or your auction ends"
        case .shares: return "When your order on the exchange is filled"
        case .supplier: return "When a buyer signs up for your supply"
        case .delivery: return "When your goods reach a buyer"
        case .contracts: return "When a lease or supply contract changes"
        case .franchise: return "When someone applies to your brand or answers you"
        case .gift: return "When a friend sends you a piece"
        case .friends: return "Friend requests and the shared goal"
        case .messages: return "When a friend writes to you"
        case .rank: return "When a rival overtakes you"
        case .race: return "When the \(RealTimeWords.days(7)) of the friend race are over"
        case .money: return "Tax due, money trouble, claims paid and cover renewals"
        case .property: return "Permits, finished buildings, home sales and visits"
        case .rewards: return "Missions, Battle Pass and your year goals"
        case .city: return "Auctions, towns, invitations, openings and contests"
        }
    }
}

protocol PushService: Sendable {
    func registerPushToken(_ payload: PushTokenPayload) async throws
    func reportPushPlan(_ plan: PushPlanPayload) async throws -> Int?
}

extension PushService {
    func registerPushToken(_ payload: PushTokenPayload) async throws {}
    func reportPushPlan(_ plan: PushPlanPayload) async throws -> Int? { nil }
}

struct PushPlanPayload: Equatable, Sendable {
    var timezone: String
    var reminderHour: Int
    var alerts: [LocalAlert]

    var rpcParams: [String: Any] {
        let local: [[String: Any]] = alerts.map { (a: LocalAlert) -> [String: Any] in
            ["category": a.category.rawValue, "at": a.date.timeIntervalSince1970.rounded()]
        }
        return ["p_timezone": timezone, "p_reminder_hour": reminderHour, "p_local": local]
    }
}

struct PushTokenPayload: Equatable, Sendable {
    var token: String
    var environment: String
    var categories: [String]

    init(deviceToken: Data, environment: String, categories: [PushCategory]) {
        self.token = deviceToken.map { (b: UInt8) -> String in String(format: "%02x", b) }.joined()
        self.environment = environment
        self.categories = categories.map { (c: PushCategory) -> String in c.rawValue }
    }

    init(token: String, environment: String, categories: [PushCategory]) {
        self.token = token
        self.environment = environment
        self.categories = categories.map { (c: PushCategory) -> String in c.rawValue }
    }

    var rpcParams: [String: Any] {
        ["p_token": token, "p_environment": environment, "p_categories": categories]
    }
}

@MainActor
enum PushAlerts {
    static let tokenArrived: Notification.Name = Notification.Name("ledger.pushTokenArrived")
    static let routeArrived: Notification.Name = Notification.Name("ledger.pushRouteArrived")
    private static let tokenKey: String = "pushToken"
    private static let hourKey: String = "push.reminderHour"
    private static let sentKey: String = "push.sentCount"
    private static let sentDayKey: String = "push.sentDay"
    private static let newsPendingKey: String = "push.newsPending"
    private static let newsDoneKey: String = "push.newsDone"
    static let newsRemembered: Int = 200
    private static var pendingRoute: PushRoute?

    static var reminderHour: Int {
        get { UserDefaults.standard.object(forKey: hourKey) as? Int ?? 18 }
        set { UserDefaults.standard.set(newValue, forKey: hourKey) }
    }

    static func sentToday(now: Date = Date(), calendar: Calendar = .current) -> Int {
        let day: Double = calendar.startOfDay(for: now).timeIntervalSince1970
        return UserDefaults.standard.double(forKey: sentDayKey) == day ? UserDefaults.standard.integer(forKey: sentKey) : 0
    }

    static func noteSent(_ count: Int, now: Date = Date(), calendar: Calendar = .current) {
        UserDefaults.standard.set(calendar.startOfDay(for: now).timeIntervalSince1970, forKey: sentDayKey)
        UserDefaults.standard.set(count, forKey: sentKey)
    }

    static func report(_ alerts: [LocalAlert], service: any PushService, signedIn: Bool) async {
        guard signedIn else { return }
        let plan = PushPlanPayload(timezone: TimeZone.current.identifier, reminderHour: reminderHour, alerts: alerts)
        if let sent = try? await service.reportPushPlan(plan) { noteSent(sent) }
    }

    static func newsDelivered(now: Date = Date(), defaults: UserDefaults = .standard) -> Set<String> {
        var done: [String] = defaults.stringArray(forKey: newsDoneKey) ?? []
        var waiting: [[String: Any]] = []
        var counts: [String: Int] = [:]
        for entry in defaults.array(forKey: newsPendingKey) as? [[String: Any]] ?? [] {
            guard let at = entry["at"] as? Double, let keys = entry["keys"] as? [String], let category = entry["category"] as? String else { continue }
            if at > now.timeIntervalSince1970 {
                waiting.append(entry)
            } else {
                done += keys.filter { !done.contains($0) }
                counts[category, default: 0] += 1
            }
        }
        done = Array(done.suffix(newsRemembered))
        defaults.set(done, forKey: newsDoneKey)
        defaults.set(waiting, forKey: newsPendingKey)
        for (category, count) in counts { Analytics.shared.track(.pushLocal, ["category": .text(category), "count": .int(count)]) }
        return Set(done)
    }

    static func newsScheduled(_ alerts: [LocalAlert], defaults: UserDefaults = .standard) {
        let entries: [[String: Any]] = alerts.filter { !$0.keys.isEmpty }.map { (a: LocalAlert) -> [String: Any] in
            ["at": a.date.timeIntervalSince1970, "keys": a.keys, "category": a.category.rawValue]
        }
        defaults.set(entries, forKey: newsPendingKey)
    }

    static func newsCancelled(now: Date = Date(), defaults: UserDefaults = .standard) {
        _ = newsDelivered(now: now, defaults: defaults)
        defaults.removeObject(forKey: newsPendingKey)
    }

    static func tapped(category: String?, message: Int?, page: String? = nil) {
        Analytics.shared.track(.pushOpen, ["category": .text(category ?? "other")])
        pendingRoute = PushRoute.from(category: category, message: message, page: page)
        NotificationCenter.default.post(name: routeArrived, object: nil)
    }

    static func takeRoute() -> PushRoute? {
        defer { pendingRoute = nil }
        return pendingRoute
    }

    static var environment: String {
        #if DEBUG
        return "sandbox"
        #else
        return "production"
        #endif
    }

    static func enabled(_ c: PushCategory) -> Bool {
        if let chosen = UserDefaults.standard.object(forKey: "push." + c.rawValue) as? Bool { return chosen }
        guard c == .events || c == .daily else { return true }
        return UserDefaults.standard.object(forKey: "remindersEnabled") as? Bool ?? true
    }

    static func setEnabled(_ c: PushCategory, _ on: Bool) { UserDefaults.standard.set(on, forKey: "push." + c.rawValue) }

    static var enabledCategories: [PushCategory] { PushCategory.allCases.filter { (c: PushCategory) -> Bool in enabled(c) } }

    static func registerIfAllowed() {
        UNUserNotificationCenter.current().getNotificationSettings { (s: UNNotificationSettings) in
            guard s.authorizationStatus == .authorized || s.authorizationStatus == .provisional else { return }
            DispatchQueue.main.async { UIApplication.shared.registerForRemoteNotifications() }
        }
    }

    static func received(_ deviceToken: Data) {
        let hex: String = PushTokenPayload(deviceToken: deviceToken, environment: environment, categories: []).token
        UserDefaults.standard.set(hex, forKey: tokenKey)
        NotificationCenter.default.post(name: tokenArrived, object: nil)
    }

    static func payload() -> PushTokenPayload? {
        guard let t = UserDefaults.standard.string(forKey: tokenKey), !t.isEmpty else { return nil }
        return PushTokenPayload(token: t, environment: environment, categories: enabledCategories)
    }

    static func sync(service: any PushService, signedIn: Bool) async {
        guard signedIn, let p = payload() else { return }
        try? await service.registerPushToken(p)
    }
}

final class PushAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let info: [AnyHashable: Any] = response.notification.request.content.userInfo
        let category: String? = info["category"] as? String
        let message: Int? = info["message"] as? Int
        let page: String? = info["page"] as? String
        Task { @MainActor in PushAlerts.tapped(category: category, message: message, page: page) }
        completionHandler()
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in PushAlerts.received(deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {}
}

extension SupabaseOnlineService {
    func registerPushToken(_ payload: PushTokenPayload) async throws {
        _ = try await rpcData("register_push_token", payload.rpcParams)
    }

    func reportPushPlan(_ plan: PushPlanPayload) async throws -> Int? {
        let data: Data = try await rpcData("push_plan", plan.rpcParams)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["sent"] as? Int
    }
}
