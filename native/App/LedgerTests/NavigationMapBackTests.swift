import XCTest
@testable import Ledger

@MainActor
final class NavigationMapBackTests: XCTestCase {

    private let place = NavRoute.cityPlace(countryCode: "UK", cityID: "london", placeID: "UK.london.1")

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    private func store(on path: [NavRoute]) -> GameStore {
        let store = GameStore()
        store.tab = .build
        for count in 0..<path.count { store.setPath(Array(path.prefix(count + 1)), for: .build) }
        return store
    }

    private func back(_ store: GameStore) {
        store.setPath(Array(store.path(for: .build).dropLast()), for: .build)
    }

    func testAListingOpenedFromTheMapIsOnePageAndBackReturnsToTheCaller() {
        let store = store(on: [place])
        store.openApp(.airStay, request: .airStayListing("city:UK.london.1"))
        XCTAssertEqual(store.path(for: .build), [place, .stayListing("city:UK.london.1")])
        back(store)
        XCTAssertEqual(store.path(for: .build), [place])
    }

    func testBackAfterBuildingDoesNotReturnToTheForms() {
        let done: [NavRoute] = GameStore.finished([.plot(1), .designBuilding(1), .whoBuilds(.plot(city: "london", district: "Outskirts", kind: .house))], with: .buildProject(9))
        XCTAssertEqual(done, [.plot(1), .buildProject(9)])
    }

    func testBackAfterBuyingLandDoesNotReturnToTheSale() {
        let store = store(on: [place, .findLand(nil), .landPlot("london", "Outskirts", .house), .contractDeal(.plot(city: "london", district: "Outskirts", kind: .house))])
        store.replaceFlow(with: .plot(4))
        XCTAssertEqual(store.path(for: .build), [place, .plot(4)])
        back(store)
        XCTAssertEqual(store.path(for: .build), [place])
    }

    func testAHomeOfferStaysBehindItsContractUntilItIsBought() {
        let store = store(on: [.house("")])
        XCTAssertTrue(store.openHomesPage(.offer("o1")))
        store.push(.contractDeal(.home(offer: "o1")))
        XCTAssertEqual(store.path(for: .build), [.house(""), .homeOffer("o1"), .contractDeal(.home(offer: "o1"))])
        back(store)
        XCTAssertEqual(store.path(for: .build), [.house(""), .homeOffer("o1")])
        XCTAssertEqual(GameStore.finished([.house(""), .homeOffer("o1"), .contractDeal(.home(offer: "o1"))], with: .house("h1")), [.house(""), .house("h1")])
    }

    func testAHomeDesignStaysBehindTheLandPage() {
        let store = store(on: [.house("")])
        XCTAssertTrue(store.openHomesPage(.designs))
        store.push(.findLand(.house))
        back(store)
        XCTAssertEqual(store.path(for: .build), [.house(""), .homeDesigns])
    }

    func testThePlanSaysBackWhenItsBuildingIsAlreadyBehindIt() throws {
        let store = store(on: [.building(3), .factory(7), .productionPlan("bread")])
        XCTAssertTrue(store.isBehind(.building(3)))
        XCTAssertFalse(store.isBehind(.building(4)))
        XCTAssertFalse(store.isBehind(.productionPlan("bread")))
        store.openFromPlan(.building(3))
        XCTAssertEqual(store.path(for: .build), [.building(3), .factory(7), .productionPlan("bread"), .building(3)])
        back(store)
        XCTAssertEqual(store.path(for: .build).last, .productionPlan("bread"))
    }

    func testAContestResultDoesNotPromiseAMap() throws {
        let page: String = try source("Features/Build/CityContestPages.swift")
        XCTAssertFalse(page.contains("Show the map"))
        XCTAssertTrue(page.contains("See the place"))
    }

    func testTheHomeCountryListDoesNotReplaceTheSection() throws {
        XCTAssertTrue(try source("Features/Marketplace/MarketplaceApp.swift").contains("chooseCountry: { open(.trade(.country)) }"))
        XCTAssertFalse(try source("Features/Homes/HouseScreen.swift").contains("if choosing {"))
    }

    func testTheMapPickerHasNoDoorsBehindItsCover() throws {
        let panel: String = try source("Features/Build/CityPlacePanel.swift")
        XCTAssertTrue(panel.contains("if choose == nil, let read = summary.read"))
        XCTAssertFalse(panel.contains(".cityResidents(placeID: place.id)) }\n            .buttonStyle(BuildButtonStyle(kind: .outline))\n            .accessibilityIdentifier(\"city-residents\")"))
        XCTAssertTrue(panel.contains("select: show"))
        let map: String = try source("Features/Build/CityMapView.swift")
        XCTAssertTrue(map.contains("onOpenCompany: choose == nil ?"))
        XCTAssertTrue(map.contains("canOpen: choose == nil"))
    }

    func testMapOverlaysCanBeClosedWhileEmptyOrLoading() throws {
        XCTAssertTrue(try source("Features/Roads/RoadMap.swift").contains("head(\"Traffic\""))
        XCTAssertTrue(try source("Features/Suppliers/DeliveryVanCard.swift").contains("This delivery is no longer on the road."))
    }

    func testBackLeavesOneLevelAndEachTabKeepsItsStack() {
        let store = store(on: [place, .rentPlaces, .stayListing("a")])
        back(store)
        XCTAssertEqual(store.path(for: .build), [place, .rentPlaces])
        store.tab = .company
        store.push(.companyAt(1, .staff))
        XCTAssertEqual(store.path(for: .build), [place, .rentPlaces])
        XCTAssertEqual(store.path(for: .company), [.companyAt(1, .staff)])
    }

    func testEveryPagePresentedByTheMapHasAWayOut() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        let names: [String] = (FileManager.default.enumerator(atPath: root.path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".swift") }
        var files: [String: String] = [:]
        for name in names { files[name] = try source(name) }
        var views: [String: String] = [:]
        for text in files.values {
            for found in matches("\\bstruct (\\w+)(?:<[^>{]*>)?\\s*:[^{]*\\bView\\b[^{]*\\{", in: text) {
                views[found.name] = braces(in: text, from: found.start)
            }
        }
        let controls: [String] = ["mbScreen(", "MBTaskPage", "MBAppBack(", "BuildHeader(", "BuildFloatingBack(", "airStayScreen(", "AirStayHeader(", "PaperSignPage(", "ContractDesk(", "LookPage(", ".mbBack(", "Button(\"Close\")"]
        func used(_ body: String) -> [String] {
            matches("\\b([A-Z]\\w+)\\s*[({]", in: body).map(\.name).filter { views[$0] != nil }
        }
        func leaves(_ body: String, _ seen: Set<String>) -> Bool {
            let body: String = body.replacingOccurrences(of: "HomeEntry.screen(", with: "HouseScreen(").replacingOccurrences(of: "page(key, kind)", with: "FundProjectScreen()")
            if controls.contains(where: { body.contains($0) }) { return true }
            guard seen.count < 3 else { return false }
            return used(body).contains { (name: String) -> Bool in !seen.contains(name) && leaves(views[name] ?? "", seen.union([name])) }
        }
        let areas: [String] = ["Features/Build/", "Features/Homes/", "Features/AirStay/", "Features/Roads/"]
        var checked = 0
        for (path, text) in files where areas.contains(where: { path.hasPrefix($0) }) {
            var helpers: [String: String] = [:]
            for found in matches("\\b(?:func|var) (\\w+)(?:\\(|: some View)", in: text) where found.name != "body" {
                helpers[found.name, default: ""] += braces(in: text, from: found.start)
            }
            for found in matches("(navigationDestination\\(|fullScreenCover\\(|NavigationLink\\s*(?=\\{))()", in: text) {
                var body: String = braces(in: text, from: found.start)
                for called in matches("\\b([a-z]\\w*)\\b", in: body) { body += helpers[called.name] ?? "" }
                checked += 1
                XCTAssertTrue(leaves(body, []), "no back or close control: \(path) \(body.prefix(120))")
            }
        }
        XCTAssertGreaterThan(checked, 20)
    }

    private func matches(_ pattern: String, in text: String) -> [(name: String, start: String.Index)] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { (match: NSTextCheckingResult) -> (name: String, start: String.Index)? in
            guard let whole = Range(match.range, in: text), let group = Range(match.range(at: 1), in: text) else { return nil }
            return (String(text[group]), whole.lowerBound)
        }
    }

    private func braces(in text: String, from start: String.Index) -> String {
        guard let open = text[start...].firstIndex(of: "{") else { return "" }
        var depth = 0
        var index = open
        while index < text.endIndex {
            if text[index] == "{" { depth += 1 }
            if text[index] == "}" {
                depth -= 1
                if depth == 0 { return String(text[open...index]) }
            }
            index = text.index(after: index)
        }
        return ""
    }
}
