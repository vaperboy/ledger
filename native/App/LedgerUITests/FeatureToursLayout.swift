import XCTest

extension FeatureToursTests {
    private func barTop() -> CGFloat? {
        find { (h: Hit) -> Bool in h.id.hasPrefix("tab-") && h.type == .button }.map { (h: Hit) -> CGFloat in h.frame.minY }
    }

    private func clearOfBar(_ label: String) -> R {
        guard let target = bringIn({ (h: Hit) -> Bool in h.label.localizedCaseInsensitiveContains(label) }, wait: 4, search: true) else { return .fail("no '\(label)' on screen") }
        guard let top = barTop() else { return .fail("no tab bar") }
        pause(0.5)
        let seen: Hit = find { (h: Hit) -> Bool in h.label.localizedCaseInsensitiveContains(label) } ?? target
        return seen.frame.maxY <= top + 1 ? .pass("bottom \(Int(seen.frame.maxY)), bar \(Int(top))") : .fail("'\(label)' ends at \(Int(seen.frame.maxY)) under the tab bar at \(Int(top))")
    }

    func testL01_CompanyBottomInset() {
        step("layout: the last row of the company Overview clears the tab bar") {
            guard openEntityTab(groupEntity(), "Overview") else { return .skip("no entity Overview") }
            return clearOfBar("Add a location")
        }
        step("layout: Owners with the company on the market is a compact card above the tab bar") {
            guard openSellSection(), tapID("sell-open", wait: 3), popupUp(3) else { return .skip("no Sell company sheet") }
            _ = tapWhere(wait: 2) { (h: Hit) -> Bool in h.type == .button && h.label.hasPrefix("Offers") }
            guard tapEnabled("sell-go", wait: 3) else { closePopup(); return .fail("sell-go not tappable") }
            _ = waitPopupGone(4)
            var n = 0
            while n < 2 && popupUp(1) { closePopup(); n += 1 }
            guard bringIn({ (h: Hit) -> Bool in h.label == "Take it off the market" }, wait: 5, search: true) != nil else { return .fail("not listed") }
            guard let quiet = find(wait: 3, { (h: Hit) -> Bool in h.id == "sale-quiet" }) else { return .fail("no compact sale card (sale-quiet)") }
            attachSettledScreen("layout-sale-card")
            guard quiet.frame.height < 90 else { return .fail("the empty-offers block is \(Int(quiet.frame.height)) pt tall") }
            return clearOfBar("No offers yet")
        }
    }

    func testL02_AddServiceSheet() {
        step("layout: Add a service locks only what is locked and says why") {
            guard openCompany("Fact"), tapID("company-tab-sales") else { return .skip("no company Sales") }
            guard tapID("sales-add-item", search: true), popupUp(3) else { return .skip("no Add sheet") }
            let locked: Hit? = find(wait: 2) { (h: Hit) -> Bool in h.id == "new-item-locked" }
            let options: Int = hits().filter { (h: Hit) -> Bool in h.id == "new-item-option" }.count
            attachSettledScreen("layout-add-sheet")
            closePopup()
            guard options > 0 else { return .skip("no options to add") }
            guard let locked else { return .pass("\(options) options, nothing locked") }
            return locked.label.contains("Locked") ? .pass("\(options) options, one locked row: \(locked.label)") : .fail("locked row gives no reason: \(locked.label)")
        }
    }

    func testL03_EquipmentCards() {
        step("layout: equipment cards show a readable condition and the full name") {
            guard openCompany("Fact"), tapID("company-tab-manage"), tapID("manage-equipment", search: true) else { return .skip("no Equipment") }
            let cards: [Hit] = hits().filter { (h: Hit) -> Bool in h.id.hasPrefix("equipment-unit-") || h.id.hasPrefix("equipment-vehicle-") }
            attachSettledScreen("layout-equipment")
            guard !cards.isEmpty else { return .skip("no equipment cards") }
            let bad: [String] = cards.filter { (h: Hit) -> Bool in !h.label.contains("Condition") || !h.label.contains("percent") }.map { (h: Hit) -> String in h.label }
            return bad.isEmpty ? .pass("\(cards.count) cards") : .fail("cards without a condition: \(bad.prefix(2))")
        }
    }

    func testL04_SettingsAskChips() {
        step("layout: Ask before spending chips fit and the Sounds pointer row is gone") {
            guard openPhoneApp("Settings") else { return .skip("no Settings app") }
            guard bringIn({ (h: Hit) -> Bool in h.id.hasPrefix("ask-step-") }, wait: 4, search: true) != nil else { return .fail("no ask chips") }
            let chips: [Hit] = hits().filter { (h: Hit) -> Bool in h.id.hasPrefix("ask-step-") }
            attachSettledScreen("layout-settings-ask")
            let cut: [String] = chips.filter { (h: Hit) -> Bool in h.frame.minX < win().minX + 4 || h.frame.maxX > win().maxX - 4 }.map { (h: Hit) -> String in h.id }
            if !cut.isEmpty { return .fail("chips cut at the edge: \(cut)") }
            if has("settings-wardrobe") { return .fail("the leftover Sounds and haptics row is still there") }
            return .pass("\(chips.count) chips")
        }
    }
}
