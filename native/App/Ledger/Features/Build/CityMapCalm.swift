import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Property
import Simulation

struct CityMapCalm: Equatable, Sendable {
    static let bundled = CityMapCalm()

    var middleFrom: Double = 0.55
    var detailFrom: Double = 0.9
    var closeFrom: Double = 1.5
    var namesUntil: Double = 1.0
    var rankFrom: [Double] = [0.45, 0.95, 1.8]
    var steps: Double = 4
    var opening: Double = 1.0
    var arrival: Double = 1.8
    var minimumZoom: Double = 0.2
    var cityWidths: Double = 1.3
    var namesFar = 12
    var namesMiddle = 8
    var tagsShown = 8
    var matchesShown = 12
    var verdictsShown = 12
    var notesShown = 6
    var gap = CGSize(width: 6, height: 5)
    var tagGap = CGSize(width: 26, height: 22)
    var nameGapFar = CGSize(width: 14, height: 14)
    var nameGapMiddle = CGSize(width: 40, height: 40)
    var good: Double = 0.67
    var bad: Double = 0.34
    var washRadius: Double = 84
    var washAlpha: Double = 0.34
    var washFar: Float = 0.6
    var washSelected: Float = 0.3
    var forestFar: Double = 0.5
    var dot: Double = 3.4
    var streetReach: Double = 3
}

struct CityMapChoice: Equatable, Sendable {
    enum Mode: Equatable, Sendable { case plain, vans, jobs }

    private(set) var layer: CityLayer?
    private(set) var mode: Mode = .plain

    mutating func pick(_ next: CityLayer) {
        layer = layer == next ? nil : next
        mode = .plain
    }

    mutating func pickVans() {
        layer = nil
        mode = mode == .vans ? .plain : .vans
    }

    mutating func pickJobs() {
        layer = nil
        mode = .jobs
    }

    mutating func clear() {
        layer = nil
        mode = .plain
    }
}

struct CityMapAsk: Equatable, Sendable {
    var mode: CityMapChoice.Mode = .plain
    var selection: String?
}

struct CityMapStep: Equatable, Sendable {
    var scale: CGFloat
    var detail: CityMapDetail
    var rank: Int
    var names: Bool

    init(zoom: CGFloat, calm: CityMapCalm = .bundled) {
        let real: Double = max(Double(zoom), 0.01)
        scale = CGFloat(pow(2, ((log2(real) * calm.steps) + 0.0001).rounded(.down) / calm.steps))
        detail = CityMapDetail.of(zoom: real)
        rank = CityMapDetail.pinRank(zoom: real) ?? 0
        names = real < calm.namesUntil
    }
}

struct CityMapVerdict: Equatable, Sendable {
    var placeID: String
    var at: CGPoint
    var good: Bool
}

struct CityMapDot: Equatable, Sendable {
    var at: CGPoint
    var offer: Bool
}

struct CityMapJobSpot: Equatable, Sendable {
    var placeID: String
    var text: String
    var at: CGPoint
}

struct CityMapCallout: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case name
        case price(plot: Bool)
        case own(CityMapOwn)
        case ownDot
        case verdict(good: Bool)
        case note(CityMapTagRead.Tone)
        case jam
        case job
    }

    var id: String
    var kind: Kind
    var at: CGPoint
    var text: String = ""
    var placeID: String?

    var box: CGRect {
        let words: CGFloat = CGFloat(text.count) * 8.4
        switch kind {
        case .name: return CGRect(x: -words / 2 - 5, y: -9, width: words + 10, height: 18)
        case .price: return CGRect(x: -words / 2 - 17, y: -30, width: words + 34, height: 27)
        case .own: return CGRect(x: -19, y: -44, width: 38, height: 44)
        case .ownDot: return CGRect(x: -6, y: -6, width: 12, height: 12)
        case .verdict: return CGRect(x: -10, y: -10, width: 20, height: 20)
        case .note(.plaque): return CGRect(x: -max(words / 2 + 12, 74), y: -74, width: max(words + 24, 148), height: 74)
        case .note: return CGRect(x: -words / 2 - 10, y: -58, width: words + 20, height: 27)
        case .jam: return CGRect(x: -words / 2 - 10, y: -30, width: words + 20, height: 27)
        case .job: return CGRect(x: -words / 2 - 26, y: 0, width: words + 52, height: 36)
        }
    }

    func frame(scale: CGFloat) -> CGRect {
        CGRect(x: at.x + box.minX / scale, y: at.y + box.minY / scale, width: box.width / scale, height: box.height / scale)
    }

    var isPrice: Bool { if case .price = kind { return true } else { return false } }
    var isVerdict: Bool { if case .verdict = kind { return true } else { return false } }
    var isNote: Bool { if case .note = kind { return true } else { return false } }
}

struct CityMapRoom {
    private var held: [Int: [CGRect]] = [:]
    private let cell: CGFloat

    init(scale: CGFloat) { cell = 160 / scale }

    private func keys(_ rect: CGRect) -> [Int] {
        var found: [Int] = []
        for column in Int((rect.minX / cell).rounded(.down))...Int((rect.maxX / cell).rounded(.down)) {
            for row in Int((rect.minY / cell).rounded(.down))...Int((rect.maxY / cell).rounded(.down)) { found.append(column &+ row &* 100_000) }
        }
        return found
    }

    func isFree(_ rect: CGRect) -> Bool { !keys(rect).contains { (held[$0] ?? []).contains { $0.intersects(rect) } } }

    mutating func keep(_ rect: CGRect) { for key in keys(rect) { held[key, default: []].append(rect) } }
}

struct CityMapContent: Sendable {
    var labels: [CityMapAreaLabel] = []
    var pins: [CityMapPin] = []
    var verdicts: [CityMapVerdict] = []
    var notes: [CityMapTag] = []
    var jams: [CGPoint] = []
    var jobs: [CityMapJobSpot] = []
    var layer: CityLayer?
    var searching = false

    func callouts(_ ask: CityMapAsk, step: CityMapStep, calm: CityMapCalm = .bundled) -> [CityMapCallout] {
        if let chosen = ask.selection { return only(chosen) }
        var room = CityMapRoom(scale: step.scale)
        var kept: [CityMapCallout] = []
        func add(_ one: CityMapCallout, gap: CGSize) -> Bool {
            let frame: CGRect = one.frame(scale: step.scale)
            guard room.isFree(frame.insetBy(dx: -gap.width / step.scale, dy: -gap.height / step.scale)) else { return false }
            room.keep(frame)
            kept.append(one)
            return true
        }
        let plain: Bool = ask.mode == .plain && layer == nil
        let close: Bool = step.detail == .street
        var mine: Set<String> = []
        for pin in pins {
            guard let own = pin.own else { continue }
            mine.insert(pin.placeID)
            if !add(Self.bubble(pin, own), gap: .zero) { _ = add(CityMapCallout(id: "own." + pin.placeID, kind: .ownDot, at: pin.at, placeID: pin.placeID), gap: .zero) }
        }
        if ask.mode == .jobs || plain && !searching && step.detail != .city {
            for job in jobs where ask.mode == .jobs || close || mine.contains(job.placeID) { _ = add(Self.job(job), gap: calm.gap) }
        }
        let priced: Bool = ask.mode == .plain && (layer == nil || layer == .prices || layer == .free)
        if priced && (searching || close) {
            for pin in pins where pin.own == nil && pin.rank <= step.rank && !pin.text.isEmpty { _ = add(Self.price(pin), gap: calm.tagGap) }
        }
        if ask.mode == .plain && layer != nil && searching {
            for verdict in verdicts where verdict.good || close && layer != .prices && layer != .free {
                _ = add(CityMapCallout(id: "verdict." + verdict.placeID, kind: .verdict(good: verdict.good), at: verdict.at, placeID: verdict.placeID), gap: calm.tagGap)
            }
        }
        if ask.mode == .plain && (layer != nil ? step.detail != .city : close && !searching) {
            for (number, note) in notes.enumerated() { _ = add(CityMapCallout(id: "note.\(number)." + note.text, kind: .note(note.tone), at: note.at, text: note.text), gap: calm.gap) }
        }
        if ask.mode == .plain && layer == .traffic {
            for (number, jam) in jams.enumerated() { _ = add(CityMapCallout(id: "jam.\(number)", kind: .jam, at: jam, text: "Jam"), gap: calm.gap) }
        }
        if plain && !searching && step.names {
            let gap: CGSize = step.detail == .city ? calm.nameGapFar : calm.nameGapMiddle
            for label in labels { _ = add(CityMapCallout(id: "name." + label.name, kind: .name, at: label.at, text: label.name), gap: gap) }
        }
        return kept
    }

    private func only(_ placeID: String) -> [CityMapCallout] {
        var found: [CityMapCallout] = []
        if let pin = pins.first(where: { $0.placeID == placeID }) {
            if let own = pin.own { found.append(Self.bubble(pin, own)) } else if !pin.text.isEmpty { found.append(Self.price(pin)) }
        }
        if let job = jobs.first(where: { $0.placeID == placeID }) { found.append(Self.job(job)) }
        return found
    }

    private static func bubble(_ pin: CityMapPin, _ own: CityMapOwn) -> CityMapCallout {
        CityMapCallout(id: "own." + pin.placeID, kind: .own(own), at: pin.at, placeID: pin.placeID)
    }

    private static func price(_ pin: CityMapPin) -> CityMapCallout {
        CityMapCallout(id: "price." + pin.placeID, kind: .price(plot: pin.kind == .plot), at: pin.at, text: pin.text, placeID: pin.placeID)
    }

    private static func job(_ job: CityMapJobSpot) -> CityMapCallout {
        CityMapCallout(id: "job." + job.placeID, kind: .job, at: job.at, text: job.text, placeID: job.placeID)
    }

    func seen(_ callouts: [CityMapCallout], in window: CGRect, zoom: CGFloat, step: CityMapStep, calm: CityMapCalm = .bundled) -> [CityMapCallout] {
        var names = 0, prices = 0, verdicts = 0, notes = 0
        let mostNames: Int = step.detail == .city ? calm.namesFar : calm.namesMiddle
        let mostPrices: Int = searching ? calm.matchesShown : calm.tagsShown
        return callouts.filter { (one: CityMapCallout) -> Bool in
            let frame: CGRect = one.frame(scale: zoom)
            guard frame.intersects(window), frame.minY >= window.minY else { return false }
            if one.kind == .name {
                names += 1
                return names <= mostNames
            }
            if one.isPrice {
                prices += 1
                return prices <= mostPrices
            }
            if one.isVerdict {
                verdicts += 1
                return verdicts <= calm.verdictsShown
            }
            if one.isNote {
                notes += 1
                return notes <= calm.notesShown
            }
            return true
        }
    }
}

extension CityMapScene {
    var content: CityMapContent {
        CityMapContent(labels: labels, pins: pins, verdicts: verdicts, notes: tags,
                       jams: traffic.filter { $0.level == 2 }.map { point(Double($0.road.bend.x), Double($0.road.bend.y)) },
                       layer: layer, searching: searching)
    }

    static func minimumZoom(view: CGSize, scene: CGSize, built: CGRect, calm: CityMapCalm = .bundled) -> CGFloat {
        let filled: CGFloat = max(view.width / max(scene.width, 1), view.height / max(scene.height, 1))
        let city: CGFloat = CGFloat(calm.cityWidths) * view.width / max(built.width, 1)
        let opening: CGFloat = CGFloat(calm.opening) * view.width / 390
        return max(filled, min(max(city, CGFloat(calm.minimumZoom)), opening))
    }
}

extension CityMapAreaLabel {
    static func chosen(_ hoods: [(label: CityMapAreaLabel, middle: CGPoint, radius: Double)], built: [CGPoint], heart: CGPoint) -> [CityMapAreaLabel] {
        var used: Set<String> = []
        return hoods.filter { hood in built.contains { hypot($0.x - hood.middle.x, $0.y - hood.middle.y) <= hood.radius } }
            .sorted { a, b in
                let near: CGFloat = hypot(a.middle.x - heart.x, a.middle.y - heart.y), far: CGFloat = hypot(b.middle.x - heart.x, b.middle.y - heart.y)
                return (near, a.label.name) < (far, b.label.name)
            }
            .map(\.label)
            .filter { !$0.name.isEmpty && used.insert($0.name).inserted }
    }
}

enum CityMapStreets {
    static func kept(_ streets: [(from: Int, to: Int, main: Bool, near: Bool)]) -> [Bool] {
        var kept = [Bool](repeating: true, count: streets.count)
        var ends: [Int: Int] = [:]
        var touching: [Int: [Int]] = [:]
        for (number, street) in streets.enumerated() {
            for end in [street.from, street.to] {
                ends[end, default: 0] += 1
                touching[end, default: []].append(number)
            }
        }
        var loose: [Int] = Array(streets.indices)
        while let number = loose.popLast() {
            let street = streets[number]
            guard kept[number], !street.main, !street.near, ends[street.from] == 1 || ends[street.to] == 1 else { continue }
            kept[number] = false
            for end in [street.from, street.to] {
                ends[end, default: 0] -= 1
                loose += (touching[end] ?? []).filter { kept[$0] }
            }
        }
        return kept
    }
}
