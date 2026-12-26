import XCTest
@testable import Ledger

@MainActor
final class RouteHitTests: XCTestCase {
    func testAnOpenedLoanTalkIsOnTopSoItTakesTaps() {
        let store = GameStore()
        store.push(.loanTalk(nil), here: true)
        XCTAssertTrue(store.isOnTop(.loanTalk(nil)))
    }

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testAFilledBackdropPictureCannotTakeTapsOutsideItsBanner() throws {
        let text = try source("Design/Cosmetics/BackdropArt.swift")
        let filled = try XCTUnwrap(text.range(of: "scaledToFill()"))
        let end = try XCTUnwrap(text.range(of: ".transition(.opacity)", range: filled.upperBound..<text.endIndex))
        XCTAssertTrue(text[filled.upperBound..<end.lowerBound].contains(".allowsHitTesting(false)"))
    }

    func testCompanyTopBarButtonsAllHaveDifferentIcons() throws {
        let tools = try [source("Features/Company/CompanyDetailView.swift"),
                         source("Features/Settings/FeedbackEntry.swift")].joined()
        let icons = tools.components(separatedBy: "Button(icon: .").dropFirst().map { String($0.prefix { $0.isLetter }) }
        XCTAssertEqual(icons.count, 2)
        XCTAssertTrue(tools.contains("MBHeaderMenuButton(help: MBHeaderHelp.feedback"))
        XCTAssertFalse(icons.contains("more"))
        XCTAssertEqual(Set(icons).count, icons.count, "\(icons)")
    }

    func testTheBoxScreenDrawsItsOwnSheets() throws {
        let text = try source("Features/Store/BoxStage.swift")
        XCTAssertTrue(text.contains(".mbPopupHost()"))
    }

    func testEveryPhoneAppHasItsOwnFlatGround() throws {
        let art = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger/Resources/Content/art")
        for name in MBAppLook.all.compactMap(\.picture) {
            XCTAssertTrue(FileManager.default.fileExists(atPath: art.appendingPathComponent(name + ".webp").path), name)
        }
        XCTAssertEqual(Set(PhoneApp.launcher.map(\.look.id)).count, PhoneApp.launcher.count)
        for app in PhoneApp.launcher { XCTAssertEqual(NavRoute.app(app).placeGround, .phone) }
        XCTAssertNil(NavRoute.company(1).placeGround)
    }

    func testAPageOpenedInsideAnAppKeepsThatAppsGround() throws {
        XCTAssertEqual([NavRoute.app(.inbox)].placeGround, .phone)
        XCTAssertEqual([NavRoute.app(.profile), .company(1)].placeGround, .phone)
        XCTAssertEqual([NavRoute]().placeGround, .phone)
        XCTAssertTrue(try source("Features/Phone/PhoneHome.swift").contains("store.phonePath.placeGround"))
    }

    func testNoScreenPresentsARouteOutsideTheStack() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        var offenders: [String] = []
        for f in files {
            let text = try String(contentsOf: f, encoding: .utf8)
            for line in text.split(separator: "\n") where line.contains("navigationDestination(") && line.contains("CompanyRouteDestination(") && !line.contains("for: NavRoute.self") {
                offenders.append(f.lastPathComponent)
            }
        }
        XCTAssertEqual(offenders, [])
    }
}
