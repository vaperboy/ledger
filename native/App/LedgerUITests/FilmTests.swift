import XCTest

final class FilmTests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    func launch(_ extra: [String]) {
        app = XCUIApplication()
        app.launchArguments = ScreenShotsTests.showcaseArguments + ["-ui-calm"] + extra
        app.launch()
        let deadline = Date().addingTimeInterval(420)
        while Date() < deadline {
            if app.buttons["next-day"].exists || app.staticTexts["Net worth"].exists || app.staticTexts["Bank balance"].exists || app.otherElements["popup-card"].exists { return }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("Home not shown")
    }

    func url(_ s: String) {
        app.open(URL(string: "ledger://test/" + s)!)
        let open = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
        if open.waitForExistence(timeout: 2) { open.tap() }
    }

    func expect(_ element: XCUIElement, _ timeout: Double = 8) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "not on screen: \(element)")
    }

    func hold(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
        XCTAssertEqual(app.state, .runningForeground, "the app left the foreground or crashed")
    }

    func testF00_Warm() {
        launch([])
    }

    func testF90_PlaceStates() {
        for state in ["rented", "well", "full", "late", "owned"] {
            app = XCUIApplication()
            app.launchArguments = ScreenShotsTests.showcaseArguments + ["-ui-calm", "-ui-tour-world", "-ui-no-prompts", "-ui-open", "place:" + state]
            app.launch()
            expect(app.descendants(matching: .any)["business-place-page"].firstMatch, 120)
            hold(4)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "place-" + state
            shot.lifetime = .keepAlways
            add(shot)
            app.terminate()
        }
    }

    private func tapped(_ id: String, _ drags: Int = 8) {
        let button = app.buttons[id].firstMatch
        expect(button, 12)
        var left = drags
        while !button.isHittable && left > 0 {
            app.swipeUp()
            left -= 1
        }
        button.tap()
    }

    func testF80_ReviewsPages() {
        launch([])
        tapped("tab-Phone")
        tapped("phone-app-Reviews")
        expect(app.buttons["reviews-regulars"].firstMatch, 20)
        hold(1.5)
        still("reviews-top")
        app.swipeUp()
        hold(1.5)
        still("reviews-lower")
        tapped("reviews-regulars")
        hold(1.5)
        still("reviews-regulars")
        tapped("back-button")
        tapped("customers-business")
        hold(1.5)
        still("reviews-business-customers")
    }

    func testF81_PayRequest() {
        launch([])
        url("open?route=payAsk")
        url("open?route=app:inbox")
        tapped("inbox-question-answer")
        expect(app.buttons["home-decision-option-0"].firstMatch, 20)
        hold(1.5)
        still("pay-request")
        app.swipeUp()
        hold(1.5)
        still("pay-request-footer")
        tapped("home-decision-option-0")
        hold(1.5)
        still("pay-answered")
        url("open?route=app:bank")
        url("open?route=app:inbox")
        tapped("inbox-row")
        hold(1.5)
        still("other-question")
        app.swipeUp()
        hold(1.5)
        still("other-question-footer")
    }

    func testF01_DayTurn() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=day")
        hold(8)
    }

    func testF02_WeekClose() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=week")
        hold(10)
    }

    func testF03_Trophy() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=celebration.trophy")
        hold(10)
    }

    func momentShot(_ event: String, _ name: String) {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=" + event)
        expect(app.buttons["moment-continue"], 12)
        hold(3)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
        app.buttons["moment-continue"].tap()
    }

    func testM01_RankMoment() { momentShot("celebration.rank", "moment-rank") }

    func testM02_MilestoneMoment() { momentShot("celebration.trophy", "moment-milestone") }

    func testF04_TabSwitch() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        app.buttons["tab-Group"].tap()
        hold(2.5)
        app.buttons["tab-Home"].tap()
        hold(6)
    }

    func testF05_TrophyReduced() {
        launch(["-ui-slow", "4", "-ui-reduce-motion", "YES"])
        hold(1.5)
        url("event?name=celebration.trophy")
        hold(6)
    }

    func testF06_GallerySlowSealLand() {
        launch(["-ui-slow", "1", "-ui-open", "gallery:motion"])
        hold(1.5)
        app.buttons["gallery-motion-sealLand"].tap()
        hold(2.5)
        app.buttons["gallery-slow-4"].tap()
        app.buttons["gallery-motion-sealLand"].tap()
        hold(12)
    }

    func testF07_OpenWorldElection() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("open?route=world:election")
        hold(4)
    }

    func testF10_Segmented() {
        launch(["-ui-open", "gallery:components", "-ui-slow", "4"])
        hold(2.5)
        app.buttons["gallery-seg-1"].tap()
        hold(4)
    }

    func testF11_PrimaryPress() {
        launch(["-ui-open", "gallery:components", "-ui-slow", "4"])
        hold(2.5)
        app.buttons["gallery-primary-large"].tap()
        hold(4)
    }

    func testF12_ChartDraw() {
        launch(["-ui-open", "gallery:components", "-ui-slow", "4"])
        hold(2.5)
        app.buttons["gallery-replay-chart"].tap()
        hold(4)
    }

    func testF13_Hold() {
        launch(["-ui-open", "gallery:components", "-ui-slow", "1"])
        hold(2.5)
        app.buttons["gallery-hold-gold"].tapConfirming(app)
        hold(6)
    }

    func testF20_ReduceMotionFade() {
        launch(["-ui-open", "gallery:popups", "-ui-slow", "4", "-ui-reduce-motion", "YES"])
        hold(2.5)
        app.buttons["gallery-sheet-fit"].tap()
        hold(6)
    }

    func testF21_PressTiers() {
        launch(["-ui-open", "gallery:controls", "-ui-slow", "4"])
        hold(2.5)
        app.buttons["gallery-control-primary"].press(forDuration: 0.8)
        hold(5)
    }

    func testF22_HoldToConfirm() {
        launch(["-ui-open", "gallery:controls", "-ui-slow", "4"])
        hold(2.5)
        app.buttons["gallery-control-holdGold"].tapConfirming(app)
        hold(6)
    }

    func testF23_RollingFigure() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=day")
        hold(10)
    }

    func testF24_GameOverCount() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("open?route=gameOver")
        hold(10)
    }

    func testF25_QueueHidden() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=week")
        hold(1)
        url("event?name=celebration.trophy")
        hold(5)
        let next = app.buttons["Continue"].firstMatch
        if next.waitForExistence(timeout: 5) { next.tap() }
        hold(8)
    }

    func testF122_WhatsNew() {
        launch([])
        hold(1.5)
        url("open?route=whatsNew")
        let next = app.buttons["whats-new-next"]
        expect(next, 20)
        hold(2)
        var pages = 1
        still("whats-new-1")
        while next.label != "Start playing" && pages < 5 {
            next.tap()
            pages += 1
            hold(1.5)
            still("whats-new-\(pages)")
        }
        XCTAssertEqual(pages, 5)
        XCTAssertEqual(next.label, "Start playing")
        next.tap()
        XCTAssertTrue(next.waitForNonExistence(timeout: 8), "What's new did not close")
        hold(2)
    }

    func testF26_SheetInOut() {
        launch(["-ui-open", "gallery:popups", "-ui-slow", "4"])
        hold(2.5)
        app.buttons["gallery-sheet-fit"].tap()
        hold(4)
        app.buttons["gallery-option-0"].tap()
        hold(4)
    }

    func testF27_ConfirmSpend() {
        launch(["-ui-open", "gallery:popups", "-ui-slow", "4"])
        hold(2.5)
        app.buttons["gallery-confirm-spend"].tap()
        hold(3)
        app.buttons["confirm-go"].tap()
        hold(5)
    }

    func testF33_DecisionPopupClose() {
        launch(["-ui-tour-world", "-ui-tour-decisions", "-ui-tour-decision-popup", "-ui-slow", "4"])
        let later = app.buttons["popup-close"].firstMatch
        expect(later, 60)
        hold(2)
        later.tap()
        hold(4)
    }

    func testF28_TabKeepsPlace() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch.tap()
        hold(2.5)
        app.buttons["back-button"].firstMatch.tap()
        hold(2.5)
        app.buttons["tab-Phone"].tap()
        hold(2.5)
        app.buttons["tab-Home"].tap()
        hold(4)
    }

    func testF29_GrowCompany() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch.tap()
        hold(8)
    }

    func testF30_GrowApp() {
        launch(["-ui-slow", "4", "-ui-open", "phone"])
        hold(1.5)
        app.buttons["phone-app-Bank"].tap()
        hold(8)
    }

    func testF31_GrowReduced() {
        launch(["-ui-slow", "4", "-ui-reduce-motion", "YES"])
        hold(1.5)
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch.tap()
        hold(6)
    }

    func testF32_Breathe() {
        launch(["-ui-open", "gallery:controls", "-ui-slow", "1"])
        hold(12)
    }

    func testS4_I_DayTurn() {
        launch([])
        hold(1.5)
        app.buttons["next-day"].tap()
        hold(6)
    }

    func testS4_I_DayTurnReduced() {
        launch(["-ui-reduce-motion", "YES"])
        hold(1.5)
        app.buttons["next-day"].tap()
        hold(4)
    }

    func testS4_I_DayTurnSkip() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        app.buttons["next-day"].tap()
        hold(0.6)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        hold(4)
    }

    func testS4_I_WeekClose() {
        launch([])
        hold(1.5)
        url("event?name=week")
        hold(12)
    }

    func testS4_M_Review() {
        launch(["-ui-open", "gallery:stats", "-ui-slow", "4"])
        hold(1.5)
        app.buttons["gallery-review"].tap()
        hold(4)
    }

    func testS5_C_Toasts() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=ev.goodAutoEvent")
        hold(0.3)
        url("event?name=ev.serviceStory")
        hold(0.3)
        hold(6)
    }

    func testS5_E_MomentContract() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=ev.contractSigned")
        hold(12)
    }

    func testS5_E_MomentReduced() {
        launch(["-ui-slow", "1", "-ui-reduce-motion", "YES"])
        hold(1.5)
        url("event?name=ev.contractSigned")
        hold(4)
    }

    func still(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testS5_F_Alarm() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=ev.forcedSale")
        let title: XCUIElement = app.staticTexts["alarm-title"]
        expect(title, 60)
        XCTAssertGreaterThanOrEqual(title.frame.minX, 0, "the event is wider than the screen")
        hold(8)
        still("alarm")
        hold(2)
    }

    func testS5_F_AlarmReduced() {
        launch(["-ui-slow", "1", "-ui-reduce-motion", "YES"])
        hold(1.5)
        url("event?name=ev.forcedSale")
        hold(4)
    }

    func testS5_1_MoneyIn() {
        launch(["-ui-open", "bank:personal", "-ui-slow", "4"])
        hold(1.5)
        url("event?name=ev.goodAutoEvent")
        hold(6)
    }

    func testS5_2_CashRed() {
        launch(["-ui-open", "bank:personal", "-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.cashLow.critical")
        hold(4)
    }

    func testS5_3_PersonJoins() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=ev.appointed")
        hold(6)
    }

    func testS5_4_PersonLeaves() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=ev.managerResigns")
        hold(6)
    }

    func testS5_13_LevelUp() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=ev.levelUp")
        hold(12)
    }

    func testS5_15_AnswerBad() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.decisionAnswered.bad")
        hold(4)
    }

    func testS5_W_DayWithAlarm() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=ev.dayAlarm")
        hold(8)
        app.buttons["alert-continue"].tap()
        hold(2)
    }

    func testS5_W_AlarmSurvivesRelaunch() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.dayAlarm")
        hold(4)
        app.terminate()
        launch([])
        hold(4)
    }

    func testS5_K_GameOver() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=ev.gameOver")
        hold(16)
    }

    func testS5_K_GameOverReduced() {
        launch(["-ui-slow", "1", "-ui-reduce-motion", "YES"])
        hold(1.5)
        url("event?name=ev.gameOver")
        hold(6)
    }

    func testS5_Still_cards() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.bigPayment")
        hold(0.5)
        url("event?name=ev.inspectionFine")
        hold(0.5)
        url("event?name=ev.rivalOpens")
        hold(0.5)
        url("event?name=ev.managerResigns")
        hold(4)
    }

    func testS5_Still_bigPayment() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.bigPayment")
        hold(4)
    }

    func testS5_Still_alarmStrike() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.strike")
        hold(4)
    }

    func testS5_Still_momentSold() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.companySold")
        hold(4)
    }

    func testS5_Still_momentListed() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.listed")
        hold(4)
    }

    func testS5_Still_dealLost() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.contractLost")
        hold(4)
    }

    func testS5_Still_alarmFire() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.fire")
        hold(4)
    }

    func testS5_Still_alarmCourt() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.courtLost")
        hold(4)
    }

    func testS5_Still_lawCard() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.inspectionFine")
        hold(4)
    }

    func testS5_Still_rivalOpens() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.rivalOpens")
        hold(4)
    }

    func testS5_Still_alarmStorm() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.stormDamage")
        hold(4)
    }

    func testS5_Still_alarmCrash() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.marketCrashWarning")
        hold(4)
    }

    func testS5_Still_alarmOutvoted() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.outvotedSold")
        hold(4)
    }

    func testS5_Still_momentRichlist() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.richList")
        hold(4)
    }

    func testS5_Still_alarmForcedSale() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.forcedSale")
        hold(4)
    }

    func testS5_Still_alarmOverdraft() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.overdraftExceeded")
        hold(4)
    }

    func testS5_Still_saveError() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.saveError")
        hold(4)
    }

    func testS5_Still_momentAwards() {
        launch(["-ui-slow", "1"])
        hold(1.5)
        url("event?name=ev.businessAwards")
        hold(3)
        app.buttons["moment-continue"].tap()
        hold(4)
    }

    func testS5_Still_breakdown() {
        launch(["-ui-open", "gallery:eventRows", "-ui-slow", "1"])
        hold(1.5)
        app.buttons["gallery-decision-breakdown"].tap()
        hold(4)
    }

    func testS5_Still_misconduct() {
        launch(["-ui-open", "gallery:eventRows", "-ui-slow", "1"])
        hold(1.5)
        app.buttons["gallery-decision-misconduct"].tap()
        hold(4)
    }

    func testS4_J_Month() {
        launch([])
        hold(1.5)
        url("event?name=month")
        hold(14)
    }

    func testS4_J_Year() {
        launch([])
        hold(1.5)
        url("event?name=year")
        hold(16)
    }

    func testS4_J_WeekReduced() {
        launch(["-ui-reduce-motion", "YES"])
        hold(1.5)
        url("event?name=week")
        hold(6)
    }

    func firstLoanRow() -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bank-loan-' AND NOT identifier IN {'bank-loan-choose','bank-loan-continue','bank-loan-sign'}")).firstMatch
    }

    func testF8A_01_OpenBank() {
        launch(["-ui-open", "phone", "-ui-slow", "4"])
        hold(1.5)
        app.buttons["phone-app-Bank"].tap()
        hold(4)
    }

    func testF8A_02_OpenBankReduced() {
        launch(["-ui-open", "phone", "-ui-slow", "4", "-ui-reduce-motion", "YES"])
        hold(1.5)
        app.buttons["phone-app-Bank"].tap()
        hold(3)
    }

    func testF8A_03_PhoneWake() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        app.buttons["tab-Phone"].tap()
        hold(3)
    }

    func testF8A_04_Unlock() {
        launch(["-ui-open", "phone", "-phone.seenOpenApps", "bank,stats,inbox", "-ui-slow", "4"])
        hold(1.5)
        hold(3)
    }

    func testF8A_05_PayPart() {
        launch(["-ui-open", "bank:personal", "-ui-slow", "4"])
        hold(1.5)
        app.buttons["bank-tab-Loans"].tap()
        firstLoanRow().tap()
        app.buttons["loan-pay-part"].tap()
        hold(1.5)
        app.buttons["loan-part-half"].tap()
        app.buttons["loan-part-amount-pay"].tap()
        hold(1.5)
        app.buttons["confirm-go"].tap()
        hold(5)
    }

    func testF8A_06_LoanApproved() {
        launch(["-ui-open", "bank:personal", "-ui-slow", "4"])
        hold(1.5)
        app.buttons["bank-apply-loan"].tap()
        app.buttons["bank-loan-choose"].tap()
        app.buttons["bank-loan-continue"].tap()
        app.buttons["bank-loan-sign"].tapConfirming(app)
        hold(3)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        hold(12)
    }

    func testF8A_07_LoanApprovedReduced() {
        launch(["-ui-open", "bank:personal", "-ui-slow", "4", "-ui-reduce-motion", "YES"])
        hold(1.5)
        url("event?name=bank.loanApproved")
        hold(4)
    }

    func testF8A_08_StatementEarlier() {
        launch(["-ui-open", "bank:personal", "-ui-slow", "4"])
        hold(1.5)
        app.buttons["bank-tab-Statements"].tap()
        hold(1.5)
        app.buttons["bank-statement-earlier"].tap()
        hold(3)
    }

    func testF8A_11_NewsEdition() {
        launch(["-ui-open", "app:news", "-news.lastEditionSeen", "none", "-ui-slow", "4"])
        hold(3)
    }

    func testF8A_12_WeatherSky() {
        launch(["-ui-open", "app:news", "-ui-slow", "1"])
        hold(1.5)
        app.buttons["news-section-weather"].tap()
        hold(2)
    }

    func testF8A_13_WeatherSkyReduced() {
        launch(["-ui-open", "app:news", "-ui-slow", "1", "-ui-reduce-motion", "YES"])
        hold(1.5)
        app.buttons["news-section-weather"].tap()
        hold(2)
    }

    func testF8A_14_RankClimb() {
        launch(["-ui-open", "app:rankings", "-rankings.lastRank.netWorth", "60", "-rankings.lastWeek.netWorth", "-1", "-ui-slow", "4"])
        hold(4)
    }

    func testF8A_15_RankClimbReduced() {
        launch(["-ui-open", "app:rankings", "-rankings.lastRank.netWorth", "60", "-rankings.lastWeek.netWorth", "-1", "-ui-slow", "4", "-ui-reduce-motion", "YES"])
        hold(3)
    }

    func testF90_HomeClaimAll() {
        launch(["-ui-event", "mission.ready", "-ui-slow", "1"])
        hold(2)
        app.buttons["home-goals"].tap()
        hold(3)
    }

    func testF91_BoxFull() {
        launch(["-ui-slow", "1"])
        url("open?route=box:cabinet")
        hold(1.5)
        app.buttons["box-open"].tap()
        hold(5)
    }

    func testF92_BoxRepeat() {
        launch(["-ui-slow", "1"])
        url("open?route=box:cabinet")
        hold(1.5)
        app.buttons["box-open"].tap()
        hold(4)
        if app.buttons["box-again"].exists { app.buttons["box-again"].tap() }
        hold(4)
    }

    func testF93_BoxTen() {
        launch(["-ui-slow", "1"])
        url("open?route=box:cabinet")
        hold(1.5)
        app.buttons["box-open-ten"].tap()
        hold(6)
    }

    func testF94_BoxReduced() {
        launch(["-ui-slow", "1", "-ui-reduce-motion", "YES"])
        url("open?route=box:cabinet")
        hold(1.5)
        app.buttons["box-open"].tap()
        hold(3)
    }

    private func season(_ event: String) {
        launch(["-ui-event", event])
        url("open?route=seasonPass")
        expect(app.buttons["season-end-prize"])
        hold(3)
    }

    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testF95_SeasonClaimAll() {
        season("season.pass")
        picture("pass-owner")
        app.buttons["season-claim-all"].tap()
        hold(1.5)
        picture("claim-sheet")
        app.buttons["season-claim-confirm"].tap()
        hold(2)
        picture("claimed")
    }

    func testF95b_SeasonRoad() {
        season("season.ready")
        picture("road-free")
        app.buttons["season-next"].tap()
        hold(3)
        picture("reward-page")
        app.buttons["back-button"].firstMatch.tap()
        expect(app.buttons["season-end-prize"])
        app.buttons["season-end-prize"].tap()
        hold(3)
        picture("grand-prize")
        app.buttons["back-button"].firstMatch.tap()
        expect(app.buttons["unlock-battle-pass"])
        app.buttons["unlock-battle-pass"].tap()
        hold(3)
        picture("buy-pass")
    }

    func testF95c_SeasonLastDays() {
        season("season.last")
        picture("last-days")
    }

    func testF96_ProfileOpen() {
        launch(["-ui-slow", "1"])
        hold(1)
        app.buttons["home-profile"].tap()
        hold(2)
    }

    func testF97_Wardrobe() {
        launch(["-ui-slow", "1"])
        url("open?route=customise")
        hold(1.5)
        app.swipeUp()
        hold(1.2)
        app.swipeDown()
        hold(1.5)
    }

    func testF98_StoreOpen() {
        launch(["-ui-slow", "1"])
        app.buttons["tab-Store"].tap()
        hold(1.5)
        app.buttons["store-box-cabinet"].tap()
        hold(1.5)
    }

    func testF99_MissionClaim() {
        launch(["-ui-event", "mission.ready", "-ui-slow", "1"])
        url("open?route=app:goals")
        hold(1.5)
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "claim-mission-")).firstMatch.tap()
        hold(2)
    }

    func launchWithoutHome(_ extra: [String]) {
        app = XCUIApplication()
        app.launchArguments = ScreenShotsTests.showcaseArguments + ["-ui-calm"] + extra
        app.launch()
    }

    func tapWhenShown(_ id: String, timeout: TimeInterval = 10) {
        let e = app.buttons[id]
        XCTAssertTrue(e.waitForExistence(timeout: timeout), id)
        e.tap()
    }

    func testF60_LaunchLine() {
        launchWithoutHome(["-ui-slow", "4"])
        hold(6)
    }

    func testF61_ContinueVeil() {
        launch(["-ui-open", "title"])
        tapWhenShown("start-continue")
        hold(6)
    }

    func testF121_OpenWithSave() {
        app = XCUIApplication()
        app.launchArguments = ["-seedSave", "-ui-menu", "-ui-no-tracking", "-ui-slow", "4"]
        app.launch()
        for i in 0..<36 {
            let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            a.name = String(format: "open-with-save-%02d", i)
            a.lifetime = .keepAlways
            add(a)
            Thread.sleep(forTimeInterval: 0.4)
        }
    }

    func testF120_FirstLaunchCold() {
        app = XCUIApplication()
        app.launchArguments = ["-showcase", "-ui-first-launch", "-ui-calm", "-ui-no-tracking", "-ui-slow", "4"]
        app.launch()
        hold(14)
    }

    func testF64_LaunchReduced() {
        launchWithoutHome(["-ui-reduce-motion", "YES"])
        hold(4)
    }

    func testF65_FounderSign() {
        launchWithoutHome(["-ui-first-launch", "-ui-slow", "4"])
        for id in ["start-new", "terms-accept", "avatar-continue", "founder-next-name", "country-UK", "founder-start"] {
            if id == "country-UK" {
                expect(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'country-'")).firstMatch, 20)
                for _ in 0..<20 where !(app.buttons[id].exists && app.buttons[id].isHittable) { app.swipeUp(velocity: .slow) }
            }
            tapWhenShown(id, timeout: 20)
        }
        hold(6)
        tapWhenShown("home-start-business", timeout: 40)
        let trade = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'trade-' AND NOT label CONTAINS 'not available'")).firstMatch
        XCTAssertTrue(trade.waitForExistence(timeout: 20))
        trade.tap()
        tapWhenShown("first-trade-open")
        app.walkToFoundingSign()
        let pay = app.buttons["new-company-pay"]
        XCTAssertTrue(pay.waitForExistence(timeout: 10))
        pay.tap()
        hold(12)
    }

    func testF66_FoundLater() {
        launch(["-ui-open", "newCompany"])
        let trade = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'trade-' AND enabled == true")).firstMatch
        XCTAssertTrue(trade.waitForExistence(timeout: 10))
        trade.tap()
        app.walkToFoundingSign()
        let pay = app.buttons["new-company-pay"]
        XCTAssertTrue(pay.waitForExistence(timeout: 10))
        pay.tap()
        hold(8)
    }

    func testF69_StartCompany() {
        launchWithoutHome(["-ui-first-launch"])
        tapWhenShown("start-new", timeout: 40)
        expect(app.buttons["terms-accept"], 20)
        hold(3)
        for id in ["terms-accept", "avatar-continue", "founder-next-name"] { tapWhenShown(id, timeout: 20) }
        let country = app.buttons["country-NO"]
        expect(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'country-'")).firstMatch, 20)
        for _ in 0..<20 where !(country.exists && country.isHittable) { app.swipeUp(velocity: .slow) }
        tapWhenShown("country-NO", timeout: 20)
        tapWhenShown("founder-start", timeout: 20)
        tapWhenShown("home-start-business", timeout: 40)
        let trade = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'trade-' AND NOT label CONTAINS 'not available'")).firstMatch
        expect(trade, 20)
        hold(3)
        trade.tap()
        tapWhenShown("first-trade-open")
        expect(app.buttons["new-company-start"], 10)
        hold(3)
        app.walkToFoundingSign()
        hold(2)
        tapWhenShown("new-company-pay")
        expect(app.buttons["new-company-set-up"], 15)
        hold(4)
        tapWhenShown("new-company-set-up")
        expect(app.buttons["setup-open"], 15)
        hold(4)
        url("event?name=setup.half")
        hold(5)
        url("event?name=setup.ready")
        hold(5)
        app.swipeUp(velocity: .slow)
        hold(3)
    }

    func testF70_SecondCompany() {
        launch(["-ui-open", "newCompany"])
        let trade = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'trade-' AND enabled == true")).firstMatch
        expect(trade, 10)
        trade.tap()
        app.walkToFoundingSign()
        tapWhenShown("new-company-pay")
        tapWhenShown("new-company-set-up", timeout: 15)
        expect(app.buttons["setup-open"], 15)
        hold(4)
        app.swipeUp(velocity: .slow)
        hold(3)
    }

    func testF67_Spotlight() {
        launch(["-ui-open", "tutorial", "-ui-slow", "2"])
        hold(2)
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'company-card-'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        hold(4)
    }

    func testF68_SpotlightReduced() {
        launch(["-ui-open", "tutorial", "-ui-reduce-motion", "YES"])
        hold(4)
    }
}
