import Foundation
import GameCore

struct DaySample: Equatable {
    var day = 0
    var made = 0.0
    var fixed = 0.0
    var extra = 0.0
    var move = 0.0
    var moveName = ""
    var visit = 0.0
    var visitName = ""
    var staff: [Int] = []
    var newStaff = ""
    var sick: [String] = []
    var trace: DayTrace?

    init() {}

    init(json j: JSONValue) {
        day = j["d"].int
        made = j["m"].double
        fixed = j["f"].double
        extra = j["x"].double
        move = j["mv"].double
        moveName = j["mn"].string
        visit = j["v"].double
        visitName = j["vn"].string
        staff = j["s"].array.map { $0.int }
        newStaff = j["ns"].string
        sick = j["sk"].array.map { $0.string }
        let t = j["t"]
        guard !t.isNull else { return }
        var out = DayTrace()
        out.factors = t["f"].object.mapValues { $0.double }
        out.weather = t["wk"].string
        out.weatherRoom = t["wr"].double
        out.shape = t["sh"].double
        out.price = t["p"].double
        out.unitCost = t["c"].double
        out.takenPrice = t["tp"].double
        out.sold = t["u"].double
        out.wanted = t["w"].double
        out.room = t["r"].double
        out.shelf = t["sf"].double
        out.lost = t["l"].double
        out.capacity = t["cp"].double
        trace = out
    }

    var json: JSONValue {
        var o: [String: JSONValue] = ["d": .number(Double(day)), "m": .number(made), "f": .number(fixed), "x": .number(extra),
                                      "s": .array(staff.map { .number(Double($0)) })]
        if move != 0 { o["mv"] = .number(move); o["mn"] = .string(moveName) }
        if visit != 0 { o["v"] = .number(visit); o["vn"] = .string(visitName) }
        if !newStaff.isEmpty { o["ns"] = .string(newStaff) }
        if !sick.isEmpty { o["sk"] = .array(sick.map { .string($0) }) }
        if let t = trace {
            o["t"] = .object(["f": .object(t.factors.mapValues { .number($0) }), "wk": .string(t.weather), "wr": .number(t.weatherRoom),
                              "sh": .number(t.shape), "p": .number(t.price), "c": .number(t.unitCost), "tp": .number(t.takenPrice),
                              "u": .number(t.sold), "w": .number(t.wanted), "r": .number(t.room), "sf": .number(t.shelf),
                              "l": .number(t.lost), "cp": .number(t.capacity)])
        }
        return .object(o)
    }
}

enum DayCauseGroup: String, CaseIterable {
    case weather, weekday, closed, season, marketing, reviews, rivals, events, road, machines, economy, place
    case price, supplies, capacity, stock, costs, move, visit

    var factorNames: [String] {
        switch self {
        case .weather: return ["weather"]
        case .season: return ["season", "tourists"]
        case .marketing: return ["marketing", "buzz"]
        case .reviews: return ["reputation", "local name"]
        case .rivals: return ["rivals", "city share", "own"]
        case .events: return ["events", "city event"]
        case .road: return ["jammed road"]
        case .machines: return ["machines in repair"]
        case .economy: return ["economy", "credit"]
        case .place: return ["place on the map", "locations"]
        case .price: return ["price"]
        default: return []
        }
    }

    var section: String {
        switch self {
        case .weather, .weekday, .closed, .season, .costs: return "results"
        case .marketing: return "marketing"
        case .reviews: return "customers"
        case .rivals, .events, .road, .economy, .place: return "market"
        case .machines: return "operations"
        case .capacity: return "staff"
        case .price: return "salesMarket"
        case .supplies, .stock: return "suppliers"
        case .move, .visit: return "overview"
        }
    }
}

struct DayCause: Equatable {
    var group: DayCauseGroup
    var amount: Double
}

enum DayCauses {
    static func mean(_ values: [Double]) -> Double { values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count) }

    static func swing(_ values: [Double]) -> Double {
        guard values.count > 1 else { return 0 }
        let m = mean(values)
        return (values.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(values.count)).squareRoot()
    }

    static func product(_ t: DayTrace, _ group: DayCauseGroup) -> Double {
        group.factorNames.reduce(1) { $0 * (t.factors[$1] ?? 1) }
    }

    static func contributions(_ today: DaySample, normal: [DaySample]) -> [DayCause] {
        guard !normal.isEmpty else { return [] }
        var out: [DayCause] = []
        func add(_ g: DayCauseGroup, _ amount: Double) {
            if abs(amount) >= 0.5 { out.append(DayCause(group: g, amount: amount)) }
        }
        add(.costs, -(today.extra - mean(normal.map(\.extra))))
        add(.move, today.move)
        add(.visit, today.visit)
        guard let t = today.trace else { return out }
        let open: [DayTrace] = normal.compactMap(\.trace).filter { $0.shape > 0 }
        guard !open.isEmpty else { return out }
        if t.shape <= 0 {
            add(.closed, -mean(open.map { $0.sold * ($0.takenPrice - $0.unitCost) }))
            return out
        }
        let margin = t.takenPrice - t.unitCost
        func soldIf(wanted: Double, limit: Double) -> Double { max(0, min(wanted, limit)) }
        for g in DayCauseGroup.allCases where !g.factorNames.isEmpty && g != .price {
            let base = mean(open.map { product($0, g) })
            let now = product(t, g)
            guard base > 0, now > 0 else { continue }
            let ratio = now / base
            guard abs(ratio - 1) > 0.005 else { continue }
            var amount = (t.sold - soldIf(wanted: t.wanted / ratio, limit: t.limit)) * margin
            if g == .weather && t.room >= 0 {
                let roomRatio = t.weatherRoom / max(0.01, mean(open.map(\.weatherRoom)))
                if abs(roomRatio - 1) > 0.005 {
                    amount += (t.sold - soldIf(wanted: t.wanted, limit: min(t.room / roomRatio, t.shelf < 0 ? .infinity : t.shelf))) * margin
                }
            }
            add(g, amount)
        }
        let dayShape = mean(open.map(\.shape))
        if dayShape > 0, abs(t.shape / dayShape - 1) > 0.02 {
            add(.weekday, (t.sold - soldIf(wanted: t.wanted / (t.shape / dayShape), limit: t.limit)) * margin)
        }
        let basePrice = mean(open.map(\.price))
        let priceFactor = mean(open.map { product($0, .price) })
        if basePrice > 0, priceFactor > 0 {
            let ratio = product(t, .price) / priceFactor
            let shift = basePrice - t.price
            if abs(ratio - 1) > 0.005 || abs(shift) > 0.005 {
                let before = soldIf(wanted: t.wanted / max(0.01, ratio), limit: t.limit)
                add(.price, t.sold * margin - before * (margin + shift))
            }
        }
        let baseCost = mean(open.map(\.unitCost))
        if abs(baseCost - t.unitCost) > 0.005 { add(.supplies, t.sold * (baseCost - t.unitCost)) }
        let baseRoom = mean(open.map { $0.capacity / max(0.01, $0.weatherRoom) })
        let nowRoom = t.capacity / max(0.01, t.weatherRoom)
        if baseRoom > 0, nowRoom > 0, t.room >= 0, abs(nowRoom / baseRoom - 1) > 0.02 {
            let shelf: Double = t.shelf < 0 ? .infinity : t.shelf
            add(.capacity, (t.sold - soldIf(wanted: t.wanted, limit: min(t.room * baseRoom / nowRoom, shelf))) * margin)
        }
        add(.stock, -(t.lost - mean(open.map(\.lost))) * margin)
        return out
    }
}
