import XCTest
import SwiftUI
import UIKit
import GameCore
import Businesses
import SaveSystem
import OnlineLogic
import Simulation
@testable import Ledger

@MainActor
final class UnfinishedFoundingLaunchTests: XCTestCase {
    private func settle(_ seconds: Double = 20, until ready: () -> Bool) async throws {
        for _ in 0..<Int(seconds / 0.05) where !ready() {
            try await Task.sleep(for: .seconds(0.05))
        }
    }

    private func savedGame() throws -> URL {
        let folder: URL = FileManager.default.temporaryDirectory.appendingPathComponent("unfinished-" + UUID().uuidString, isDirectory: true)
        let engine: GameEngine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11, story: .fresh, tutorial: true)
        let saves: SaveStore = try SaveStore(directory: folder)
        try saves.save(engine.state, summary: saves.summary(of: engine.state, trades: engine.data.catalog))
        return folder
    }

    private func rootWindow(_ store: GameStore) throws -> UIWindow {
        let scene: UIWindowScene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let entitlements = Entitlements()
        let root = RootView()
            .modifier(ReduceMotionSource())
            .modifier(PhoneStatusBar())
            .modifier(CountryNumbers())
            .environment(store)
            .environment(entitlements)
            .environment(PurchaseManager(entitlements: entitlements))
            .environment(AdCoordinator(entitlements: entitlements))
            .environment(OnlineSession())
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = UIHostingController(rootView: root)
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        return window
    }

    func testContinueWithACharacterButNoCompanyLaysOutTheGame() async throws {
        let folder: URL = try savedGame()
        defer { try? FileManager.default.removeItem(at: folder) }
        let launch: LaunchState = LaunchState.shared
        launch.note(.asked)
        defer { launch.note(.continued) }

        let store = GameStore(saveFolder: folder)
        XCTAssertTrue(store.isLoadingSave)
        MBOrigin.nextDay = .zero
        let window: UIWindow = try rootWindow(store)
        defer {
            window.rootViewController = nil
            window.isHidden = true
        }

        await store.loadInitialSave()
        XCTAssertNil(store.loadProblem)
        let engine: GameEngine = try XCTUnwrap(store.engine)
        XCTAssertTrue(engine.state.companies.isEmpty)
        XCTAssertTrue(engine.tutorialFounding)

        try await settle { launch.phase == .done && launch.surface(store) == .menu }
        XCTAssertEqual(launch.surface(store), .menu)

        withAnimation(MBMotion.fade) { launch.note(.continued) }
        try await settle { launch.surface(store) == .game && MBOrigin.nextDay != .zero }
        try await Task.sleep(for: .seconds(1.5))
        window.layoutIfNeeded()

        XCTAssertEqual(launch.surface(store), .game)
        XCTAssertEqual(store.tab, .company)
        XCTAssertEqual(MBOrigin.nextDay.width, 60)
        XCTAssertGreaterThan(MBOrigin.nextDay.minY, 600)

        store.push(.newCompany)
        try await settle { store.path(for: .company).last == .newCompany }
        try await Task.sleep(for: .seconds(1.5))
        window.layoutIfNeeded()
        XCTAssertEqual(store.path(for: .company).last, .newCompany)
    }
}
