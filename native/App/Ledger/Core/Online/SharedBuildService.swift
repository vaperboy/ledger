import Foundation
import Property
import Simulation

struct CityCentreRow: Decodable, Equatable, Sendable, Identifiable {
    var placeID: String
    var name: String
    var address: String
    var owner: String?
    var mine: Bool
    var units: Int
    var unitRent: Int
    var anchorRent: Int
    var occupied: Int
    var anchored: Bool

    var id: String { placeID }
    var free: Int { max(0, units - occupied) }
}

struct CityVentureQuote: Decodable, Equatable, Sendable {
    var cost: Int
    var builderFee: Int
    var loan: Int
    var landValue: Int
    var feePercent: Int
}

protocol SharedBuildService: Sendable {
    func centreRead(place: String) async throws -> CityCentre?
    func centreList(country: String, city: String) async throws -> [CityCentreRow]
    func centreMine() async throws -> [CityTenancy]
    func centreQuote(place: String, units: Int) async throws -> CityCentreQuote
    func centreOpen(place: String, name: String, units: Int, unitRent: Int, anchorRent: Int) async throws -> CityCentre
    func centreSetRent(place: String, unit: Int, rent: Int) async throws -> CityCentre
    func centreLeave(place: String, unit: Int) async throws
    func centreRemove(place: String, unit: Int) async throws -> CityCentre
    func centreClose(place: String) async throws
    func ventureQuote(place: String, kind: String, floors: Int, builder: Bool) async throws -> CityVentureQuote
    func ventureOffer(place: String, kind: String, floors: Int, builder: String, lender: String) async throws -> CityVenture
    func ventureFund(place: String, kind: String, floors: Int, builder: String?, audience: String) async throws -> CityVenture
    func ventureCancel(_ id: String) async throws
    func ventureMine() async throws -> [CityVenture]
    func citySpecials(country: String, city: String) async throws -> CitySpecials
    func popupQuote(place: String) async throws -> [CityPopupQuote]
    func popupClose(_ id: String) async throws
}

extension SharedBuildService {
    func centreRead(place: String) async throws -> CityCentre? { throw OnlineError.offline }
    func centreList(country: String, city: String) async throws -> [CityCentreRow] { throw OnlineError.offline }
    func centreMine() async throws -> [CityTenancy] { throw OnlineError.offline }
    func centreQuote(place: String, units: Int) async throws -> CityCentreQuote { throw OnlineError.offline }
    func centreOpen(place: String, name: String, units: Int, unitRent: Int, anchorRent: Int) async throws -> CityCentre { throw OnlineError.offline }
    func centreSetRent(place: String, unit: Int, rent: Int) async throws -> CityCentre { throw OnlineError.offline }
    func centreLeave(place: String, unit: Int) async throws { throw OnlineError.offline }
    func centreRemove(place: String, unit: Int) async throws -> CityCentre { throw OnlineError.offline }
    func centreClose(place: String) async throws { throw OnlineError.offline }
    func ventureQuote(place: String, kind: String, floors: Int, builder: Bool) async throws -> CityVentureQuote { throw OnlineError.offline }
    func ventureOffer(place: String, kind: String, floors: Int, builder: String, lender: String) async throws -> CityVenture { throw OnlineError.offline }
    func ventureFund(place: String, kind: String, floors: Int, builder: String?, audience: String) async throws -> CityVenture { throw OnlineError.offline }
    func ventureCancel(_ id: String) async throws { throw OnlineError.offline }
    func ventureMine() async throws -> [CityVenture] { throw OnlineError.offline }
    func citySpecials(country: String, city: String) async throws -> CitySpecials { throw OnlineError.offline }
    func popupQuote(place: String) async throws -> [CityPopupQuote] { throw OnlineError.offline }
    func popupClose(_ id: String) async throws { throw OnlineError.offline }
}

extension SupabaseOnlineService {
    func centreRead(place: String) async throws -> CityCentre? {
        try decode(CityCentre?.self, try await rpcData("centre_read", ["p_place": place], read: true))
    }

    func centreList(country: String, city: String) async throws -> [CityCentreRow] {
        try decode([CityCentreRow].self, try await rpcData("centre_list", ["p_country": country, "p_city": city], read: true))
    }

    func centreMine() async throws -> [CityTenancy] {
        try decode([CityTenancy].self, try await rpcData("centre_mine", read: true))
    }

    func centreQuote(place: String, units: Int) async throws -> CityCentreQuote {
        try decode(CityCentreQuote.self, try await rpcData("centre_quote", ["p_place": place, "p_units": units]))
    }

    func centreOpen(place: String, name: String, units: Int, unitRent: Int, anchorRent: Int) async throws -> CityCentre {
        try decode(CityCentre.self, try await rpcData("centre_open", ["p_place": place, "p_name": name, "p_units": units, "p_unit_rent": unitRent, "p_anchor_rent": anchorRent]))
    }

    func centreSetRent(place: String, unit: Int, rent: Int) async throws -> CityCentre {
        try decode(CityCentre.self, try await rpcData("centre_set_rent", ["p_place": place, "p_unit": unit, "p_rent": rent]))
    }

    func centreLeave(place: String, unit: Int) async throws {
        _ = try await rpcData("centre_leave", ["p_place": place, "p_unit": unit])
    }

    func centreRemove(place: String, unit: Int) async throws -> CityCentre {
        try decode(CityCentre.self, try await rpcData("centre_remove", ["p_place": place, "p_unit": unit]))
    }

    func centreClose(place: String) async throws {
        _ = try await rpcData("centre_close", ["p_place": place])
    }

    func ventureQuote(place: String, kind: String, floors: Int, builder: Bool) async throws -> CityVentureQuote {
        try decode(CityVentureQuote.self, try await rpcData("venture_quote", ["p_place": place, "p_kind": kind, "p_floors": floors, "p_builder": builder]))
    }

    func ventureOffer(place: String, kind: String, floors: Int, builder: String, lender: String) async throws -> CityVenture {
        try decode(CityVenture.self, try await rpcData("venture_offer", ["p_place": place, "p_kind": kind, "p_floors": floors, "p_builder": builder, "p_lender": lender]))
    }

    func ventureFund(place: String, kind: String, floors: Int, builder: String?, audience: String) async throws -> CityVenture {
        var args: [String: Any] = ["p_place": place, "p_kind": kind, "p_floors": floors, "p_audience": audience]
        if let builder { args["p_builder"] = builder }
        return try decode(CityVenture.self, try await rpcData("venture_fund", args))
    }

    func ventureCancel(_ id: String) async throws {
        _ = try await rpcData("venture_cancel", ["p_venture": id])
    }

    func ventureMine() async throws -> [CityVenture] {
        try decode([CityVenture].self, try await rpcData("venture_mine"))
    }

    func citySpecials(country: String, city: String) async throws -> CitySpecials {
        try decode(CitySpecials.self, try await rpcData("city_specials", ["p_country": country, "p_city": city]))
    }

    func popupQuote(place: String) async throws -> [CityPopupQuote] {
        try decode([CityPopupQuote].self, try await rpcData("popup_quote", ["p_place": place]))
    }

    func popupClose(_ id: String) async throws {
        _ = try await rpcData("popup_close", ["p_popup": id])
    }
}
