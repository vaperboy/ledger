import XCTest

extension FilmTests {
    func testF7CA01_Routes() {
        for route in ["chain:first", "entity:chain:overview", "startups:browse"] {
            launch(["-showcase-empire", "-ui-slow", "1", "-ui-open", route])
            hold(3)
            app.terminate()
        }
    }
}
