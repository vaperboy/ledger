import XCTest

extension FilmTests {
    private func openFirstLot() {
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'auction-'")).firstMatch
        if card.waitForExistence(timeout: 6) { card.tap() }
    }

    private func bid() {
        let bid = app.buttons["auction-bid"]
        if bid.waitForExistence(timeout: 4) { bid.tap() }
    }

    func testF110_LiveRow() {
        launch(["-ui-slow", "1", "-ui-net", "slow", "-ui-signed-in", "-ui-open", "app:auctions"])
        hold(6)
    }

    func testF111_BidPending() {
        launch(["-ui-slow", "1", "-ui-net", "slow", "-ui-signed-in", "-ui-open", "app:auctions"])
        openFirstLot()
        bid()
        hold(5)
    }

    func testF112_BidRefused() {
        launch(["-ui-slow", "1", "-ui-net", "slow", "-ui-sim-close", "-ui-signed-in", "-ui-open", "app:auctions"])
        openFirstLot()
        bid()
        hold(5)
    }

    func testF113_FriendLive() {
        launch(["-ui-slow", "1", "-ui-net", "slow", "-ui-signed-in", "-ui-open", "friends"])
        hold(2)
        let accept = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'friends-accept' OR identifier == 'invite-accept'")).firstMatch
        if accept.waitForExistence(timeout: 6) { accept.tap() }
        hold(3)
    }

    func testF114_ChatSend() {
        launch(["-ui-slow", "1", "-ui-net", "flaky", "-ui-signed-in", "-ui-open", "chat:1"])
        let composer = app.descendants(matching: .any)["chat-composer"]
        if composer.waitForExistence(timeout: 6) {
            composer.tap()
            composer.typeText("See you at the auction")
        }
        let send = app.buttons["chat-send"]
        if send.waitForExistence(timeout: 2) { send.tap() }
        hold(7)
    }

    func testF115_VoteLive() {
        launch(["-ui-slow", "1", "-ui-net", "slow", "-ui-signed-in", "-ui-open", "company:cafe"])
        let vote = app.buttons["jv-vote"]
        if vote.waitForExistence(timeout: 6) { vote.tap() }
        hold(4)
    }

    func testF116_LeaseSheet() {
        launch(["-ui-slow", "1", "-ui-net", "slow", "-ui-signed-in", "-ui-sim-other-device", "-ui-open", "lease"])
        hold(4)
    }

    func testF117_OfflineMark() {
        launch(["-ui-slow", "1", "-ui-net", "offline", "-ui-net-for", "5", "-ui-signed-in"])
        hold(8)
    }

    func testF118_LinkReduced() {
        launch(["-ui-slow", "1", "-ui-net", "offline", "-ui-net-for", "5", "-ui-signed-in", "-ui-reduce-motion", "YES"])
        hold(6)
    }

    func testF119_StaleStamp() {
        launch(["-ui-slow", "1", "-ui-net", "offline", "-ui-signed-in", "-ui-open", "friends"])
        _ = app.staticTexts["stale-stamp"].waitForExistence(timeout: 4)
        hold(3)
        still("stale-stamp")
        hold(2)
    }
}
