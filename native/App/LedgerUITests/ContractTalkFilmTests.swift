import XCTest

extension FilmTests {
    func testP20_ContractTalk() {
        launch([])
        url("open?route=company:cafe:staff")
        hold(1.5)
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'team-worker-'")).firstMatch.tap()
        hold(1)
        app.buttons["worker-discuss"].tap()
        hold(4)
        app.buttons["chat-answer-1"].tap()
        hold(3)
    }
}
