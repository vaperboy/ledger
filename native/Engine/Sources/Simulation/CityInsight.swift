import Foundation
import Countries
import Property

public struct CityReason: Equatable, Sendable {
    public var good: Bool
    public var text: String

    public init(good: Bool, text: String) {
        self.good = good
        self.text = text
    }
}

public enum CityLayer: String, CaseIterable, Identifiable, Sendable {
    case customers, prices, traffic, noise, free

    public var id: String { rawValue }
}

public enum CityInsight {
    static let noisyKinds: Set<CityPlaceKind> = [.warehouse]
    static let noisyTrades: Set<String> = ["nightclub", "workshop", "factory"]

    public static func reasons(for placeID: String, in read: CityMapRead, limit: Int = 4) -> [CityReason] {
        guard let found = read.place(placeID) else { return [] }
        let town = CityFootfall.town(read)
        guard let inputs = read.customerInputs(for: placeID) else { return [] }
        var list: [CityReason] = []
        let around = Double(inputs.residents + inputs.workers)
        if town.people > 0 {
            if around >= town.people * 1.15 { list.append(CityReason(good: true, text: "\(inputs.residents + inputs.workers) people live or work a short walk away")) }
            else if around <= town.people * 0.75 { list.append(CityReason(good: false, text: "Only \(inputs.residents + inputs.workers) people live or work a short walk away")) }
        }
        let passing = Double(inputs.hourlyPassing.reduce(0, +))
        if town.passing > 0 {
            if passing >= town.passing * 1.15 { list.append(CityReason(good: true, text: "More people walk past than on most streets")) }
            else if passing <= town.passing * 0.75 { list.append(CityReason(good: false, text: "Few people walk past here")) }
        }
        if inputs.neighbours.contains(where: { $0.mine }) { list.append(CityReason(good: false, text: "Your own business is close by")) }
        let others = inputs.neighbours.filter { !$0.mine && $0.trade != nil }.count
        if others >= 3 { list.append(CityReason(good: true, text: "\(others) businesses nearby draw people to the street")) }
        if let trade = found.holder?.trade {
            let same = inputs.neighbours.filter { $0.trade == trade }.count
            if same > 0 { list.append(CityReason(good: false, text: "\(same) of the same trade close by share the customers")) }
        }
        if list.count < limit && found.place.floorM2 > 0 && found.customerCapacity > 0 { list.append(CityReason(good: true, text: "Room for \(found.customerCapacity) customers")) }
        if list.count < limit && !found.zoneName.isEmpty && !found.allowed.isEmpty { list.append(CityReason(good: true, text: "\(found.zoneName) allows \(found.allowed.prefix(3).joined(separator: ", ").lowercased())")) }
        return Array(list.prefix(limit))
    }

    public static func raw(_ layer: CityLayer, _ read: CityPlaceRead) -> Double {
        switch layer {
        case .customers: return Double(read.place.footfall)
        case .prices: return Double(read.landValue) / Double(max(1, read.place.landM2))
        case .noise: return noisyKinds.contains(read.place.kind) || noisyTrades.contains(read.holder?.trade ?? "") ? 1 : 0
        case .free: return read.status == .free ? 1 : 0
        case .traffic: return 0
        }
    }

    public static func heat(_ layer: CityLayer, places: [CityPlaceRead]) -> [String: Double] {
        let values = places.map { raw(layer, $0) }
        if layer == .noise || layer == .free || layer == .traffic {
            return Dictionary(zip(places.map(\.id), values).filter { $0.1 > 0 }.map { ($0.0, $0.1) }, uniquingKeysWith: { first, _ in first })
        }
        let sorted = values.sorted()
        guard let low = sorted.first, let high = sorted.last else { return [:] }
        if high <= low { return Dictionary(places.map { ($0.id, 0.5) }, uniquingKeysWith: { first, _ in first }) }
        var rank: [Double: Double] = [:]
        for (index, value) in sorted.enumerated() where rank[value] == nil { rank[value] = Double(index) / Double(sorted.count - 1) }
        return Dictionary(zip(places.map(\.id), values).map { ($0.0, rank[$0.1] ?? 0) }, uniquingKeysWith: { first, _ in first })
    }
}
