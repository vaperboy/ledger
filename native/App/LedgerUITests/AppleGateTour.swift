import XCTest

final class AppleGateTour: XCTestCase {
    private var app: XCUIApplication!

    private func launch(signedIn: Bool) {
        app = XCUIApplication()
        app.launchArguments = ["-showcase", "-ui-first-launch", "-ui-require-apple", "-ui-calm", "-ui-no-tracking", "-ui-coach-off"] + (signedIn ? ["-ui-signed-in"] : [])
        app.launch()
    }

    private func through(to id: String) -> Bool {
        let start = app.buttons["start-new"]
        if start.waitForExistence(timeout: 20), start.isHittable { start.tap() }
        let accept = app.buttons["terms-accept"]
        if accept.waitForExistence(timeout: 4) { accept.tap() }
        return app.descendants(matching: .any)[id].waitForExistence(timeout: 12)
    }

    func testFirstLaunchStartsAsAGuest() {
        launch(signedIn: false)
        XCTAssertTrue(through(to: "avatar-continue"), "a new player was stopped before the game setup")
        XCTAssertFalse(app.descendants(matching: .any)["apple-start-gate"].exists, "a new player was asked to sign in first")
        add(XCTAttachment(screenshot: app.screenshot()))
    }

    func testAReturningPlayerSignsInFromTheStart() {
        launch(signedIn: false)
        let have = app.buttons["start-have-account"]
        XCTAssertTrue(app.buttons["start-new"].waitForExistence(timeout: 20), "no Play button")
        XCTAssertTrue(have.isHittable, "no way in for a player who has an account")
        add(XCTAttachment(screenshot: app.screenshot()))
        have.tap()
        let accept = app.buttons["terms-accept"]
        if accept.waitForExistence(timeout: 4) { accept.tap() }
        XCTAssertTrue(app.descendants(matching: .any)["apple-start-gate"].waitForExistence(timeout: 12), "the sign-in page did not open")
        add(XCTAttachment(screenshot: app.screenshot()))
        app.buttons["apple-start-close"].tap()
        XCTAssertTrue(app.buttons["start-new"].waitForExistence(timeout: 8), "Back did not return to the start")
    }

    func testTwoGamesAskWhichToKeep() {
        app = XCUIApplication()
        app.launchArguments = ["-showcase", "-ui-signed-in", "-ui-calm", "-ui-no-tracking", "-ui-coach-off"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["next-day"].waitForExistence(timeout: 40), "the game did not open")
        app.open(URL(string: "ledger://test/open?route=accountChoice")!)
        XCTAssertTrue(app.descendants(matching: .any)["choose-game"].waitForExistence(timeout: 12), "no page to choose a game")
        let account = app.buttons["choose-game-account"]
        let phone = app.buttons["choose-game-phone"]
        XCTAssertTrue(account.isSelected, "the account game is not chosen first")
        XCTAssertFalse(phone.isSelected)
        XCTAssertEqual(app.buttons["choose-game-keep"].label, "Keep the account game")
        add(XCTAttachment(screenshot: app.screenshot()))
        phone.tap()
        XCTAssertTrue(phone.isSelected, "this phone's game cannot be chosen")
        XCTAssertEqual(app.buttons["choose-game-keep"].label, "Keep this phone's game")
        app.buttons["choose-game-back"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["choose-game"].waitForNonExistence(timeout: 8), "Back did not close the page")
    }

    func testSignedInPlayerPassesTheGate() {
        launch(signedIn: true)
        XCTAssertTrue(through(to: "avatar-continue"), "a signed-in player did not reach the game setup")
        XCTAssertFalse(app.descendants(matching: .any)["apple-start-gate"].exists, "the sign-in screen showed to a signed-in player")
        add(XCTAttachment(screenshot: app.screenshot()))
    }
}

final class NoConnectionTour: XCTestCase {
    func testOfflineShowsOneCalmScreenWithRetry() {
        let app = XCUIApplication()
        app.launchArguments = ["-showcase", "-ui-first-launch", "-ui-require-apple", "-ui-signed-in", "-ui-link-offline", "-ui-calm", "-ui-no-tracking", "-ui-coach-off"]
        app.launch()
        let start = app.buttons["start-new"]
        if start.waitForExistence(timeout: 20), start.isHittable { start.tap() }
        let accept = app.buttons["terms-accept"]
        if accept.waitForExistence(timeout: 4) { accept.tap() }
        let screen = app.descendants(matching: .any)["no-connection"]
        XCTAssertTrue(screen.waitForExistence(timeout: 12), "no connection screen")
        XCTAssertTrue(app.buttons["no-connection-action"].exists, "no Retry button")
        XCTAssertFalse(app.buttons["avatar-continue"].exists, "the game played on without a connection")
        XCTAssertFalse(app.descendants(matching: .any)["apple-start-gate"].exists, "two screens at once")
        XCTAssertTrue(app.buttons["no-connection-action"].isHittable, "Retry cannot be tapped")
        add(XCTAttachment(screenshot: app.screenshot()))
    }
}

final class LaunchStatesTour: XCTestCase {
    private func launch(force: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-showcase", "-ui-first-launch", "-ui-signed-in", "-ui-launch-force", force, "-ui-calm", "-ui-no-tracking", "-ui-coach-off"]
        app.launch()
        let start = app.buttons["start-new"]
        if start.waitForExistence(timeout: 20), start.isHittable { start.tap() }
        let accept = app.buttons["terms-accept"]
        if accept.waitForExistence(timeout: 4) { accept.tap() }
        return app
    }

    func testOldBuildSeesUpdateRequired() {
        let app = launch(force: "update")
        XCTAssertTrue(app.descendants(matching: .any)["update-required"].waitForExistence(timeout: 20), "no update screen")
        XCTAssertTrue(app.buttons["update-required-action"].isHittable, "no App Store button")
        XCTAssertFalse(app.buttons["avatar-continue"].exists, "the game opened behind the update screen")
        add(XCTAttachment(screenshot: app.screenshot()))
    }

    func testMaintenanceShowsBackSoonWithRetry() {
        let app = launch(force: "maintenance")
        XCTAssertTrue(app.descendants(matching: .any)["maintenance"].waitForExistence(timeout: 20), "no maintenance screen")
        XCTAssertTrue(app.buttons["maintenance-action"].isHittable, "no Try again button")
        XCTAssertFalse(app.buttons["avatar-continue"].exists, "the game opened behind the maintenance screen")
        add(XCTAttachment(screenshot: app.screenshot()))
    }
}
