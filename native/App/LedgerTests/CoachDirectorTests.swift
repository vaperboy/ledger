import XCTest
import Simulation
import GameCore
@testable import Ledger

final class CoachDirectorTests: XCTestCase {
    private let script = CoachScript(names: CoachNames(home: "Home", phone: "Phone", bank: "Bank", insurance: "Atlas", goals: "Goals", tax: "Tax",
                                                       homeTab: "company", phoneTab: "phone"))
    private let rect = CGRect(x: 20, y: 300, width: 200, height: 60)

    private func cue(_ step: TutorialStep, _ sights: [CoachStop: CoachSight], blockers: Set<CoachBlocker> = [], idle: TimeInterval = 0,
                     done: String? = nil) -> CoachCue? {
        CoachDirector.cue(marks: script.marks(step), scene: CoachScene(sights: sights, blockers: blockers, idle: idle), words: script.routeWords, done: done)
    }

    private var everyMark: [CoachMark] { TutorialStep.allCases.flatMap { (s: TutorialStep) -> [CoachMark] in script.marks(s) } + script.intro }

    func testWaitsWhileASheetIsOpen() {
        XCTAssertNil(cue(.nextDay, [.nextDay: .seen(rect)], blockers: [.sheet]))
        XCTAssertNil(cue(.bank, [.bankAccount: .seen(rect)], blockers: [.sheet], idle: 2))
    }

    func testAsksToCloseASheetAfterAWhile() {
        let found = cue(.nextDay, [.sheetClose: .seen(rect)], blockers: [.sheet], idle: CoachTiming.lost)
        XCTAssertEqual(found?.kind, .wayOut)
        XCTAssertEqual(found?.stop, .sheetClose)
    }

    func testHelpsInsideTheSheetThatTheStepNeeds() {
        XCTAssertNil(cue(.setPrice, [.itemPrice: .seen(rect)], blockers: [.sheet], idle: 0))
        XCTAssertEqual(cue(.setPrice, [.itemPrice: .seen(rect)], blockers: [.sheet], idle: CoachTiming.ring)?.stop, .itemPrice)
    }

    func testWaitsForPopupsFilmsMenusKeyboardsAndMovingPages() {
        for blocker in [CoachBlocker.popup, .film, .menu, .keyboard, .transition, .toast] {
            XCTAssertNil(cue(.nextDay, [.nextDay: .seen(rect)], blockers: [blocker], idle: 20), "\(blocker)")
            XCTAssertNil(cue(.nextDay, [.nextDay: .seen(rect)], blockers: [blocker, .sheet], idle: 20, done: "Yes"), "\(blocker)")
        }
    }

    func testAnotherTabAsksToGoHomeOnlyWhenIdle() {
        let sights: [CoachStop: CoachSight] = [.tabItem("company"): .seen(rect)]
        XCTAssertNil(cue(.setPrice, sights, idle: 0))
        let found = cue(.setPrice, sights, idle: CoachTiming.lost)
        XCTAssertEqual(found?.stop, .tabItem("company"))
        XCTAssertEqual(found?.text, "Tap Home at the bottom.")
    }

    func testASubPageAsksForBackFirst() {
        let sights: [CoachStop: CoachSight] = [.back: .seen(rect), .tabItem("company"): .seen(rect)]
        let found = cue(.setPrice, sights, idle: CoachTiming.lost)
        XCTAssertEqual(found?.stop, .back)
        XCTAssertEqual(found?.text, "Go back. Tap the arrow at the top.")
    }

    func testAPageWithNoWayOutOffersLater() {
        XCTAssertNil(cue(.bank, [:], idle: CoachTiming.lost))
        XCTAssertEqual(cue(.bank, [:], idle: CoachTiming.ring)?.ack, CoachScript.later)
    }

    func testIdleTimeAddsARingAndThenAnArrow() {
        XCTAssertEqual(cue(.nextDay, [.nextDay: .seen(rect)])?.help, .glow)
        XCTAssertEqual(cue(.nextDay, [.nextDay: .seen(rect)], idle: CoachTiming.ring)?.help, .ring)
        XCTAssertEqual(cue(.nextDay, [.nextDay: .seen(rect)], idle: CoachTiming.arrow)?.help, .arrow)
    }

    func testATouchPutsTheHelpBackToTheStart() {
        XCTAssertEqual(cue(.nextDay, [.nextDay: .seen(rect)], idle: CoachTiming.arrow)?.help, .arrow)
        XCTAssertEqual(cue(.nextDay, [.nextDay: .seen(rect)], idle: 0)?.help, .glow)
    }

    func testAskToScrollWhenTheTargetIsOutOfSight() {
        XCTAssertEqual(cue(.money, [.results: .below(rect)])?.text, "Scroll down.")
        XCTAssertEqual(cue(.money, [.results: .above(rect)])?.text, "Scroll up.")
    }

    func testShowsWhatWasDoneBeforeTheNextStep() {
        XCTAssertEqual(cue(.customers, [.homeCompany: .seen(rect)], done: script.done(.nextDay))?.kind, .done)
    }

    func testASavedStepResumesOnItsTarget() throws {
        let saved = try XCTUnwrap(TutorialStep(rawValue: TutorialStep.bank.rawValue))
        XCTAssertEqual(cue(saved, [.tabItem("phone"): .seen(rect)])?.stop, .tabItem("phone"))
    }

    func testSightsKnowWhatIsReallyOnScreen() {
        let page = CGRect(x: 0, y: 0, width: 390, height: 700)
        XCTAssertEqual(CoachSight.of(rect, width: 390, viewport: page, area: false), .seen(rect))
        XCTAssertNil(CoachSight.of(rect.offsetBy(dx: 390, dy: 0), width: 390, viewport: page, area: false))
        let low = rect.offsetBy(dx: 0, dy: 600)
        XCTAssertEqual(CoachSight.of(low, width: 390, viewport: page, area: false), .below(low))
        let high = rect.offsetBy(dx: 0, dy: -340)
        XCTAssertEqual(CoachSight.of(high, width: 390, viewport: page, area: false), .above(high))
        XCTAssertEqual(CoachSight.of(CGRect(x: 0, y: 200, width: 390, height: 900), width: 390, viewport: page, area: true)?.isSeen, true)
    }

    func testTheBubbleNeverCoversItsTarget() {
        for y in stride(from: CGFloat(10), to: 500, by: 35) {
            for height in [CGFloat(44), 120, 300, 520] {
                let place = CoachPlacement.fit(hole: CGRect(x: 16, y: y, width: 288, height: height), bubble: 150, top: 8, bottom: 480, gap: 16)
                guard let lit = place.hole else { return XCTFail("no hole") }
                let bubble: CGRect = place.atBottom ? CGRect(x: 16, y: 480 - min(150, place.maxHeight), width: 288, height: min(150, place.maxHeight))
                    : CGRect(x: 16, y: 8, width: 288, height: min(150, place.maxHeight))
                XCTAssertTrue(lit.intersection(bubble).isNull || lit.intersection(bubble).height < 1 || y > 330, "\(y) \(height) \(lit) \(bubble)")
            }
        }
    }

    func testTheNextStepWaitsWhileAPageCoversItsTarget() {
        let deeper: [CoachStop: CoachSight] = [.back: .seen(rect)]
        XCTAssertNil(cue(.nextDay, deeper, idle: 0))
        let found = cue(.nextDay, deeper, idle: CoachTiming.lost)
        XCTAssertEqual(found?.kind, .wayOut)
        XCTAssertEqual(found?.stop, .back)
        XCTAssertEqual(found?.help, .arrow)
    }

    func testTheStepReturnsOnceThePageIsClosed() {
        XCTAssertEqual(cue(.nextDay, [.nextDay: .seen(rect)])?.stop, .nextDay)
        XCTAssertEqual(cue(.nextDay, [.nextDay: .seen(rect)])?.kind, .point)
    }

    func testAPageSheetAsksToGoBackWithAnArrow() {
        let found = cue(.nextDay, [.sheetBack: .seen(rect)], blockers: [.sheet], idle: CoachTiming.lost)
        XCTAssertEqual(found?.stop, .sheetBack)
        XCTAssertEqual(found?.text, "Go back. Tap the arrow at the top.")
        XCTAssertEqual(found?.help, .arrow)
    }

    func testTheMapStepSeesThatTheMapIsOpen() {
        let onMap: CoachScene = CoachScene(sights: [.mapActions: .seen(rect), .tabItem("build"): .seen(rect)], openTab: "build")
        let here: CoachCue? = CoachDirector.cue(marks: script.marks(.map), scene: onMap, words: script.routeWords)
        XCTAssertEqual(here?.stop, .mapActions)
        XCTAssertEqual(here?.ack, CoachScript.gotIt)
    }

    func testAStepNeverAsksForATabThatIsAlreadyOpen() {
        for (step, tab) in [(TutorialStep.map, "build"), (.phone, "phone"), (.bank, "phone")] {
            let bar: [CoachStop: CoachSight] = [.tabItem(tab): .seen(rect)]
            XCTAssertNil(CoachDirector.cue(marks: script.marks(step), scene: CoachScene(sights: bar, openTab: tab), words: script.routeWords))
            let later: CoachCue? = CoachDirector.cue(marks: script.marks(step), scene: CoachScene(sights: bar, idle: CoachTiming.ring, openTab: tab), words: script.routeWords)
            XCTAssertEqual(later?.ack, CoachScript.later)
            XCTAssertEqual(CoachDirector.cue(marks: script.marks(step), scene: CoachScene(sights: bar), words: script.routeWords)?.stop, .tabItem(tab))
        }
    }

    func testTheMapItselfCarriesTheMapMark() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<2 { root.deleteLastPathComponent() }
        let line = try String(contentsOf: root.appendingPathComponent("Ledger/Features/Build/CityMapSearch.swift"), encoding: .utf8)
        XCTAssertTrue(line.contains(".coachAnchor(.mapActions)"))
    }

    func testAStopOfEightSecondsStartsThePulse() {
        XCTAssertEqual(CoachTiming.ring, 8)
        XCTAssertEqual(cue(.nextDay, [.nextDay: .seen(rect)], idle: 7)?.help, .glow)
        XCTAssertEqual(cue(.nextDay, [.nextDay: .seen(rect)], idle: 8)?.help, .ring)
    }

    func testEveryFoundingPageHasItsOwnStep() {
        let pages: [CoachStop] = [.startBusiness, .tradeList, .tradeOpen, .foundName, .foundSign, .foundPay, .registeredSetUp]
        let words: [String] = pages.compactMap { (p: CoachStop) -> String? in cue(.signCompany, [p: .seen(rect)])?.text }
        XCTAssertEqual(words.count, pages.count)
        XCTAssertEqual(Set(words).count, pages.count)
        XCTAssertEqual(script.marks(.chooseTrade), script.marks(.signCompany))
    }

    func testSigningIsAskedUntilFoundIsReady() {
        XCTAssertEqual(cue(.signCompany, [.foundSign: .seen(rect), .foundPay: .seen(rect.offsetBy(dx: 0, dy: 100))])?.stop, .foundPay)
        XCTAssertEqual(cue(.signCompany, [.foundSign: .seen(rect)])?.stop, .foundSign)
    }

    func testASavedStepSurvivesARestart() throws {
        var engine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 5, story: .fresh, tradeID: "cafe", tutorial: true)
        engine.tutorialAdvance(from: .setPrice)
        let step = try XCTUnwrap(engine.tutorialStep)
        let saved: Data = try JSONEncoder().encode(engine.state)
        XCTAssertEqual(Tutorial.step(try JSONDecoder().decode(GameState.self, from: saved)), step)
    }

    func testSkipEndsTheTutorialForGood() throws {
        var engine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 5, story: .fresh, tradeID: "cafe", tutorial: true)
        XCTAssertNotNil(engine.tutorialStep)
        engine.tutorialFinish()
        XCTAssertNil(engine.tutorialStep)
        let saved: Data = try JSONEncoder().encode(engine.state)
        XCTAssertNil(Tutorial.step(try JSONDecoder().decode(GameState.self, from: saved)))
    }

    func testEveryStepHasWordsAChildCanRead() {
        for step in TutorialStep.allCases { XCTAssertFalse(script.marks(step).isEmpty, "\(step)") }
        let extra: [String] = [script.routeWords.back, script.routeWords.home, script.routeWords.close, script.routeWords.stuck]
        let words: [String] = everyMark.map { (m: CoachMark) -> String in m.text } + TutorialStep.allCases.map { (s: TutorialStep) -> String in script.done(s) } + extra
        for text in words { XCTAssertLessThanOrEqual(text.split(separator: " ").count, 12, text) }
    }

    private func identifiers(_ stop: CoachStop) -> [String] {
        switch stop {
        case .founderFace: return ["\"avatar-continue\""]
        case .founderName: return ["\"founder-next-name\""]
        case .founderCountry: return ["\"founder-start\""]
        case .nextDay: return ["\"next-day\""]
        case .homeCompany: return ["\"home-company-\\("]
        case .startBusiness: return ["\"home-start-business\""]
        case .tradeList: return ["\"trade-\\("]
        case .tradeOpen: return ["\"first-trade-open\""]
        case .mapChoose: return ["\"city-choose\""]
        case .cityPicker: return ["\"city-picker\""]
        case .foundName: return ["\"new-company-start\""]
        case .registeredSetUp: return ["\"new-company-set-up\""]
        case .setUpPlace: return ["setup-\\("]
        case .setUpGear: return ["setup-\\("]
        case .setUpSell: return ["setup-\\("]
        case .setUpGoods: return ["setup-\\("]
        case .takeLoan: return ["\"setup-loan\""]
        case .openDoors: return ["\"setup-open\""]
        case .openingOrder: return ["\"setup-stock\""]
        case .foundSign: return ["\"signature-pad\""]
        case .foundPay: return ["\"new-company-pay\""]
        case .dealNext: return ["\"contract-continue\""]
        case .dealSign: return ["\"contract-sign\""]
        case .firstItemRow: return ["\"sales-item-\\("]
        case .itemPrice: return ["\"item-price-done\""]
        case .companyBar: return ["\"company-tab-\""]
        case .manageGrid: return ["\"manage-customers\""]
        case .managePrices: return ["\"company-tab-sales\""]
        case .manageCustomers: return ["\"manage-customers\""]
        case .manageStock: return ["\"manage-stock\""]
        case .manageSuppliers: return ["\"manage-suppliers\""]
        case .manageTeam: return ["\"company-tab-team\""]
        case .manageMarketing: return ["\"manage-marketing\""]
        case .marketingChoose: return ["\"marketing-offer-\\("]
        case .marketingAsk: return ["\"marketing-ask\""]
        case .marketingRunning: return ["\"marketing-extend\"", "\"marketing-new\""]
        case .teamHire: return ["\"team-hire-workers\""]
        case .hireRole: return ["\"hire-role-\\("]
        case .hireApplicant: return ["\"hire-talk-terms\""]
        case .hireActions: return ["\"hire-post-ad\""]
        case .hireWait: return ["\"empty-applicants\""]
        case .homeBank: return ["\"home-bank\""]
        case .homeGoals: return ["\"home-goals\""]
        case .bankTaxTab: return ["\"bank-tab-Tax\""]
        case .phoneApp: return ["\"phone-app-\\("]
        case .tabItem, .tabBar, .customTab: return ["\"tab-\\("]
        case .back: return ["\"back-button\""]
        case .sheetBack, .sheetClose: return ["\"popup-close\""]
        case .mapActions: return ["\"city-search-line\""]
        case .customersPage, .supplierList, .teamWall, .results, .hireTalk, .phoneHome, .bankAccount, .bankTax, .insuranceHome, .goalsPage,
             .groupCard, .appHeader: return []
        }
    }

    func testNoStepPointsAtAControlThatIsGone() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<2 { root.deleteLastPathComponent() }
        let folder: URL = root.appendingPathComponent("Ledger")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil))
        var declared: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" && !url.path.contains("/Core/Coach/") {
            let text = try String(contentsOf: url, encoding: .utf8)
            declared += text.split(separator: "\n").map(String.init).filter { (line: String) -> Bool in
                !line.contains("coachAnchor(") && !line.contains(": .manage")
            }
        }
        let source: String = declared.joined(separator: "\n")
        let stops: [CoachStop] = everyMark.flatMap { (m: CoachMark) -> [CoachStop] in [m.stop] + [m.fallback].compactMap { $0 } } + [.back, .sheetBack, .sheetClose]
        for stop in stops {
            for id in identifiers(stop) { XCTAssertTrue(source.contains(id), "\(stop) points at \(id), which no view declares") }
        }
    }

    func testEveryTargetIsAnchoredInTheApp() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<2 { root.deleteLastPathComponent() }
        let folder: URL = root.appendingPathComponent("Ledger")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil))
        var source: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" && !url.path.contains("/Core/Coach/") {
            let text = try String(contentsOf: url, encoding: .utf8)
            source += text.split(separator: "\n").map(String.init).filter { (line: String) -> Bool in
                line.contains("coachAnchor(") || line.contains("anchors: [String: CoachStop]") || line.contains("\"manage-")
            }
        }
        let anchored: String = source.joined(separator: "\n")
        for mark in everyMark {
            let name: String = String("\(mark.stop)".prefix { (c: Character) -> Bool in c != "(" })
            XCTAssertNotNil(anchored.range(of: "\\.\(name)\\b", options: .regularExpression), name)
        }
    }
}
