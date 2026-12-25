import Foundation
import Observation
import GameCore
import Businesses
import Property
import Simulation

@MainActor @Observable final class CityServicesModel {
    static let shared = CityServicesModel()

    @ObservationIgnored var wanted: String?

    private(set) var inbox: CityServiceInbox?
    private(set) var more: CityServiceMore?
    private(set) var readAt: Date?
    private(set) var jobs: [CityKey: [CityServiceJob]] = [:]
    private(set) var agentJobs: [CityAgentJob] = []
    private(set) var unavailable = false
    private(set) var problem: String?
    private(set) var sending = false
    @ObservationIgnored private var owner: String?
    @ObservationIgnored private var tried: Set<String> = []
    @ObservationIgnored private var travelWeek: Int?

    var waiting: Int { (inbox?.waiting ?? 0) + agentJobs.filter { $0.status == "asked" }.count }

    func read<T: Sendable>(_ online: OnlineSession?, _ call: (SupabaseOnlineService) async throws -> T) async -> T? {
        guard let online, let server = server(online) else { return nil }
        return try? await call(server)
    }

    private func server(_ online: OnlineSession) -> SupabaseOnlineService? {
        guard online.isSignedIn else { return nil }
        return online.service as? SupabaseOnlineService
    }

    func refresh(_ online: OnlineSession, store: GameStore) async {
        if owner != online.accountID {
            owner = online.accountID
            inbox = nil
            more = nil
            readAt = nil
            jobs = [:]
            agentJobs = []
            tried = []
            travelWeek = nil
        }
        guard !unavailable, let server = server(online) else { return }
        let held: CityServiceInbox
        do {
            held = try await server.cityServiceInbox()
        } catch OnlineError.notFound, OnlineError.notAvailable {
            unavailable = true
            return
        } catch {
            problem = CityServiceAction.words(error)
            return
        }
        problem = nil
        inbox = held
        readAt = Date()
        more = try? await server.cityServiceMore()
        agentJobs = (try? await server.cityAgentJobs()) ?? agentJobs
        guard !store.isAdvancing, store.engine != nil else { return }
        wear(held, store: store)
        await matchAuthority(held, server: server, store: store)
        await acceptForManager(held, server: server)
        await updateTravel(server: server, store: store)
    }

    func loadMap(_ key: CityKey, online: OnlineSession) async {
        guard !unavailable, let server = server(online) else { return }
        guard let found = try? await server.cityServiceMap(country: key.countryCode, city: key.cityID) else { return }
        if jobs[key] != found { jobs[key] = found }
    }

    func job(at placeID: String, in key: CityKey) -> CityServiceJob? { jobs[key]?.first { $0.placeID == placeID } }

    @discardableResult
    func send(_ action: CityServiceAction, done: String, online: OnlineSession, store: GameStore) async -> Bool {
        guard !sending else { return false }
        guard let server = server(online) else {
            store.show(OnlineError.notSignedIn.localizedDescription, tone: "warn")
            return false
        }
        sending = true
        defer { sending = false }
        await online.shareProgress(from: store.engine)
        do {
            try await server.cityServiceRun(action)
        } catch {
            MBHaptics.play(.refuse)
            store.show(CityServiceAction.words(error), tone: "warn")
            await refresh(online, store: store)
            return false
        }
        MBHaptics.play(.sealThud)
        store.show(done, tone: "good")
        await online.syncMarketMoney(store: store)
        await refresh(online, store: store)
        return true
    }

    private func wear(_ held: CityServiceInbox, store: GameStore) {
        let hour = Int((held.now ?? TrustedClock.now().timeIntervalSince1970) / 3600)
        let wearing: [CityServiceJob] = held.jobs + (held.lapsed ?? [])
        guard !wearing.isEmpty else { return }
        store.act { (e: inout GameEngine) in e.applyCityServiceWear(wearing, hour: hour) }
    }

    private func matchAuthority(_ held: CityServiceInbox, server: SupabaseOnlineService, store: GameStore) async {
        guard let engine = store.engine else { return }
        for company in engine.state.companies where company.status == .open {
            let key = CityServiceReads.key(company.id)
            let nok = engine.cityServiceNOK(Double(engine.cityServiceAuthority(companyID: company.id)))
            if (held.authority[key] ?? 0) != nok {
                try? await server.cityServiceRun(.authority(company: key, limit: nok))
            }
        }
    }

    private func acceptForManager(_ held: CityServiceInbox, server: SupabaseOnlineService) async {
        for offer in held.managerOrders where !tried.contains(offer.id) {
            tried.insert(offer.id)
            try? await server.cityServiceRun(.answer(offer: offer.id, accept: true))
        }
    }

    private func updateTravel(server: SupabaseOnlineService, store: GameStore) async {
        guard let engine = store.engine, travelWeek != engine.state.week else { return }
        travelWeek = engine.state.week
        for company in engine.state.companies where company.status == .open && CityServicesTuning.bundled.areas.trades.contains(company.type) {
            guard let rows = try? await server.cityServiceStreets(company: CityServiceReads.key(company.id), country: company.countryCode, city: company.cityID) else { continue }
            let percent = CityServiceReads.travelPercent(companyID: company.id, trade: company.type, rows: rows)
            store.act { (e: inout GameEngine) in e.applyCityServiceTravel(companyID: company.id, percent: percent) }
        }
    }
}
