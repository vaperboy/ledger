import Countries
import Foundation
import GameCore
import Businesses

public struct TradeGauge: Equatable, Sendable {
    public enum Family: String, Sendable, CaseIterable { case venue, retail, svc, prod, logi, project, rent, fin, energy, club }
    public enum Status: String, Sendable { case open, atCapacity, closed, setup, sold, bust }
    public var family: Family
    public var label: String
    public var fraction: Double
    public var centre: String
    public var caption: String
    public var hasData: Bool
    public var status: Status
}

public extension GameEngine {
    func tradeGauge(companyID: Int) -> TradeGauge? {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return nil }
        let family = tradeFamily(co.type)
        let lw = co.lastWeek
        let cap = lw.capacity
        let weekly = co.hasLastWeek && cap > 0
        let share = cap > 0 ? min(1, lw.units / cap) : 0
        let raw: Reading
        switch family {
        case .venue: raw = venueGauge(co, bd, lw: lw, share: share, weekly: weekly)
        case .retail:
            if co.type == CarDealer.tradeID { raw = carLotGauge(companyID: companyID, dealer: true) }
            else if co.type == UsedCarDealer.tradeID { raw = carLotGauge(companyID: companyID, dealer: false) }
            else { raw = retailGauge(co) }
        case .svc: raw = svcGauge(companyID: companyID, bd, share: share, weekly: weekly)
        case .prod: raw = co.type != "salmon" && DailyTrade.tradesDaily(co, bd) ? dailyGauge(co, lw: lw, label: "Sold today") : prodGauge(companyID: companyID, co, share: share, weekly: weekly)
        case .logi: raw = logiGauge(companyID: companyID, share: share, weekly: weekly)
        case .project: raw = projectGauge(companyID: companyID, share: share, weekly: weekly)
        case .rent: raw = rentGauge(companyID: companyID)
        case .fin: raw = finGauge(companyID: companyID)
        case .energy: raw = energyGauge(companyID: companyID, co, share: share, weekly: weekly)
        case .club: raw = clubGauge(companyID: companyID)
        }
        let status: TradeGauge.Status
        switch co.status {
        case .open: status = salesLimit(co).kind == .capacity ? .atCapacity : .open
        case .closed: status = .closed
        case .setup: status = .setup
        case .sold: status = .sold
        case .bust: status = .bust
        }
        guard raw.hasData else {
            return TradeGauge(family: family, label: raw.label, fraction: 0, centre: "\u{2013}", caption: "after the first day", hasData: false, status: status)
        }
        let fraction = raw.fraction.isFinite ? min(1, max(0, raw.fraction)) : 0
        return TradeGauge(family: family, label: raw.label, fraction: fraction, centre: raw.centre, caption: raw.caption, hasData: true, status: status)
    }

    func tradeFamily(_ tradeID: String) -> TradeGauge.Family {
        data.catalog[tradeID].flatMap { TradeGauge.Family(rawValue: $0.family) } ?? .svc
    }
}

private struct Reading {
    var label: String
    var fraction = 0.0
    var centre = ""
    var caption = ""
    var hasData = true
}

private func percent(_ f: Double) -> String { "\(Figures.percent(min(1, max(0, f.isFinite ? f : 0)), decimals: 0))" }
private func count(_ x: Double) -> String { "\(Int(saturating: x.rounded()))" }

private extension GameEngine {
    func venueGauge(_ co: Company, _ bd: Trade, lw: WeekResult, share: Double, weekly: Bool) -> Reading {
        let label = venueLabel(bd.id)
        if DailyTrade.tradesDaily(co, bd) { return dailyGauge(co, lw: lw, label: label) }
        return Reading(label: label, fraction: share, centre: count(lw.units), caption: "room for \(count(lw.capacity))", hasData: weekly)
    }

    func venueLabel(_ tradeID: String) -> String {
        switch tradeID {
        case "hotel": return "Rooms let"
        case "gym": return "Members"
        case "cinema", "theatre": return "Tickets sold"
        case "nursery": return "Children"
        case "carehome": return "Residents"
        case "fun", "skires", "indoorski": return "Visitors"
        default: return "Customers served"
        }
    }

    func dailyGauge(_ co: Company, lw: WeekResult, label: String) -> Reading {
        let t = DailyTrade.soldOn(co, week: state.week, day: state.day)
        var r = Reading(label: label, hasData: !t.isNull)
        let u = t["u"].double
        let dl = co.value("dl")
        let weekCap = dl["cap"].isNull ? lw.capacity : dl["cap"].double
        let days = dl["wd"].isNull ? 7 : dl["wd"].double
        let dayCap = weekCap / max(1, days)
        r.fraction = dayCap > 0 ? min(1, u / dayCap) : 0
        r.centre = count(u)
        r.caption = "room for \(count(dayCap)) today"
        return r
    }

    func retailGauge(_ co: Company) -> Reading {
        let shelf = co.value(CompanyKey.shelf)
        let want = co.value("lastExp").double
        let f = want > 0 ? min(1, shelf.double / want) : 0
        return Reading(label: "Shelves full", fraction: f, centre: percent(f), caption: "until the next delivery", hasData: !shelf.isNull)
    }

    func carLotGauge(companyID: Int, dealer: Bool) -> Reading {
        var r = Reading(label: "Cars on the lot")
        let used: Int
        let total: Int
        if dealer {
            used = carDealerRows(companyID: companyID).filter { $0.status != .onOrder }.count
            total = carDealerSpaces(companyID: companyID).total
        } else if let lot = usedCarLot(companyID: companyID) {
            used = lot.used
            total = lot.spaces
        } else {
            used = 0
            total = 0
        }
        r.hasData = total > 0
        r.fraction = total > 0 ? Double(used) / Double(total) : 0
        r.centre = "\(used)"
        r.caption = "of \(total) spaces"
        return r
    }

    func svcGauge(companyID: Int, _ bd: Trade, share: Double, weekly: Bool) -> Reading {
        if let p = softwareProduct(companyID: companyID), p.phase != .live {
            return Reading(label: "Build progress", fraction: p.progress, centre: percent(p.progress), caption: p.phase == .beta ? "test version" : "being built")
        }
        return Reading(label: bd.unit.lowercased().contains("hour") ? "Hours booked" : "Booked", fraction: share, centre: percent(share),
                       caption: "of the week's capacity", hasData: weekly)
    }

    func prodGauge(companyID: Int, _ co: Company, share: Double, weekly: Bool) -> Reading {
        if co.type == "salmon" {
            let c = salmonCohorts(companyID: companyID)
            let fish = c.reduce(0) { $0 + $1.fish }
            let f = fish > 0 ? c.reduce(0) { $0 + $1.fish * $1.readyShare } / fish : 0
            return Reading(label: "Ready to harvest", fraction: f, centre: percent(f), caption: "of the fish", hasData: !c.isEmpty)
        }
        return Reading(label: productionLabel(co.type), fraction: share, centre: percent(share), caption: "of capacity last week", hasData: weekly)
    }

    func productionLabel(_ tradeID: String) -> String {
        switch tradeID {
        case "factory": return "Line running"
        case "brewery": return "Brewhouse busy"
        case "furniture": return "Workshop busy"
        case "farm": return "Land worked"
        case "vineyard": return "Winery busy"
        default: return "Capacity used"
        }
    }

    func logiGauge(companyID: Int, share: Double, weekly: Bool) -> Reading {
        let fleet = ownedEquipment(companyID: companyID).filter { $0.kind == "veh" }.reduce(0.0) { $0 + $1.count + $1.leasedCount }
        var r = Reading(label: "Vehicles out", fraction: share, hasData: weekly)
        if fleet == 0 {
            r.centre = percent(share)
            r.caption = "busy last week"
        } else {
            r.centre = count(share * fleet)
            r.caption = "of \(count(fleet)) vehicles"
        }
        return r
    }

    func projectGauge(companyID: Int, share: Double, weekly: Bool) -> Reading {
        guard let board = projectBoard(companyID: companyID) else { return Reading(label: "Jobs on site", hasData: false) }
        if board.isDeveloper {
            let sold = board.developments.reduce(0) { $0 + $1.sold }
            let units = board.developments.reduce(0) { $0 + $1.units }
            return Reading(label: "Units sold", fraction: units > 0 ? Double(sold) / Double(units) : 0, centre: "\(sold)",
                           caption: "of \(units) homes", hasData: !board.developments.isEmpty)
        }
        let started = board.jobs.filter { $0.started }.count
        return Reading(label: "Jobs on site", fraction: share, centre: "\(started)", caption: "crew \(Figures.percent(share, decimals: 0)) busy",
                       hasData: weekly || started > 0)
    }

    func rentGauge(companyID: Int) -> Reading {
        guard let p = propertyPortfolio(companyID: companyID), !p.rows.isEmpty else { return Reading(label: "Let", hasData: false) }
        return Reading(label: "Let", fraction: p.occupancy, centre: count(p.rows.reduce(0) { $0 + $1.leasedUnits }),
                       caption: "of \(count(p.totalUnits)) \(p.unitWord)")
    }

    func finGauge(companyID: Int) -> Reading {
        guard let b = financeBook(companyID: companyID) else { return Reading(label: "Book in use", hasData: false) }
        switch b.kind {
        case .bank:
            let base = b.deposits + b.equity
            let f = base > 0 ? b.loans / base : 0
            return Reading(label: "Book in use", fraction: f, centre: percent(f), caption: "of deposits and capital lent")
        case .insurer:
            let f = min(1, b.lossRatio)
            return Reading(label: "Claims to premium", fraction: f, centre: percent(f), caption: "of premiums paid out")
        case .fund:
            let f = b.highWaterMark > 0 ? min(1, b.unitValue / b.highWaterMark) : 0
            return Reading(label: "Of high-water mark", fraction: f, centre: percent(f), caption: "unit value")
        }
    }

    func energyGauge(companyID: Int, _ co: Company, share: Double, weekly: Bool) -> Reading {
        if co.type == "oilgas" {
            let f = oilFields(companyID: companyID)
            let producing = f.filter { $0.state == "prod" }.count
            return Reading(label: "Fields producing", fraction: f.isEmpty ? 0 : Double(producing) / Double(f.count), centre: "\(producing)",
                           caption: "of \(f.count) fields", hasData: !f.isEmpty)
        }
        let mw = powerPlant(companyID: companyID)?.megawatts ?? 0
        return Reading(label: "Output", fraction: share, centre: percent(share), caption: "of \(count(mw)) MW", hasData: weekly)
    }

    func clubGauge(companyID: Int) -> Reading {
        guard let s = clubSummary(companyID: companyID) else { return Reading(label: "Stadium full", hasData: false) }
        return Reading(label: "Stadium full", fraction: s.fill, centre: percent(s.fill), caption: "last home match")
    }
}
