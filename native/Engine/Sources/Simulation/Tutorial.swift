import Foundation
import GameCore
import Businesses

public enum TutorialStep: String, CaseIterable, Sendable {
    case setPrice, buyStock, hire, equipment, nextDay, readResult

    var following: TutorialStep? {
        let all: [TutorialStep] = TutorialStep.allCases
        guard let i = all.firstIndex(of: self), i + 1 < all.count else { return nil }
        return all[i + 1]
    }

    init?(saved raw: String) {
        switch raw {
        case "openCompany", "pickSupplier": self = .setPrice
        case "openInbox", "readInbox", "claimGoal": self = .readResult
        default: self.init(rawValue: raw)
        }
    }
}

public enum TutorialPlace: Sendable {
    case stock, hiring, equipment, result

    var step: TutorialStep {
        switch self {
        case .stock: return .buyStock
        case .hiring: return .hire
        case .equipment: return .equipment
        case .result: return .readResult
        }
    }
}

public enum Tutorial {
    public static let key = "tutorial"

    public static func step(_ s: GameState) -> TutorialStep? {
        guard let v = s.rest[key], !v.isNull, !v["done"].bool else { return nil }
        return TutorialStep(saved: v["step"].string)
    }

    public static func isComplete(_ s: GameState) -> Bool { step(s) == nil }

    public static func start(_ s: inout GameState) {
        s.rest[key] = .object(["step": .string(TutorialStep.allCases[0].rawValue)])
    }

    public static func advance(_ s: inout GameState, from done: TutorialStep) {
        guard step(s) == done else { return }
        if let next = done.following { s.rest[key] = .object(["step": .string(next.rawValue)]) } else { finish(&s) }
    }

    public static func finish(_ s: inout GameState) {
        guard s.rest[key] != nil else { return }
        s.rest[key] = .object(["done": .bool(true)])
    }

    public static let stepCount: Int = TutorialStep.allCases.count

    public static func position(_ s: GameState) -> Int? {
        guard let st = step(s), let i = TutorialStep.allCases.firstIndex(of: st) else { return nil }
        return i + 1
    }

    public static func sync(_ s: inout GameState) {
        guard step(s) != nil else { return }
        if !s.companies.contains(where: { (c: Company) -> Bool in c.status.isLive }) { finish(&s) }
    }
}

public extension GameEngine {
    var tutorialStep: TutorialStep? { Tutorial.step(state) }
    var tutorialPosition: Int? { Tutorial.position(state) }
    var tutorialComplete: Bool { Tutorial.isComplete(state) }

    mutating func tutorialAdvance(from step: TutorialStep) {
        update { s, _, _ in Tutorial.advance(&s, from: step) }
        settleTutorial()
    }

    mutating func tutorialSaw(_ place: TutorialPlace) {
        tutorialAdvance(from: place.step)
    }

    mutating func settleTutorial() {
        update { s, _, _ in Tutorial.sync(&s) }
        for _ in 0..<Tutorial.stepCount {
            guard let step = tutorialStep, tutorialCannotBeDone(step) else { return }
            update { s, _, _ in Tutorial.advance(&s, from: step) }
        }
    }

    func tutorialCannotBeDone(_ step: TutorialStep) -> Bool {
        guard let co = tutorialCompany else { return true }
        switch step {
        case .setPrice:
            return !salesItems(companyID: co.id).contains { (i: SalesItem) -> Bool in i.priceSetter.isOwner }
        case .hire:
            return hireBlock(companyID: co.id) != nil
        case .equipment:
            let r = equipmentRelevance(companyID: co.id)
            return !(r.machines || r.vehicles || r.software)
        case .buyStock, .nextDay, .readResult:
            return false
        }
    }

    var tutorialCompany: Company? { state.companies.first(where: { (c: Company) -> Bool in c.status.isLive }) }

    mutating func markMessageRead(_ id: Int) {
        update { s, _, _ in
            guard let i = s.inbox.firstIndex(where: { (m: Message) -> Bool in m.id == id }), !s.inbox[i].isRead else { return }
            s.inbox[i].isRead = true
        }
    }

    mutating func tutorialRestart() {
        update { s, _, _ in Tutorial.start(&s) }
        settleTutorial()
    }

    mutating func tutorialFinish() { update { s, _, _ in Tutorial.finish(&s) } }
}
