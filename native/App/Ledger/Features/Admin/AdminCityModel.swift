import Foundation
import Observation

@MainActor @Observable
final class AdminCityModel {
    private(set) var country = ""
    private(set) var state: AdminCityState?
    private(set) var reports: [AdminPlayerReport] = []
    private(set) var busy = false
    var city = ""
    var failure: String?
    var saved: String?

    private var server: SupabaseOnlineService? { StoreSession.shared.adminServer }

    var town: AdminCityState.Town? { state?.cities.first { $0.city == city } ?? state?.cities.first }

    var countryName: String { Locale(identifier: "en_US").localizedString(forRegionCode: country) ?? country }

    func subtitle(_ section: AdminApp.Section) -> String? {
        switch section {
        case .city: return town.map { $0.name + ", live" }
        case .town: return state == nil ? nil : countryName
        case .map, .tax: return town?.name
        case .reports: return "\(reports.count) waiting"
        case .log: return "Kept for good"
        default: return nil
        }
    }

    func load(country code: String) async {
        guard let server, !code.isEmpty else { return }
        country = code
        do {
            state = try await server.adminCityState(country: code)
            reports = try await server.adminPlayerReports()
            failure = nil
        } catch {
            failure = text(error)
        }
    }

    func announceNextTown(early: Bool, name: String) {
        change(name + " is announced.") { (s: SupabaseOnlineService, country: String) in
            try await s.adminCityNextTown(country: country, early: early)
        }
    }

    func setShopTax(city: String, permille: Int) {
        change("The new rate is set.") { (s: SupabaseOnlineService, country: String) in
            try await s.adminCityShopTax(country: country, city: city, permille: permille)
        }
    }

    func add(place: String, kind: String) {
        change("Placed. All players see it.") { (s: SupabaseOnlineService, _: String) in
            try await s.adminCityAdd(place: place, kind: kind)
        }
    }

    func openStreet(city: String, area: Int) {
        change("The next street is open.") { (s: SupabaseOnlineService, country: String) in
            try await s.adminCityStreet(country: country, city: city, area: area)
        }
    }

    func remove(_ added: AdminCityState.Added) {
        change("Removed.") { (s: SupabaseOnlineService, _: String) in
            try await s.adminCityRemove(id: added.id)
        }
    }

    func act(_ report: AdminPlayerReport, _ act: String) {
        change("Done. It is in the log.") { (s: SupabaseOnlineService, _: String) in
            try await s.adminReportAct(id: report.id, act: act)
        }
    }

    private func change(_ done: String, _ run: @escaping (SupabaseOnlineService, String) async throws -> Void) {
        guard let server, !busy else { return }
        busy = true
        saved = nil
        let code = country
        Task {
            do {
                try await run(server, code)
                await load(country: code)
                saved = done
                failure = nil
            } catch {
                failure = text(error)
            }
            busy = false
        }
    }

    private func text(_ error: Error) -> String {
        let raw: String = (error as? LocalizedError)?.errorDescription ?? "\(error)"
        if raw.contains("city_not_full") { return "The rule is not met yet." }
        if raw.contains("town_opening") { return "Another town is already opening." }
        if raw.contains("at_border") { return "This area is at its border." }
        if raw.contains("no_room") { return "That block already has one." }
        return raw
    }
}
