import Foundation
import GameCore
import Businesses

public enum TutorialStep: String, CaseIterable, Sendable {
    case chooseTrade, setUpCompany, signCompany, findPlace, buyGear, pickProduct, orderGoods, openDoors, setPrice, nextDay, marketing, customers, suppliers, hire, team, money, phone, bank, tax, insurance, goal, map, finish

    public var isFounding: Bool { self == .chooseTrade || self == .setUpCompany || self == .signCompany }

    var following: TutorialStep? {
        let all: [TutorialStep] = TutorialStep.allCases
        guard let i = all.firstIndex(of: self), i + 1 < all.count else { return nil }
        return all[i + 1]
    }

    init?(saved raw: String) {
        switch raw {
        case "openCompany", "pickSupplier": self = .setPrice
        case "buyStock": self = .hire
        case "equipment": self = .team
        default: self.init(rawValue: raw)
        }
    }
}

public enum TutorialPlace: Sendable {
    case tradeList, setupForm

    var step: TutorialStep {
        switch self {
        case .tradeList: return .chooseTrade
        case .setupForm: return .setUpCompany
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

    public static func hasLiveCompany(_ s: GameState) -> Bool {
        s.companies.contains(where: { (c: Company) -> Bool in c.status.isLive })
    }

    static func staffCount(_ s: GameState) -> Int {
        s.companies.first(where: { (c: Company) -> Bool in c.status.isLive }).map { (c: Company) -> Int in s.staff(of: c).count } ?? 0
    }

    static func put(_ s: inout GameState, _ step: TutorialStep) {
        var v: JSONValue = .object(["step": .string(step.rawValue)])
        if step == .hire { v["staff"] = .number(Double(staffCount(s))) }
        s.rest[key] = v
    }

    static func hiredSomeone(_ s: GameState) -> Bool {
        guard step(s) == .hire, let v = s.rest[key], !v["staff"].isNull else { return false }
        return staffCount(s) > v["staff"].int
    }

    public static func start(_ s: inout GameState) {
        put(&s, hasLiveCompany(s) ? .findPlace : .chooseTrade)
    }

    public static func advance(_ s: inout GameState, from done: TutorialStep) {
        guard step(s) == done else { return }
        if let next = done.following { put(&s, next) } else { finish(&s) }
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
        guard let current = step(s) else { return }
        let live: Bool = hasLiveCompany(s)
        if current.isFounding {
            if live { put(&s, .findPlace) }
        } else if !live {
            finish(&s)
        } else if hiredSomeone(s) {
            advance(&s, from: .hire)
        }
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
        if step.isFounding { return false }
        guard let co = tutorialCompany else { return true }
        switch step {
        case .chooseTrade, .setUpCompany, .signCompany, .nextDay, .money, .bank, .tax, .goal, .map, .finish:
            return false
        case .findPlace:
            return setUpStepSettled(co, .place)
        case .buyGear:
            return setUpStepSettled(co, .equipment)
        case .pickProduct:
            return co.status == .closed || !salesItems(companyID: co.id).isEmpty || salesItemChoices(companyID: co.id).isEmpty
        case .orderGoods:
            return setUpStepSettled(co, .goods)
        case .openDoors:
            return co.status != .setup
        case .setPrice:
            return co.status != .open || !salesItems(companyID: co.id).contains { (i: SalesItem) -> Bool in i.priceSetter.isOwner }
        case .marketing, .customers:
            return co.status != .open
        case .suppliers:
            return supplierGoods(companyID: co.id).isEmpty
        case .hire:
            return hireBlock(companyID: co.id) != nil
        case .team:
            return state.staff(of: co).isEmpty
        case .phone:
            return !FeatureUnlocks.isUnlocked(.phone, state)
        case .insurance:
            return !FeatureUnlocks.isUnlocked(.insurance, state) || !FeatureUnlocks.isUnlocked(.phone, state)
        }
    }

    private func setUpStepSettled(_ co: Company, _ kind: SetUpStep.Kind) -> Bool {
        guard co.status == .setup, let step = companySetUp(companyID: co.id)?.steps.first(where: { $0.kind == kind }) else { return true }
        return !step.needed || step.done
    }

    var tutorialNeedsSettle: Bool {
        guard let step = tutorialStep else { return false }
        if step.isFounding { return Tutorial.hasLiveCompany(state) }
        return !Tutorial.hasLiveCompany(state) || Tutorial.hiredSomeone(state) || tutorialCannotBeDone(step)
    }

    var tutorialCompany: Company? { state.companies.first(where: { (c: Company) -> Bool in c.status.isLive }) }
    var tutorialFounding: Bool { tutorialStep?.isFounding ?? false }
    var tutorialHoldsSetup: Bool { tutorialStep.map { (st: TutorialStep) -> Bool in st.isFounding || st == .pickProduct || st == .setPrice || st == .nextDay } ?? false }

    mutating func markMessageRead(_ id: Int) {
        update { s, _, _ in
            guard let i = s.messages.firstIndex(where: { (m: Message) -> Bool in m.id == id }), !s.messages[i].isRead else { return }
            s.messages[i].isRead = true
        }
    }

    mutating func tutorialRestart() {
        update { s, _, _ in Tutorial.start(&s) }
        settleTutorial()
    }

    mutating func tutorialFinish() { update { s, _, _ in Tutorial.finish(&s) } }
}
