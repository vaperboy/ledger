import XCTest
import GameCore
import Countries
@testable import Businesses

final class CompanyModelDifferentialTests: XCTestCase {
    func world() throws -> World {
        var s = try Golden.state("save_uk25")
        if var mk = s.rest["mk"] { for k in mk.object.keys { mk[k][Competitors.membersKey] = .array([]) }; s.rest["mk"] = mk }
        s.useOriginalInflation()
        for i in s.companies.indices { s.companies[i].set(OwnerAttention.lastActionKey, .number(Double(s.week))) }
        let catalog = try TradeCatalog.bundled()
        var balance = try Balance.bundled()
        for trade in Set(s.companies.map(\.type)) where catalog[trade] != nil { balance.economySensitivity[trade] = nil }
        return World(state: s, countries: try CountryBook.bundled(realCityMarket: false), catalog: catalog, balance: balance)
    }

    func testDemandPartsMatchOriginal() throws {
        let w = try world()
        let g = try Golden.load("oracle_demand_cap")
        let tuned = TradeTuning.tunedTradeIDs
        var report: [String] = []
        for (idStr, e) in g.object {
            guard let co = w.state.company(Int(idStr)!), let bd = w.trade(co), !tuned.contains(bd.id) else { continue }
            let r = DemandModel.compute(co, bd, w)
            let tag = "\(e["type"].string)#\(idStr)"
            var line = "\(tag): D swift \(String(format: "%.3f", r.potential)) vs \(String(format: "%.3f", e["D"].double))"
            var bad = false
            for (name, v) in e["parts"].object {
                guard let mine = r.part(name) ?? (name == "base" ? bd.normalDemand : nil) else {
                    if abs(v.double - 1) > 1e-9 { line += " [missing \(name)=\(v.double)]"; bad = true }
                    continue
                }
                if abs(mine - v.double) > 1e-6 * max(1, abs(v.double)) { line += " [\(name) \(String(format: "%.4f", mine)) vs \(String(format: "%.4f", v.double))]"; bad = true }
            }
            if bad || abs(r.potential - e["D"].double) > 1e-6 * max(1, e["D"].double) { report.append(line) }
        }
        XCTAssertTrue(report.isEmpty, "\n" + report.joined(separator: "\n"))
    }

    func testTicketPriceMatchesOriginal() throws {
        let w = try world()
        let g = try Golden.load("oracle_demand_cap")
        let tuned = TradeTuning.tunedTradeIDs
        var report: [String] = []
        for (idStr, e) in g.object {
            guard let co = w.state.company(Int(idStr)!), let bd = w.trade(co), !tuned.contains(bd.id) else { continue }
            let local = Self.originalLocalFactor(co, bd, w) / Pricing.localFactor(co, bd, w)
            let tm = Pricing.ticketMultiplier(co, bd, w) * local
            let p = local == 1 ? Pricing.ticket(co, bd, w) : Self.ticket(co, bd, w, multiplier: tm)
            if abs(p - e["price"].double) > 1e-6 * e["price"].double || abs(tm - e["priceMult"].double) > 1e-9 {
                report.append("\(e["type"].string): ticket \(p) vs \(e["price"].double); mult \(tm) vs \(e["priceMult"].double)")
            }
        }
        XCTAssertTrue(report.isEmpty, "\n" + report.joined(separator: "\n"))
    }

    static func originalLocalFactor(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        guard let c = w.city(co), c.price != 0, bd.normalDemand != 0, !Pricing.noWorkFamilies.contains(bd.family) else { return 1 }
        let (ws, rs) = Pricing.costShares(bd, w.catalog.tables)
        let f = (ws * (c.wage == 0 ? 1 : c.wage) + rs * (c.rent == 0 ? 1 : c.rent) + (1 - ws - rs) * c.price) / c.price
        return 1 + (f - 1) * 0.85
    }

    static func ticket(_ co: Company, _ bd: Trade, _ w: World, multiplier: Double) -> Double {
        let raw = bd.ticket * bd.ticketMultiplier * multiplier * (1 + (co.reputation - 50) / 500) * SalesItems.ticketFactor(co, bd, w)
        let fx = w.rates.rate(w.country(co))
        return Currency.nicePrice(raw / fx) * fx
    }
}

extension CompanyModelDifferentialTests {
    func testCapacityMatchesOriginal() throws {
        let w = try world()
        let g = try Golden.load("oracle_demand_cap")
        let tuned = TradeTuning.tunedTradeIDs
        var report: [String] = []
        var matched = 0
        for (idStr, e) in g.object {
            guard let co = w.state.company(Int(idStr)!), let bd = w.trade(co), !tuned.contains(bd.id) else { continue }
            let c = CapacityModel.compute(co, bd, w)
            let spread = ProductNeeds.spreadFactor(co, bd)
            let ok = abs(c.capacity / spread - e["cap"].double) <= 1e-6 * max(1, e["cap"].double)
            if ok { matched += 1; continue }
            let sameParts = zip(c.parts, e["cparts"].array).allSatisfy { abs($0.capacity - $1["cap"].double) <= 1e-6 * max(1, $1["cap"].double) }
            if e["cap"].double == 0 && c.capacity > 0 && sameParts { matched += 1; continue }
            let mine = c.parts.map { "\($0.key)=\(String(format: "%.1f", $0.capacity))" }.joined(separator: ",")
            let theirs = e["cparts"].array.map { "\($0["k"].string)=\(String(format: "%.1f", $0["cap"].double))" }.joined(separator: ",")
            report.append("\(e["type"].string)#\(idStr): cap swift \(String(format: "%.2f", c.capacity)) vs \(String(format: "%.2f", e["cap"].double)) | swift [\(mine)] | orig [\(theirs)]")
        }
        XCTAssertTrue(report.isEmpty, "matched \(matched)/\(g.object.count)\n" + report.joined(separator: "\n"))
    }
}
