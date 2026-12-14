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

    func testFirstLaunchStopsAtSignIn() {
        launch(signedIn: false)
        XCTAssertTrue(through(to: "apple-start-gate"), "no sign-in screen at first launch")
        XCTAssertTrue(app.buttons["sign-in-apple"].waitForExistence(timeout: 8) || app.descendants(matching: .any)["apple-start-connecting"].exists, "the gate shows no way to sign in")
        XCTAssertFalse(app.buttons["avatar-continue"].exists, "the game setup opened without signing in")
        XCTAssertFalse(app.buttons["start-continue"].exists, "a saved game opened without signing in")
        XCTAssertFalse(app.buttons["sign-in-google"].exists)
        add(XCTAttachment(screenshot: app.screenshot()))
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
