import XCTest

extension FeatureToursTests {

    private func openLookForBusinesses() -> Bool {
        guard openPhoneApp("Profile"), tapID("profile-customise", wait: 4, search: true) else { return false }
        guard tapID("wardrobe-more", wait: 4, search: true), tapID("wardrobe-companies", wait: 4, search: true) else { return false }
        return bringIn({ (h: Hit) -> Bool in h.id == "company-more" }, wait: 4, search: true) != nil
    }

    func testT61_BackFromStoreDoors() {
        for place in ["rankings", "profile", "marketplace"] {
            step("where seen: Back from the \(place) returns to Where it shows") {
                guard openLookForBusinesses(), tapID("company-more", wait: 4, search: true), tapID("company-where", wait: 3, search: true) else { return .skip("no business look") }
                guard tapID("company-where-" + place, wait: 4, search: true) else { return .fail("no \(place) row") }
                guard tapBack() else { return .fail("no Back on the \(place) page: \(signature().text)") }
                return has("company-where-" + place, wait: 4) ? .pass() : .fail("Back did not return to Where it shows: \(signature().text)")
            }
        }
        step("company look: the chosen business is kept while looking at another part") {
            guard openLookForBusinesses() else { return .skip("no business look") }
            guard tapID("company-switch", wait: 3, search: true) else { return .waiting("one business only") }
            let rows: [String] = ids(prefix: "company-which-", wait: 3).filter { (id: String) -> Bool in Int(id.dropFirst("company-which-".count)) != nil }
            guard rows.count > 1 else { return .fail("no second company to pick: \(signature().text)") }
            guard tapID(rows[1]), tapID("company-look-banner", wait: 3, search: true), tapID("company-look-logo", wait: 3) else { return .fail("cannot switch parts") }
            guard tapID("company-switch", wait: 3, search: true) else { return .fail("no switch button: \(signature().text)") }
            return find(wait: 3, { (h: Hit) -> Bool in h.id == rows[1] && h.selected }) != nil ? .pass() : .fail("the second business is no longer chosen")
        }
        step("store: See all packs opens over the box and Back returns to it") {
            guard goTab("Store"), tapID("store-door-boxes", wait: 4), tapID("store-box-elite", wait: 4, search: true), tapID("box-open-ten", wait: 4) else { return .skip("no box page from the Store front") }
            guard tapID("short-see-packs", wait: 3) else { return .waiting("enough gold, so no short of gold card") }
            guard has("gold-packs-page", wait: 4), tapBack() else { return .fail("no gold page with a Back: \(signature().text)") }
            return has("box-open-ten", wait: 4) ? .pass() : .fail("Back did not return to the box: \(signature().text)")
        }
        step("season pass: Other ways in the Store opens the Store front") {
            guard goTab("Home"), tapID("home-goals", wait: 4, search: true), tapID("goals-tab-Pass", wait: 4) else { return .skip("Goals not reachable") }
            guard tapID("unlock-battle-pass", wait: 4, search: true), tapID("season-other-ways", wait: 4, search: true) else { return .waiting("premium already owned") }
            return has("store-open-pass", wait: 6) ? .pass() : .fail("not on the Season Pass shelf: \(signature().text)")
        }
    }
}
