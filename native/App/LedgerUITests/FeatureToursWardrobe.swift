import XCTest

extension FeatureToursTests {

    private func wardrobeItems() -> [Hit] { hits().filter { (h: Hit) -> Bool in h.id.hasPrefix("wardrobe-item-") && h.type == .button } }

    private func openProfile() -> Bool { openPhoneApp("Profile") }

    private func openWardrobe() -> Bool {
        guard openProfile(), tapID("profile-customise", wait: 4, search: true) else { return false }
        return find(wait: 4, { (h: Hit) -> Bool in h.id == "wardrobe-more" }) != nil
    }

    private func tabBarTop() -> CGFloat {
        hits().filter { (h: Hit) -> Bool in (h.id.hasPrefix("tab-") || h.id == "next-day") && h.type == .button && h.frame.minY > win().midY }
            .map { (h: Hit) -> CGFloat in h.frame.minY }.min() ?? win().maxY
    }

    private func clearOfBar(_ ids: [String]) -> R {
        let bar: CGFloat = tabBarTop()
        for id in ids {
            guard let h = find(wait: 3, { (h: Hit) -> Bool in h.id == id }) else { return .fail("\(id) is not on screen: \(signature().text)") }
            if h.frame.maxY > bar + 0.5 || h.frame.minY < win().minY { return .fail("\(id) ends at \(Int(h.frame.maxY)), the bottom bar starts at \(Int(bar))") }
        }
        return .pass()
    }

    private func openRow(_ row: String) -> Bool {
        openWardrobe() && tapID("wardrobe-more", wait: 3, search: true) && tapID(row, wait: 4, search: true)
    }

    private func openHomeBackdrops() -> Bool { openRow("wardrobe-backdrop") }

    private func openCompanyLook() -> Bool { openCompany("Caf") && tapID("company-customise", wait: 4) }

    func testT37c_EditorRowsStayAboveTheBar() {
        step("profile: the one button, level and trophies sit on the first screen") {
            guard openProfile() else { return .skip("no Profile app") }
            return clearOfBar(["profile-customise", "profile-level", "profile-trophies-all"])
        }
        step("my look: the last choice and the last row can be scrolled clear of the bar") {
            guard openWardrobe() else { return .skip("no My look") }
            dragPage(-900)
            dragPage(-900)
            return clearOfBar(["wardrobe-more"])
        }
        step("company look: the last row can be scrolled clear of the bar") {
            guard openCompanyLook() else { return .skip("no company look") }
            dragPage(-900)
            dragPage(-900)
            return clearOfBar(["company-card-share"])
        }
        step("profile: exactly one row opens the trophies page") {
            guard openProfile() else { return .skip("no Profile app") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "profile-shelf" }, wait: 6, search: true) != nil else { return .fail("no shelf: \(signature().text)") }
            let rows: Int = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ OR identifier == %@", "profile-trophies-all", "profile-trophies-tile")).count
            return rows == 1 ? .pass() : .fail("\(rows) rows open the trophies page")
        }
    }

    func testT37b_GlassLook() {
        for wallpaper in ["screen.default", "screen.citynight", "screen.sand"] {
            step("glass buttons on \(wallpaper)") {
                guard openHomeBackdrops() else { return .skip("no Backdrop page") }
                guard tapID("wardrobe-item-" + wallpaper, wait: 3, search: true) else { return .skip("\(wallpaper) not in the row") }
                guard tapID("wardrobe-use", wait: 3, search: true) else { return .skip("\(wallpaper) not owned") }
                pause(1)
                attachSettledScreen("glass-buttons-" + wallpaper)
                return health("glass " + wallpaper)
            }
        }
    }

    func testT37_Wardrobe() {
        step("profile: card, key rows, shelf and links, with no separate Cabinet row") {
            guard openProfile() else { return .skip("no Profile app") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "profile-shelf" }, wait: 6, search: true) != nil else { return .fail("no shelf on the Profile: \(signature().text)") }
            if has("profile-collection") { return .fail("the old Cabinet row is still on the Profile") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "profile-customise" }, wait: 3, search: true) != nil else { return .fail("no My look link on the Profile") }
            return health("profile")
        }
        step("my look: tap a choice, then wear it") {
            guard openWardrobe() else { return .skip("no My look") }
            guard let item = wardrobeItems().first(where: { (h: Hit) -> Bool in !h.label.contains("in use") && !h.label.contains("locked") }) else { return .fail("no owned item to try") }
            _ = touch(item)
            pause(0.6)
            guard has("wardrobe-use", wait: 3) else { return .fail("no Wear it button after trying \(item.id)") }
            guard tapID("wardrobe-use") else { return .fail("Wear it is not tappable") }
            pause(0.8)
            return .pass(item.id)
        }
        step("my look: the character stands on the page, with a picture") {
            guard openWardrobe() else { return .skip("no My look") }
            pause(1)
            attachSettledScreen("wardrobe-you-stage")
            return health("wardrobe stage")
        }
        step("my look: switching tabs keeps one set of choices, with a picture") {
            guard openWardrobe(), tapID("wardrobe-tab-Hair", wait: 3), tapID("wardrobe-tab-Face", wait: 3) else { return .skip("no tabs") }
            pause(0.15)
            attachSettledScreen("wardrobe-tab-switch")
            let ids: [String] = wardrobeItems().map { (h: Hit) -> String in h.id }
            return Set(ids).count == ids.count ? .pass("\(ids.count) tiles") : .fail("tiles twice: \(ids)")
        }
        step("card picture: using one asks no question about another save") {
            guard openRow("wardrobe-picture") else { return .skip("no card picture page") }
            guard let item = wardrobeItems().first(where: { (h: Hit) -> Bool in !h.label.contains("in use") && !h.label.contains("locked") }) else { return .skip("no owned backdrop") }
            _ = touch(item)
            guard tapID("wardrobe-use", wait: 3, search: true) else { return .fail("no Use for \(item.id)") }
            pause(0.8)
            attachSettledScreen("wardrobe-backdrop-used")
            if has("confirm-go", wait: 1) { return .fail("a question came up: \(signature().text)") }
            return health("backdrop used")
        }
        step("company look: change the logo and banner of a business") {
            guard openCompanyLook() else { return .skip("no company look") }
            guard tapID("company-look-logo", wait: 3, search: true), has("wardrobe-business-preview", wait: 4) else { return .fail("no business preview: \(signature().text)") }
            guard tapID("company-look-banner", wait: 3, search: true), has("company-all-banners", wait: 3) else { return .fail("no Banner part: \(signature().text)") }
            guard tapID("company-look-logo", wait: 3), has("company-all-logos", wait: 3) else { return .fail("no Logo part: \(signature().text)") }
            return health("company look")
        }
        step("backdrop: use one that is not the default") {
            guard openHomeBackdrops() else { return .skip("no Backdrop page") }
            guard has("skin-preview", wait: 4) else { return .fail("no backdrop preview") }
            guard tapID("wardrobe-item-screen.citynight", wait: 3, search: true) else { return .fail("the City night backdrop is not in the row") }
            guard tapID("wardrobe-use", wait: 3, search: true) else { return .fail("no Use for the backdrop") }
            pause(1)
            return health("backdrop worn")
        }
        step("with the background: Home reads clearly") {
            backToTabs()
            guard goTab("Home") else { return .fail("no Home") }
            pause(1)
            return health("home with a background")
        }
        step("with the background: a business page shows the new mark and reads clearly") {
            guard openCompany("Caf") else { return .skip("no Cafe on Home") }
            pause(1)
            return health("business page with a background")
        }
        step("with the background: the Bank reads clearly") {
            _ = goTab("Home")
            guard openPhoneApp("Bank") else { return .skip("no Bank") }
            pause(1)
            return health("bank with a background")
        }
    }
}
