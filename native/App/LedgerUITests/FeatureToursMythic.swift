import XCTest

extension FeatureToursTests {
    func testT37d_MythicWallpaper() {
        step("wardrobe: Mythic wallpapers sit in the App picker and one can be tried") {
            guard openPhoneApp("Profile"), tapID("profile-customise", wait: 4, search: true) else { return .skip("no Wardrobe link") }
            guard find(wait: 4, { (h: Hit) -> Bool in h.id == "wardrobe-part-you" }) != nil else { return .skip("no Wardrobe") }
            guard tapID("wardrobe-part-app", wait: 3) else { return .skip("no App part") }
            pause(0.8)
            guard let mythic = bringIn({ (h: Hit) -> Bool in h.id.hasPrefix("wardrobe-item-screen.mythic.") }, wait: 3, search: true) else { return .fail("no Mythic wallpaper in the App picker") }
            attachSettledScreen("wardrobe-mythic-grid")
            _ = touch(mythic)
            pause(2)
            attachSettledScreen("wardrobe-mythic-tried")
            if has("wardrobe-use", wait: 2), tapID("wardrobe-use") {
                pause(3)
                attachSettledScreen("wardrobe-mythic-equipped")
                return health("wardrobe mythic equipped")
            }
            return health("wardrobe mythic tried")
        }
    }
}
