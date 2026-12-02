import XCTest

extension FilmTests {
    func settleAfterDay() {
        for _ in 0..<8 {
            if app.buttons["next-day"].isHittable { return }
            for id in ["daily-continue", "report-continue", "moment-continue", "alarm-choice-0"] {
                let button = app.buttons[id]
                if button.exists {
                    button.tap()
                    break
                }
            }
            hold(1)
        }
    }

    func testF100_ThirtyDays() {
        launch(["-ui-slow", "1"])
        for i in 1...30 {
            app.buttons["next-day"].tap()
            let deadline = Date().addingTimeInterval(6)
            while Date() < deadline {
                if app.otherElements["daily-report"].exists || app.buttons["report-continue"].exists || app.buttons["moment-continue"].exists || app.buttons["alarm-choice-0"].exists { break }
                hold(0.2)
            }
            settleAfterDay()
            XCTAssertTrue(app.otherElements["home-networth"].exists)
            print("day \(i) ok")
        }
    }

    func playAllMoments() {
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'ev.'"))
        let ids = rows.allElementsBoundByIndex.map(\.identifier)
        for id in ids {
            app.buttons[id].tap()
            hold(2.5)
            settleAfterDay()
        }
    }

    func testF101_AllMoments() {
        launch(["-ui-slow", "1", "-ui-open", "gallery:events"])
        playAllMoments()
    }

    func testF102_ReducedMoments() {
        launch(["-ui-slow", "1", "-ui-open", "gallery:events", "-ui-reduce-motion", "YES"])
        playAllMoments()
    }

    func testF103_ReducedDayTurn() {
        launch(["-ui-reduce-motion", "YES", "-ui-slow", "4"])
        url("event?name=day")
        hold(12)
    }

    func testF104_StatesFirstTime() {
        launch(["-ui-slow", "4", "-ui-open", "galleryStates"])
        app.segmentedControls.buttons["First time"].tap()
        hold(8)
    }
}
