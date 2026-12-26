import Foundation
import GameCore
import Businesses
import Countries
import Finance
import Property

public struct PlotPoint: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct PlotSpot: Equatable, Sendable {
    public var item: String
    public var tile: String
    public var x: Double
    public var y: Double
}

public struct PlotLookRead: Equatable, Sendable {
    public var plot: AssetRef
    public var placeID: String?
    public var squareMetres: Double
    public var currency: Currency
    public var look: PremisesLook
    public var choices: [PremisesLookChoice]

    public static func == (a: PlotLookRead, b: PlotLookRead) -> Bool {
        a.plot == b.plot && a.placeID == b.placeID && a.squareMetres == b.squareMetres && a.currency.country == b.currency.country
            && a.currency.rate == b.currency.rate && a.look == b.look && a.choices == b.choices
    }
}

public enum PlotDressing {
    public static func cityDefault(area: CityArea) -> [PremisesLookItem] {
        let ids: [String]
        switch area {
        case .centre, .oldTown, .riverside: ids = ["lawn.mown", "trees.linden", "plants.boxes", "tables.bench"]
        case .harbour, .suburbs, .countryside: ids = ["lawn.meadow", "trees.linden"]
        }
        return ids.compactMap(PremisesLooks.item)
    }

    public static func shown(look: PremisesLook, week: Int, area: CityArea) -> [PremisesLookItem] {
        let own = PremisesLookSlot.allCases.compactMap { look.item($0, week: week).flatMap(PremisesLooks.item) }.filter(\.fitsPlot)
        if own.allSatisfy({ $0.slot == .lawn }) { return cityDefault(area: area).filter { def in !own.contains { $0.slot == def.slot } } + own }
        if own.contains(where: { $0.slot == .lawn }) { return own }
        return cityDefault(area: area).filter { $0.slot == .lawn } + own
    }
}

public enum PlotLayout {
    public static func place(polygon: [PlotPoint], pieces: [PremisesLookItem], seed: String, footprint: [PlotPoint] = []) -> [PlotSpot] {
        guard polygon.count >= 3 else { return [] }
        let area = squareMetres(polygon)
        var taken: [PlotPoint] = []
        var plans: [(item: PremisesLookItem, tile: String, rule: (count: Int, margin: Double, gap: Double), draw: Draw, points: [PlotPoint])] = []
        func next(_ draw: inout Draw) -> PlotPoint { PlotPoint(x: draw.between(polygon.map(\.x)), y: draw.between(polygon.map(\.y))) }
        func fits(_ p: PlotPoint, _ rule: (count: Int, margin: Double, gap: Double), _ others: [PlotPoint]) -> Bool {
            contains(polygon, p, margin: rule.margin) && others.allSatisfy { distance($0, p) >= rule.gap }
        }
        for slot in [PremisesLookSlot.sign, .trees, .tables, .lights, .plants] {
            guard let item = pieces.first(where: { $0.slot == slot }), let tile = item.art else { continue }
            var draw = Draw(text: seed + "." + slot.rawValue)
            let rule = rule(slot, squareMetres: area)
            var points: [PlotPoint] = []
            for _ in 0..<600 where points.count < rule.count {
                let p = next(&draw)
                guard fits(p, rule, taken) else { continue }
                taken.append(p)
                points.append(p)
            }
            plans.append((item, tile, rule, draw, points))
        }
        var spots: [PlotSpot] = []
        for plan in plans {
            var draw = plan.draw
            var found = plan.points.filter { clear(footprint, $0, margin: plan.rule.margin) }
            for _ in 0..<600 where found.count < plan.points.count {
                let p = next(&draw)
                guard clear(footprint, p, margin: plan.rule.margin), fits(p, plan.rule, taken) else { continue }
                taken.append(p)
                found.append(p)
            }
            spots += found.map { PlotSpot(item: plan.item.id, tile: plan.tile, x: $0.x, y: $0.y) }
        }
        if let item = pieces.first(where: { $0.slot == .fence }), let tile = item.art {
            spots += along(polygon).filter { clear(footprint, $0, margin: 0.5) }.map { PlotSpot(item: item.id, tile: tile, x: $0.x, y: $0.y) }
        }
        return spots
    }

    public static func unplaced(_ pieces: [PremisesLookItem], in spots: [PlotSpot]) -> [PremisesLookItem] {
        pieces.filter { item in item.art != nil && !spots.contains { $0.item == item.id } }
    }

    static func clear(_ footprint: [PlotPoint], _ p: PlotPoint, margin: Double) -> Bool {
        guard footprint.count >= 3 else { return true }
        if contains(footprint, p, margin: 0) { return false }
        var last = footprint[footprint.count - 1]
        for corner in footprint {
            let dx = last.x - corner.x, dy = last.y - corner.y
            let long = dx * dx + dy * dy
            let t = long > 0 ? max(0, min(1, ((p.x - corner.x) * dx + (p.y - corner.y) * dy) / long)) : 0
            if distance(p, PlotPoint(x: corner.x + t * dx, y: corner.y + t * dy)) < margin { return false }
            last = corner
        }
        return true
    }

    static func rule(_ slot: PremisesLookSlot, squareMetres: Double) -> (count: Int, margin: Double, gap: Double) {
        func share(_ each: Double, _ least: Int, _ most: Int) -> Int { min(most, max(least, Int(squareMetres / each))) }
        switch slot {
        case .trees: return (share(70, 2, 8), 2.2, 4)
        case .tables: return (share(250, 1, 3), 1.6, 3)
        case .lights: return (2, 1.2, 3)
        case .plants: return (share(90, 2, 6), 1.2, 2.5)
        default: return (1, 1, 2)
        }
    }

    public static func contains(_ polygon: [PlotPoint], _ p: PlotPoint, margin: Double) -> Bool {
        var inside = false
        var last = polygon[polygon.count - 1]
        for corner in polygon {
            if (corner.y > p.y) != (last.y > p.y) && p.x < (last.x - corner.x) * (p.y - corner.y) / (last.y - corner.y) + corner.x { inside.toggle() }
            let dx = last.x - corner.x, dy = last.y - corner.y
            let long = dx * dx + dy * dy
            let t = long > 0 ? max(0, min(1, ((p.x - corner.x) * dx + (p.y - corner.y) * dy) / long)) : 0
            if distance(p, PlotPoint(x: corner.x + t * dx, y: corner.y + t * dy)) < margin { return false }
            last = corner
        }
        return inside
    }

    static func squareMetres(_ polygon: [PlotPoint]) -> Double {
        var sum = 0.0
        var last = polygon[polygon.count - 1]
        for corner in polygon {
            sum += last.x * corner.y - corner.x * last.y
            last = corner
        }
        return abs(sum) / 2
    }

    static func along(_ polygon: [PlotPoint], step: Double = 2.6) -> [PlotPoint] {
        polygon.indices.flatMap { i -> [PlotPoint] in
            let a = polygon[i], b = polygon[(i + 1) % polygon.count]
            let count = max(1, Int(distance(a, b) / step))
            return (0..<count).map { j in
                let t = (Double(j) + 0.5) / Double(count)
                return PlotPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            }
        }
    }

    private static func distance(_ a: PlotPoint, _ b: PlotPoint) -> Double { ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot() }

    private struct Draw {
        var state: UInt64

        init(text: String) {
            state = text.utf8.reduce(0xCBF2_9CE4_8422_2325) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01B3 }
        }

        mutating func between(_ values: [Double]) -> Double {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z ^= z >> 31
            let low = values.min() ?? 0, high = values.max() ?? 0
            return low + (high - low) * Double(z % 1_000_000) / 1_000_000
        }
    }
}

extension GameState {
    func dressableGround(_ ref: AssetRef) -> Plot? {
        if let land = plot(ref) { return land }
        guard let record = holdings.record(ref), record.owner == playerOwner else { return nil }
        return building(record)?.plot
    }
}

public extension GameEngine {
    func plotLookRead(plot ref: AssetRef) -> PlotLookRead? {
        guard let plot = state.dressableGround(ref), let record = state.holdings.record(ref) else { return nil }
        let look = PremisesLooks.look(record)
        let currency = context.currency(plot.country, state)
        let choices = PremisesLooks.items.filter(\.fitsPlot).map { item in
            PremisesLookChoice(item: item, price: PremisesLooks.price(item, squareMetres: plot.sizeM2, currency: currency, inflation: state.economy.inflationIndex),
                               owned: look.owned.contains(item.id), chosen: look.chosen[item.slot.rawValue] == item.id, seats: 0, weeksLeft: 0)
        }
        return PlotLookRead(plot: ref, placeID: state.cityPlaceID(of: ref), squareMetres: plot.sizeM2, currency: currency, look: look, choices: choices)
    }

    func plotDressing(placeID: String, area: CityArea) -> [PremisesLookItem] {
        let look = state.cityRecord(placeID: placeID).map { PremisesLooks.look($0) } ?? PremisesLook()
        return PlotDressing.shown(look: look, week: state.week, area: area)
    }

    @discardableResult
    mutating func usePlotLook(plot ref: AssetRef, itemID: String) -> SettingResult {
        guard let read = plotLookRead(plot: ref) else { return .refused("This plot is not yours.") }
        guard let choice = read.choices.first(where: { $0.id == itemID }) else { return .refused("That does not go on a plot.") }
        if choice.chosen { return .unchanged }
        if !choice.owned && state.cash < choice.price { return .refused("Not enough cash.") }
        return applySetting(probe: { $0.premisesLookSnapshot(ref) }) { s, _, _ in
            guard let record = s.holdings.record(ref) else { return }
            var look = PremisesLooks.look(record)
            if !choice.owned {
                Payments.playerPays(&s, choice.price, label: "Plot decoration")
                s.books.add("oth", choice.price)
                look.owned.append(itemID)
            }
            look.chosen[choice.item.slot.rawValue] = itemID
            s.setBuildingDetail(ref, BuildingDetail.look, JSONValue(encoding: look))
        }
    }

    @discardableResult
    mutating func clearPlotLook(plot ref: AssetRef, slot: PremisesLookSlot) -> SettingResult {
        guard state.dressableGround(ref) != nil, let record = state.holdings.record(ref) else { return .refused("This plot is not yours.") }
        var look = PremisesLooks.look(record)
        guard look.chosen[slot.rawValue] != nil else { return .unchanged }
        look.chosen[slot.rawValue] = nil
        let kept = look
        return applySetting(probe: { $0.premisesLookSnapshot(ref) }) { s, _, _ in
            s.setBuildingDetail(ref, BuildingDetail.look, JSONValue(encoding: kept))
        }
    }
}
