import XCTest
@testable import Ledger

@MainActor
final class NavCompanyBackTests: XCTestCase {

    private func stop(_ tab: CompanyTab, _ part: SalesPart = .sales, offset: CGFloat = 0) -> CompanyStop {
        CompanyStop(tab: tab, part: part, offset: offset)
    }

    func testBackFromTeamAndSalesReturnsToThePageThatOpenedThem() {
        for origin in [CompanyTab.manage, .dashboard] {
            for target in [CompanyTab.team, .sales] {
                var steps = CompanyBackSteps()
                steps.move(from: stop(origin, offset: 240), to: target)
                XCTAssertTrue(steps.canStepBack)
                XCTAssertEqual(steps.back(), stop(origin, offset: 240))
                XCTAssertFalse(steps.canStepBack, "the next Back leaves the company")
            }
        }
    }

    func testSwitchingBetweenTeamAndSalesKeepsTheSameWayBack() {
        var steps = CompanyBackSteps()
        steps.move(from: stop(.manage), to: .team)
        steps.move(from: stop(.team), to: .sales)
        steps.move(from: stop(.sales), to: .team)
        XCTAssertEqual(steps.stops, [stop(.manage)])
    }

    func testThePartsBarClearsTheWayBack() {
        for target in [CompanyTab.dashboard, .manage, .results] {
            var steps = CompanyBackSteps()
            steps.move(from: stop(.manage), to: .team)
            steps.move(from: stop(.team), to: target)
            XCTAssertFalse(steps.canStepBack)
        }
    }

    func testAFixButtonIsOneStepDeeperAndBackLeavesOneLevelAtATime() {
        var steps = CompanyBackSteps()
        steps.move(from: stop(.manage), to: .sales)
        steps.jump(from: stop(.sales, .customers, offset: 610))
        XCTAssertEqual(steps.back(), stop(.sales, .customers, offset: 610))
        XCTAssertEqual(steps.back(), stop(.manage))
        XCTAssertNil(steps.back())
    }

    func testTheCompanyPageKeepsItsTabWhileThatTabExists() {
        let tabs: [CompanyTab] = [.dashboard, .team, .manage, .sales, .results]
        for tab in tabs { XCTAssertEqual(CompanyDetailView.shown(tab, in: tabs), tab) }
        XCTAssertEqual(CompanyDetailView.shown(.sales, in: [.dashboard, .results]), .dashboard)
    }

    func testSoftwareIsAPageOnTopOfTheCompany() {
        XCTAssertEqual(GameStore.collapse([.company(1)], pushing: .companyAt(1, .software)), [.company(1), .companyAt(1, .software)])
    }

    func testEachTabKeepsItsStackWhenAnotherIsVisited() {
        let store = GameStore()
        store.tab = .company
        store.setPath([.company(1)], for: .company)
        store.selectTab(.group)
        store.selectTab(.company)
        XCTAssertEqual(store.path(for: .company), [.company(1)])
        store.selectTab(.company)
        XCTAssertTrue(store.path(for: .company).isEmpty)
    }

    func testHireTalkGoesBackToThePageItWasOpenedFrom() throws {
        let source: String = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger/Features/Staff/ManagerPage.swift"), encoding: .utf8)
        XCTAssertTrue(source.contains(".navigationDestination(item: $talkRequest)"), "the hire talk is not pushed on top of the page it was opened from")
        XCTAssertTrue(source.contains(".navigationDestination(isPresented: $payOpen)"), "the pay talk is not pushed on top of the manager page")
        XCTAssertFalse(source.contains("func subpage"))
        XCTAssertFalse(source.contains("showsBack: false"))
    }

    func testClosingACompanyForGoodLeavesAllOfItsPages() {
        let store = GameStore()
        store.tab = .company
        store.setPath([.company(1)], for: .company)
        store.setPath([.company(1), .companySettings(1)], for: .company)
        CompanyCloseForGoodPage.leaveClosedCompany(store, keepMachines: false)
        XCTAssertTrue(store.path(for: .company).isEmpty)
    }

    func testClosingACompanyAndKeepingTheMachinesOpensTheClosingSaleOnItsOwn() {
        let store = GameStore()
        store.tab = .company
        store.setPath([.company(1)], for: .company)
        CompanyCloseForGoodPage.leaveClosedCompany(store, keepMachines: true)
        XCTAssertEqual(store.path(for: .company), [.cityLife(.closingSale)])
    }
}

final class NavCompanyExitSourceTests: XCTestCase {
    private static let exits: [String] = [".mbScreen(", "MBTaskPage(", "LookPage(", "TalkScreen(", "MBAppBack(", "Button(\"Close\")"]
    private static let areas: [String] = ["Features/Company", "Features/Staff", "Features/Marketing"]

    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
    }

    private func text(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    private func swiftFiles(under folder: String) -> [String] {
        let all: [String] = FileManager.default.enumerator(atPath: root.appendingPathComponent(folder).path)?.allObjects as? [String] ?? []
        return all.filter { $0.hasSuffix(".swift") }.map { folder + "/" + $0 }
    }

    private func matches(_ pattern: String, in s: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)) }
    }

    private func structs() throws -> [String: String] {
        var out: [String: String] = [:]
        for file in swiftFiles(under: "Features") + swiftFiles(under: "Design") {
            let lines: [String] = try text(file).components(separatedBy: "\n")
            for (i, line) in lines.enumerated() {
                guard let name = matches("^(?:private |fileprivate )?struct (\\w+)", in: line).first else { continue }
                let end: Int = lines[(i + 1)...].firstIndex(of: "}") ?? lines.count - 1
                out[name] = lines[i...end].joined(separator: "\n")
            }
        }
        return out
    }

    private func hasExit(_ body: String, _ known: [String: String], _ depth: Int) -> Bool {
        if Self.exits.contains(where: { body.contains($0) }) { return true }
        if depth == 0 { return false }
        return matches("\\b([A-Z]\\w+)\\(", in: body).contains { name in
            known[name].map { hasExit($0, known, depth - 1) } ?? false
        }
    }

    private func block(_ chars: [Character], from: Int, _ open: Character, _ close: Character) -> Int {
        var level = 0
        var i = from
        while i < chars.count {
            if chars[i] == open { level += 1 }
            if chars[i] == close {
                level -= 1
                if level == 0 { return i }
            }
            i += 1
        }
        return chars.count - 1
    }

    private func presentations(in source: String) -> [String] {
        var out: [String] = []
        for marker in [".navigationDestination(", ".fullScreenCover("] {
            var search = source.startIndex..<source.endIndex
            while let found = source.range(of: marker, range: search) {
                let chars: [Character] = Array(source[source.index(before: found.upperBound)...])
                let arguments: Int = block(chars, from: 0, "(", ")")
                var brace: Int = arguments + 1
                while brace < chars.count && chars[brace] != "{" { brace += 1 }
                let end: Int = block(chars, from: brace, "{", "}")
                out.append(String(chars[brace...end]))
                search = found.upperBound..<source.endIndex
            }
        }
        return out
    }

    func testEveryPagePresentedInCompanyStaffAndMarketingHasASharedWayOut() throws {
        let known: [String: String] = try structs()
        var seen = 0
        for file in Self.areas.flatMap({ swiftFiles(under: $0) }) {
            let source: String = try text(file)
            for var body in presentations(in: source) {
                seen += 1
                if body.contains("destination(p)"), let from = source.range(of: "func destination(") { body = String(source[from.lowerBound...]) }
                XCTAssertTrue(hasExit(body, known, 3), "\(file) presents a page with no shared back or close: \(body)")
            }
        }
        XCTAssertGreaterThan(seen, 25)
    }

    func testACoverThatAsksToConfirmHostsItsOwnPopups() throws {
        for file in Self.areas.flatMap({ swiftFiles(under: $0) }) {
            for body in presentations(in: try text(file)) where body.contains(".mbConfirm(") {
                XCTAssertTrue(body.contains(".mbPopupHost()"), "\(file): the confirm card opens behind the cover")
                XCTAssertTrue(body.contains("MBToastHost()"), "\(file): the toast opens behind the cover")
            }
        }
    }

    func testPagesWithStepsGiveTheHeaderAndTheSwipeTheSameStepBack() throws {
        let stepped: [String] = ["Features/Staff/CompanyTeam.swift", "Features/Staff/ManagerPage.swift",
                                 "Features/Company/CompanySales.swift", "Features/Marketing/MarketingPage.swift",
                                 "Features/Company/CompanyDetailView.swift"]
        for file in stepped {
            let source: String = try text(file)
            XCTAssertTrue(source.contains(".swipeBackEnabled(canStep:"), "\(file): swipe back skips the steps")
            XCTAssertTrue(source.contains(".mbBack(") || source.contains("backSteps.canStepBack"), "\(file): Back skips the steps")
        }
    }

    func testFixButtonsDoNotReplaceTheCompanyPage() throws {
        XCTAssertFalse(try text("Features/Company/CustomersRegulars.swift").contains("openCompany("))
        XCTAssertTrue(try text("Features/Company/CompanyDetailView.swift").contains("CompanyCustomers(engine: e, company: co, jump: { (s: CompanySection) in jump(to: s, co, e) }"))
    }
}
