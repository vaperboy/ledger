import XCTest

extension ScreenShotsTests {
    func shootTextSizeSet(_ size: String) {
        let routes: [(String, String)] = [("home", "home"), ("lower", "home"), ("company", "company:cafe"), ("bank", "app:bank"), ("market", "app:market"), ("store", "store"), ("profile", "app:profile"), ("inbox", "app:inbox"), ("group", "group"), ("startups", "startups"), ("phone", "phone"), ("states", "galleryStates")]
        for (name, route) in routes {
            screen(name + "-" + size) {
                openFromHome(route)
                if name == "lower" { app.swipeUp() }
                return nil
            }
        }
    }

    func testX_TextAX1() {
        letter = "X"
        shootTextSizeSet("ax1")
    }

    func testY_TextAX5() {
        letter = "Y"
        shootTextSizeSet("ax5")
    }
}
