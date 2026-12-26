import Foundation

enum CoachStop: Hashable {
    case founderFace, founderName, founderCountry
    case nextDay, homeCompany
    case startBusiness, tradeList, tradeOpen, mapChoose, cityPicker, foundName, foundSign, foundPay, registeredSetUp, dealNext, dealSign
    case setUpPlace, setUpGear, setUpSell, setUpGoods, takeLoan, openDoors, openingOrder
    case firstItemRow, itemPrice
    case companyBar, manageGrid, managePrices, manageCustomers, manageStock, manageSuppliers, manageTeam, manageMarketing, teamHire
    case marketingChoose, marketingAsk, marketingRunning
    case customersPage, supplierList, teamWall, results
    case hireRole, hireApplicant, hireActions, hireWait, hireTalk
    case phoneHome, phoneApp(String), homeBank, homeGoals
    case bankAccount, bankTaxTab, bankTax, insuranceHome, goalsPage
    case tabBar, customTab, tabItem(String)
    case mapActions
    case groupCard
    case appHeader
    case back, sheetBack, sheetClose

    var onBar: Bool {
        switch self {
        case .nextDay, .tabBar, .customTab, .tabItem: return true
        default: return false
        }
    }

    var isArea: Bool {
        switch self {
        case .customersPage, .supplierList, .teamWall, .results, .phoneHome, .bankAccount, .bankTax, .insuranceHome, .goalsPage, .manageGrid, .itemPrice, .hireWait, .cityPicker, .marketingRunning: return true
        default: return false
        }
    }
}

struct CoachMark: Equatable {
    var stop: CoachStop
    var text: String
    var fallback: CoachStop? = nil
    var patient: Bool = false
    var inSheet: Bool = false
    var ack: String? = nil
}

enum CoachSight: Equatable {
    case seen(CGRect), above(CGRect), below(CGRect)

    var rect: CGRect {
        switch self {
        case .seen(let r), .above(let r), .below(let r): return r
        }
    }

    var isSeen: Bool {
        if case .seen = self { return true }
        return false
    }

    static func of(_ rect: CGRect, width: CGFloat, viewport: CGRect, area: Bool) -> CoachSight? {
        guard rect.width > 8, rect.height > 8, rect.midX >= 0, rect.midX <= width else { return nil }
        let part: CGRect = rect.intersection(viewport)
        let height: CGFloat = part.isNull ? 0 : part.height
        let breadth: CGFloat = part.isNull ? 0 : part.width
        let needed: CGFloat = min(rect.width, viewport.width) * min(rect.height, viewport.height) * 0.85
        if height > 8, breadth * height >= needed || (area && height >= 120) { return .seen(part) }
        return rect.midY > viewport.midY ? .below(rect) : .above(rect)
    }
}

enum CoachBlocker: Hashable {
    case menu, popup, sheet, film, keyboard, transition, toast
}

struct CoachScene: Equatable {
    var sights: [CoachStop: CoachSight] = [:]
    var blockers: Set<CoachBlocker> = []
    var idle: TimeInterval = 0
    var openTab: String? = nil
}

enum CoachTiming {
    static let calm: TimeInterval = 0.1
    static let lost: TimeInterval = 2
    static let ring: TimeInterval = 8
    static let arrow: TimeInterval = 13
    static let done: TimeInterval = 1

    static let marks: [TimeInterval] = [lost, ring, arrow]
}

enum CoachHelp: Equatable {
    case glow, ring, arrow

    static func after(_ idle: TimeInterval) -> CoachHelp {
        if idle >= CoachTiming.arrow { return .arrow }
        return idle >= CoachTiming.ring ? .ring : .glow
    }
}

enum CoachCueKind: Equatable {
    case point, scrollUp, scrollDown, wayOut, stuck, done
}

struct CoachCue: Equatable {
    var kind: CoachCueKind
    var stop: CoachStop? = nil
    var text: String
    var help: CoachHelp = .glow
    var ack: String? = nil

    var identity: String { "\(kind)|\(stop.map { "\($0)" } ?? "")|\(text)" }
}

struct CoachRouteWords: Equatable {
    var back: String
    var home: String
    var close: String
    var scrollUp: String
    var scrollDown: String
    var stuck: String
    var later: String
    var homeStop: CoachStop
}

enum CoachDirector {
    static func cue(marks: [CoachMark], scene: CoachScene, words: CoachRouteWords, done: String? = nil, guides: Bool = true) -> CoachCue? {
        if scene.blockers.contains(where: { (b: CoachBlocker) -> Bool in b != .sheet }) { return nil }
        let sheet: Bool = scene.blockers.contains(.sheet)
        if let done { return sheet ? nil : CoachCue(kind: .done, text: done) }
        if sheet { return inSheet(marks: marks, scene: scene, words: words, guides: guides) }
        for mark in marks {
            if let open = scene.openTab, mark.stop == .tabItem(open) { continue }
            guard let found = sight(mark, scene) else { continue }
            let stop: CoachStop = found.stop
            switch found.sight {
            case .seen:
                if mark.patient && scene.idle < CoachTiming.ring { return nil }
                return CoachCue(kind: .point, stop: stop, text: mark.text, help: CoachHelp.after(scene.idle), ack: mark.ack)
            case .above:
                return CoachCue(kind: .scrollUp, stop: stop, text: words.scrollUp, ack: mark.ack)
            case .below:
                return CoachCue(kind: .scrollDown, stop: stop, text: words.scrollDown, ack: mark.ack)
            }
        }
        guard guides, scene.idle >= CoachTiming.lost else { return nil }
        if scene.sights[.back]?.isSeen == true { return CoachCue(kind: .wayOut, stop: .back, text: words.back, help: .arrow) }
        if scene.sights[words.homeStop]?.isSeen == true { return CoachCue(kind: .wayOut, stop: words.homeStop, text: words.home, help: .arrow) }
        return scene.idle >= CoachTiming.ring ? CoachCue(kind: .stuck, text: words.stuck, ack: words.later) : nil
    }

    private static func inSheet(marks: [CoachMark], scene: CoachScene, words: CoachRouteWords, guides: Bool) -> CoachCue? {
        for mark in marks where mark.inSheet {
            guard let found = sight(mark, scene), found.sight.isSeen else { continue }
            guard scene.idle >= CoachTiming.ring else { return nil }
            return CoachCue(kind: .point, stop: found.stop, text: mark.text, help: CoachHelp.after(scene.idle), ack: mark.ack)
        }
        guard guides, scene.idle >= CoachTiming.lost else { return nil }
        if scene.sights[.sheetBack]?.isSeen == true { return CoachCue(kind: .wayOut, stop: .sheetBack, text: words.back, help: .arrow) }
        guard scene.sights[.sheetClose]?.isSeen == true else { return nil }
        return CoachCue(kind: .wayOut, stop: .sheetClose, text: words.close, help: .arrow)
    }

    private static func sight(_ mark: CoachMark, _ scene: CoachScene) -> (stop: CoachStop, sight: CoachSight)? {
        if let s = scene.sights[mark.stop] { return (mark.stop, s) }
        if let f = mark.fallback, let s = scene.sights[f] { return (f, s) }
        return nil
    }
}

struct CoachPlacement: Equatable {
    var hole: CGRect?
    var atBottom: Bool
    var maxHeight: CGFloat

    static func fit(hole: CGRect?, bubble: CGFloat, top: CGFloat, bottom: CGFloat, gap: CGFloat) -> CoachPlacement {
        let full: CGFloat = max(0, bottom - top)
        guard var lit = hole else { return CoachPlacement(hole: nil, atBottom: false, maxHeight: full) }
        var above: CGFloat = lit.minY - gap - top
        var below: CGFloat = bottom - lit.maxY - gap
        if above >= bubble { return CoachPlacement(hole: lit, atBottom: false, maxHeight: above) }
        if below >= bubble { return CoachPlacement(hole: lit, atBottom: true, maxHeight: below) }
        let start: CGFloat = top + bubble + gap
        if lit.maxY - start >= 44 {
            lit.size.height = lit.maxY - start
            lit.origin.y = start
            above = bubble
            return CoachPlacement(hole: lit, atBottom: false, maxHeight: above)
        }
        let kept: CGFloat = max(44, bottom - gap - bubble - lit.minY)
        if kept < lit.height {
            lit.size.height = kept
            below = bottom - lit.maxY - gap
        }
        let atBottom: Bool = below >= above
        return CoachPlacement(hole: lit, atBottom: atBottom, maxHeight: max(0, atBottom ? below : above))
    }
}
