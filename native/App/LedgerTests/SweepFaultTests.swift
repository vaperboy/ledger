import XCTest
import SwiftUI
import UIKit
import GameCore
import Finance
import Businesses
import Simulation
@testable import Ledger

@MainActor
final class SweepFaultTests: XCTestCase {
    private var app: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: app.appendingPathComponent(path), encoding: .utf8)
    }

    private func sources() throws -> [(name: String, text: String)] {
        let files: [URL] = (FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)?.allObjects as? [URL]) ?? []
        XCTAssertFalse(files.isEmpty)
        return try files.filter { $0.pathExtension == "swift" }.map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) }
    }

    private func richEngine() throws -> GameEngine {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        e.update { s, _, _ in Payments.playerReceives(&s, 2_000_000_000, label: "Test funds") }
        return e
    }

    func testARatingForAPlayerAgencyIsSentToTheServer() throws {
        XCTAssertTrue(try source("Features/Marketing/MarketingPage.swift").contains("rateAgency(orderID: order"))
    }

    func testALeasedMachineCanBeBoughtOutOrGivenBackFromAScreen() throws {
        let section: String = try source("Features/Marketplace/TradeMachinesSection.swift")
        XCTAssertTrue(section.contains("buyOutLeasedMachine"))
        XCTAssertTrue(section.contains("giveBackLeasedMachine"))
        XCTAssertTrue(try source("Features/Marketplace/MarketplacePlayers.swift").contains("TradeLeasedMachinesSection()"))
    }

    func testTheDayReportStillOffersTheDoubledGrant() throws {
        XCTAssertTrue(try source("Features/Reports/DayReportScreen.swift").contains("DoubleGrantLink()"))
    }

    func testMoneyForAJointBuildCanBeAskedFromFriendsOrEveryone() throws {
        let page: String = try source("Features/Build/VenturePages.swift")
        XCTAssertTrue(page.contains("ventureFund("))
        XCTAssertTrue(page.contains("venture-raise-friends"))
        XCTAssertTrue(page.contains("venture-raise-everyone"))
    }

    func testTheCityPlacePickerCanBeReachedFromOpeningAStore() throws {
        XCTAssertTrue(try source("Features/Company/OpenStoreFlow.swift").contains("CityPlacePicker(need:"))
        var e = try richEngine()
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { return XCTFail("no cafe") }
        let store = GameStore()
        store.engine = e
        XCTAssertNotNil(store.cityNeed(companyID: id))
    }

    func testTheHeadStartOverTheMapIsOneShortBanner() throws {
        UserDefaults.standard.removeObject(forKey: "headstart.closed")
        let store = GameStore()
        store.engine = try richEngine()
        XCTAssertTrue(try XCTUnwrap(store.engine).newPlayerProtection.active)
        let banner = NewPlayerHeadStart(key: store.cityKey(try XCTUnwrap(store.engine).state.player.cityID), show: { (_: String) in }).environment(store)
        let size: CGSize = UIHostingController(rootView: banner).sizeThatFits(in: CGSize(width: 320, height: 2000))
        XCTAssertGreaterThan(size.height, 0)
        XCTAssertLessThanOrEqual(size.height, 120)
    }

    func testNoBottomBarIsAddedOutsideTheScreenThatClearsTheTabBar() throws {
        var offenders: [String] = []
        for file in try sources() {
            let lines: [String] = file.text.components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where line.contains(".mbScreen(") {
                let indent: Int = line.prefix(while: { $0 == " " }).count
                for next in lines.dropFirst(i + 1) {
                    let depth: Int = next.prefix(while: { $0 == " " }).count
                    let code: String = String(next.dropFirst(depth))
                    if depth < indent { break }
                    if depth > indent { continue }
                    if code.hasPrefix(".safeAreaInset(edge: .bottom") { offenders.append("\(file.name):\(i + 1)") }
                    if !code.hasPrefix(".") && !code.hasPrefix("}") && !code.hasPrefix(")") { break }
                }
            }
        }
        XCTAssertEqual(offenders, [])
    }

    func testTheGuestBookChoicesWrapOnANarrowPhone() throws {
        let page: String = try source("Features/Luxury/MuseumPages.swift")
        let choices: Range<String.Index> = try XCTUnwrap(page.range(of: "ForEach(Self.lines"))
        let before: String = String(page[..<choices.lowerBound].suffix(120))
        XCTAssertTrue(before.contains("WrapRow") || before.contains("VStack"), before)
    }

    func testALuxuryHomeLetOnAirStayShowsThere() throws {
        var e = try richEngine()
        XCTAssertEqual(e.buyLuxury(itemID: "h3"), .ok)
        let home = try XCTUnwrap(e.homes().first { $0.isLuxury })
        XCTAssertFalse(home.isMain)
        XCTAssertTrue(AirStayLettingsSummary.make(e).homes.contains { $0.id == home.id })
        try e.letHome(home.id, monthlyRent: 1).get()
        XCTAssertTrue(AirStayLettingsSummary.make(e).homes.contains { $0.id == home.id && $0.isLet })
        XCTAssertTrue(try source("Features/AirStay/AirStayLettings.swift").contains("stay-home-let-"))
    }

    func testNoTextSendsThePlayerToABuildTab() throws {
        XCTAssertEqual(try sources().filter { $0.text.contains("Build tab") }.map(\.name), [])
    }

    func testTheMapShowsItsGroundColourUntilTheCityIsDrawn() throws {
        let page: String = try source("Features/Build/CityMapView.swift")
        XCTAssertTrue(page.components(separatedBy: "\n").contains { $0.contains(".background") && $0.contains("CityMapTones.ground") && $0.contains("ignoresSafeArea") },
                      "the map page has no ground colour behind it and reads black while the city is built")
    }

    func testTheSponsorshipsGivenAndReceivedHaveAScreen() throws {
        XCTAssertTrue(try source("Features/Company/GivingView.swift").contains("service.sponsorships()"))
    }

    func testATallLandmarkCardScrolls() throws {
        let page: String = try source("Features/Build/LandmarkPages.swift")
        let card: Range<String.Index> = try XCTUnwrap(page.range(of: "struct LandmarkSiteCard"))
        XCTAssertTrue(page[card.lowerBound...].prefix(600).contains("ViewThatFits(in: .vertical)"))
    }
}
