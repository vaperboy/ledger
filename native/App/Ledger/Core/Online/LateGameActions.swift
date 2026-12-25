import Foundation
import GameCore
import Simulation
import OnlineLogic

enum EventDays {
    static let format: Date.ISO8601FormatStyle = Date.ISO8601FormatStyle().year().month().day()

    static func date(_ day: String) -> Date? { try? format.parse(day) }

    static func text(_ date: Date) -> String { date.formatted(format) }

    static func ahead(_ day: String, now: Date = .now) -> Int {
        guard let held = date(day), let today = date(text(now)) else { return Int.min / 2 }
        return Int((held.timeIntervalSince(today) / 86_400).rounded())
    }

    static func after(_ days: Int, now: Date = .now) -> String { text(now.addingTimeInterval(Double(days) * 86_400)) }
}

@MainActor
enum SponsorActions {
    static func give(owner: String, companyKey: String, amount: Double, key: String, store: GameStore, online: OnlineSession) async -> Result<Int, OnlineError> {
        let args: [String: JSONScalar] = ["owner": .string(owner), "company": .string(companyKey), "amount": .number(amount.rounded())]
        return await LateGameOps.run("sponsor_company", args, key: key, store: store, online: online).map { (r: RunOnceResult) in r.raw["points"].int }
    }
}

struct HostedEventPlan: Equatable, Sendable {
    var country: String
    var city: String
    var kind: String
    var colour: Int
    var place: String
    var day: String
    var stands: Int
}

@MainActor
enum EventActions {
    static func host(_ plan: HostedEventPlan, key: String, store: GameStore, online: OnlineSession) async -> Result<String, OnlineError> {
        let args: [String: JSONScalar] = ["country": .string(plan.country), "city": .string(plan.city), "kind": .string(plan.kind), "colour": .number(Double(plan.colour)),
                                          "place": .string(plan.place), "day": .string(plan.day), "stands": .number(Double(plan.stands))]
        return await LateGameOps.run("event_create", args, key: key, store: store, online: online).map { (r: RunOnceResult) in r.raw["id"].string }
    }

    static func takeStand(event: String, companyKey: String, key: String, store: GameStore, online: OnlineSession) async -> Result<Int, OnlineError> {
        await LateGameOps.run("event_take_stand", ["event": .string(event), "company": .string(companyKey)], key: key, store: store, online: online)
            .map { (r: RunOnceResult) in r.raw["charged"].int }
    }
}

@MainActor
enum MuseumActions {
    static func open(_ homeKey: String, store: GameStore, online: OnlineSession) async throws {
        let old: String? = store.engine?.museumHome
        var placed = false
        store.act { (e: inout GameEngine) in placed = e.setMuseumHome(homeKey) }
        guard placed else { throw OnlineError.notFound }
        do {
            try await HomeShowing.set(true, key: homeKey, store: store, service: online.service)
        } catch {
            store.act { (e: inout GameEngine) in _ = e.setMuseumHome(old) }
            throw error
        }
        if let old, old != homeKey, store.engine?.isHomeShown(old) == true {
            try await HomeShowing.set(true, key: old, store: store, service: online.service)
        }
    }

    static func close(store: GameStore, online: OnlineSession) async throws {
        guard let key = store.engine?.museumHome else { return }
        store.act { (e: inout GameEngine) in _ = e.setMuseumHome(nil) }
        try await HomeShowing.set(true, key: key, store: store, service: online.service)
    }
}
