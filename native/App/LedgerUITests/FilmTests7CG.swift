import XCTest

extension FilmTests {
    func testF7CG01_NetworkDrop() {
        launch(["-showcase", "-ui-calm", "-ui-slow", "4", "-ui-open", "galleryEmpire:network-drop"])
        hold(1)
        app.buttons["Play"].tap()
        hold(5)
    }

    func testF7CG02_Ripple() {
        launch(["-showcase", "-ui-calm", "-ui-slow", "4", "-ui-open", "galleryEmpire:network-ripple"])
        hold(1)
        app.buttons["Play"].tap()
        hold(4)
    }

    func testF7CG03_Shipments() {
        launch(["-showcase", "-ui-calm", "-ui-slow", "1", "-ui-open", "galleryEmpire:network-shipments"])
        hold(4)
    }

    func testF7CG04_ChainHome() {
        launch(["-showcase", "-showcase-empire", "-ui-calm", "-ui-slow", "1", "-ui-open", "chain:first"])
        hold(3)
    }

    func testF7CG05_NetworkReduced() {
        launch(["-showcase", "-ui-calm", "-ui-reduce-motion", "YES", "-ui-open", "galleryEmpire:network-ripple"])
        hold(1)
        app.buttons["Play"].tap()
        hold(3)
    }
}
