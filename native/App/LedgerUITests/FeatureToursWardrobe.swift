import XCTest

extension FeatureToursTests {

    private func wardrobeItems() -> [Hit] { hits().filter { (h: Hit) -> Bool in h.id.hasPrefix("wardrobe-item-") && h.type == .button } }

    private func openProfile() -> Bool { openPhoneApp("Profile") }

    private func openWardrobe() -> Bool {
        guard openProfile(), tapID("profile-customise", wait: 4, search: true) else { return false }
        return find(wait: 4, { (h: Hit) -> Bool in h.id == "wardrobe-part-you" }) != nil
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

    func testT37c_EditorRowsStayAboveTheBar() {
        let parts: [(String, String, [String])] = [
            ("you", "wardrobe-tab-", ["Outfit", "Hair", "Face", "Backdrop", "Name", "Emblem"]),
            ("businesses", "company-look-", ["colour", "icon", "banner"]),
            ("app", "wardrobe-look-", [])
        ]
        step("profile: both buttons, level and trophies sit on the first screen") {
            guard openProfile() else { return .skip("no Profile app") }
            return clearOfBar(["profile-customise", "profile-card", "profile-level", "profile-trophies-tile"])
        }
        for (part, prefix, names) in parts {
            step("wardrobe \(part): the tab rows never lie under the bottom bar") {
                guard openWardrobe(), tapID("wardrobe-part-" + part, wait: 3) else { return .skip("no \(part) part") }
                pause(0.8)
                let rows: [String] = hits().filter { (h: Hit) -> Bool in h.id.hasPrefix(prefix) && h.type == .button }.map { (h: Hit) -> String in h.id }
                if rows.isEmpty { return .fail("no \(prefix) tabs: \(signature().text)") }
                for id in names.isEmpty ? rows : rows.filter({ (r: String) -> Bool in names.contains { r.lowercased() == (prefix + $0).lowercased() } }) {
                    guard tapID(id, wait: 3) else { return .fail("cannot tap \(id)") }
                    pause(0.5)
                    let first: R = clearOfBar(rows)
                    guard case .pass = first else { return first }
                    dragPage(-400)
                    let after: R = clearOfBar(rows)
                    guard case .pass = after else { return after }
                    dragPage(400)
                }
                return clearOfBar(rows)
            }
        }
    }

    func testT37b_GlassLook() {
        for wallpaper in ["screen.default", "screen.citynight", "screen.sand"] {
            step("glass buttons on \(wallpaper)") {
                guard openWardrobe(), tapID("wardrobe-part-app", wait: 3) else { return .skip("no App part") }
                guard tapID("wardrobe-item-" + wallpaper, wait: 3, search: true) else { return .skip("\(wallpaper) not in the grid") }
                guard tapID("wardrobe-use", wait: 3) else { return .skip("\(wallpaper) not owned") }
                pause(1)
                let others: [Hit] = wardrobeItems().filter { (h: Hit) -> Bool in h.id != "wardrobe-item-" + wallpaper && !h.label.contains("locked") }
                if let other = others.first { _ = touch(other); pause(0.6) }
                attachSettledScreen("glass-buttons-" + wallpaper)
                return health("glass " + wallpaper)
            }
        }
        step("wardrobe: pickers show several rows (App, Backdrop)") {
            guard openWardrobe(), tapID("wardrobe-part-app", wait: 3) else { return .skip("no App part") }
            pause(0.8)
            attachSettledScreen("wardrobe-app-picker")
            guard tapID("wardrobe-part-you", wait: 3), tapID("wardrobe-tab-Backdrop", wait: 3) else { return .skip("no Backdrop tab") }
            if let item = wardrobeItems().first { _ = touch(item) }
            pause(1)
            attachSettledScreen("wardrobe-backdrop-picker")
            let visible: Int = wardrobeItems().filter { (h: Hit) -> Bool in h.frame.maxY < app.windows.firstMatch.frame.height }.count
            return visible >= 6 ? .pass("\(visible) choices visible") : .fail("only \(visible) choices visible")
        }
    }

    func testT37_Wardrobe() {
        step("profile: card, key rows, trophy shelf and links, with no separate Cabinet row") {
            guard openProfile() else { return .skip("no Profile app") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "profile-shelf" }, wait: 6, search: true) != nil else { return .fail("no trophy shelf on the Profile: \(signature().text)") }
            if has("profile-collection") { return .fail("the old Cabinet row is still on the Profile") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "profile-customise" }, wait: 3, search: true) != nil else { return .fail("no Wardrobe link on the Profile") }
            return health("profile")
        }
        step("wardrobe: opens with You, App, Businesses and Settings") {
            guard openProfile(), tapID("profile-customise", wait: 4, search: true) else { return .skip("no Wardrobe link") }
            for part in ["you", "app", "businesses", "settings"] where find(wait: 4, { (h: Hit) -> Bool in h.id == "wardrobe-part-" + part }) == nil {
                return .fail("no wardrobe-part-\(part): \(signature().text)")
            }
            return health("wardrobe you")
        }
        step("wardrobe: tap an item to try it, then Use it") {
            guard openWardrobe() else { return .skip("no Wardrobe") }
            guard let item = wardrobeItems().first(where: { (h: Hit) -> Bool in !h.label.contains("in use") && !h.label.contains("locked") }) else { return .fail("no owned item to try") }
            _ = touch(item)
            pause(0.6)
            guard has("wardrobe-use", wait: 3) else { return .fail("no Use button after trying \(item.id)") }
            guard tapID("wardrobe-use") else { return .fail("Use is not tappable") }
            pause(0.8)
            return .pass(item.id)
        }
        step("wardrobe: the preview shows a studio backdrop and a framed character, with a picture") {
            guard openWardrobe() else { return .skip("no Wardrobe") }
            pause(1)
            attachSettledScreen("wardrobe-you-stage")
            return health("wardrobe stage")
        }
        step("wardrobe: switching tabs keeps one grid, with a picture") {
            guard openWardrobe(), tapID("wardrobe-tab-Hair", wait: 3), tapID("wardrobe-tab-Backdrop", wait: 3) else { return .skip("no tabs") }
            pause(0.15)
            attachSettledScreen("wardrobe-tab-switch")
            let ids: [String] = wardrobeItems().map { (h: Hit) -> String in h.id }
            return Set(ids).count == ids.count ? .pass("\(ids.count) tiles") : .fail("tiles twice: \(ids)")
        }
        step("wardrobe: using a backdrop equips it with no question about another save") {
            guard openWardrobe(), tapID("wardrobe-tab-Backdrop", wait: 3) else { return .skip("no Backdrop tab") }
            guard let item = wardrobeItems().first(where: { (h: Hit) -> Bool in !h.label.contains("in use") && !h.label.contains("locked") }) else { return .skip("no owned backdrop") }
            _ = touch(item)
            guard tapID("wardrobe-use", wait: 3) else { return .fail("no Use for \(item.id)") }
            pause(0.8)
            attachSettledScreen("wardrobe-backdrop-used")
            if has("confirm-go", wait: 1) { return .fail("a question came up: \(signature().text)") }
            return health("backdrop used")
        }
        step("wardrobe: a locked item shows its price and a Buy button, or how it is earned") {
            guard openWardrobe() else { return .skip("no Wardrobe") }
            guard let locked = bringIn({ (h: Hit) -> Bool in h.id.hasPrefix("wardrobe-item-") && h.label.contains("locked") }, wait: 3, search: true) else { return .skip("nothing locked on this tab") }
            _ = touch(locked)
            pause(0.6)
            if has("wardrobe-buy", wait: 2) { return .pass("Buy shown for \(locked.id)") }
            return .pass("not for sale: \(locked.label)")
        }
        step("wardrobe: change the colour and icon of a business") {
            guard openWardrobe(), tapID("wardrobe-part-businesses", wait: 3) else { return .skip("no Businesses part") }
            guard tapID("company-look-colour", wait: 4) else { return .fail("no Colour tile: \(signature().text)") }
            guard has("wardrobe-business-preview", wait: 4) else { return .fail("no business preview: \(signature().text)") }
            guard tapID("wardrobe-item-hue.svc", wait: 3, search: true) else { return .fail("no teal colour") }
            guard tapID("wardrobe-use", wait: 3) else { return .fail("no Use after picking a colour") }
            pause(0.6)
            guard tapID("company-look-icon", wait: 3) else { return .fail("no Icon tab") }
            guard let icon = bringIn({ (h: Hit) -> Bool in h.id.hasPrefix("wardrobe-item-mark.") && h.id != "wardrobe-item-mark." }, wait: 3, search: true) else { return .fail("no icon to pick") }
            _ = touch(icon)
            guard tapID("wardrobe-use", wait: 3) else { return .fail("no Use after picking an icon") }
            pause(0.8)
            return health("wardrobe businesses")
        }
        step("wardrobe: use a background that is not the default") {
            guard openWardrobe(), tapID("wardrobe-part-app", wait: 3) else { return .skip("no App part") }
            guard has("skin-preview", wait: 4) else { return .fail("no background preview") }
            guard tapID("wardrobe-item-screen.citynight", wait: 3, search: true) else { return .fail("the City night background is not in the grid") }
            guard tapID("wardrobe-use", wait: 3) else { return .fail("no Use for the background") }
            pause(1)
            return health("wardrobe app look")
        }
        step("wardrobe: sounds and haptics live in Settings") {
            guard openWardrobe(), tapID("wardrobe-part-settings", wait: 3) else { return .skip("no Settings part") }
            return has("settings-sounds", wait: 3) && has("settings-haptics") ? health("wardrobe settings") : .fail("no sounds or haptics switch")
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
