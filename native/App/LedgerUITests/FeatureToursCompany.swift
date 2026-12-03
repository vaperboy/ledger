import XCTest

extension FeatureToursTests {

    private var sections: [String] { ["overview", "team", "manage", "sales", "stats"] }

    func testT10_CompanySections() {
        for (part, label) in [("Caf", "Cafe"), ("Gym", "Gym")] {
            var opened = false
            step("company \(label): opens on Overview") {
                guard openCompany(part) else { return .skip("no \(label) on Home") }
                opened = true
                return isSelected("company-tab-overview") ? .pass(signature().text) : .fail("Overview is not the selected section on open")
            }
            for sec in sections {
                step("company \(label): section \(sec) switches in place") {
                    guard opened else { return .skip("company not opened") }
                    guard tapID("company-tab-\(sec)") else { return .fail("no company-tab-\(sec) button") }
                    return isSelected("company-tab-\(sec)") ? .pass() : .fail("tapped but the section is not selected")
                }
                step("company \(label): section \(sec) health") { opened ? health("company \(label) \(sec)") : .skip("company not opened") }
            }
            for p in ["finances", "customers"] {
                step("company \(label): Stats part \(p)") {
                    guard opened else { return .skip("company not opened") }
                    guard tapID("company-tab-stats") else { return .fail("no company-tab-stats button") }
                    guard tapID("stats-part-\(p)") else { return .skip("no \(p) part for this company") }
                    guard isSelected("company-tab-stats") else { return .fail("the \(p) part left the Stats section") }
                    return health("company \(label) stats \(p)")
                }
            }
            step("company \(label): one Back returns to Home from any section") {
                guard opened else { return .skip("company not opened") }
                _ = tapID("company-tab-sales")
                guard tapBack() else { return .fail("no Back button") }
                return homeVisible(4) ? .pass() : .fail("Back did not land on Home: \(signature().text)")
            }
        }
    }

    private func openHiring() -> Bool {
        guard openCompany("Caf"), tapID("company-tab-team") else { return false }
        return tapID("team-hire-workers", wait: 4) && has("back-button", wait: 3)
    }

    private func pickFirstRole() -> Bool {
        guard let head = find(wait: 3, { $0.label.localizedCaseInsensitiveCompare("Which role") == .orderedSame }) else { return false }
        return tapWhere(wait: 1) { $0.type == .button && $0.frame.minY > head.frame.maxY && $0.frame.minY < head.frame.maxY + 160 && !$0.label.isEmpty }
    }

    func advanceDays(_ days: Int, until: () -> Bool = { false }) -> Int {
        var played = 0
        while played < days {
            guard goTab("Home"), tapID("next-day", wait: 3) else { break }
            played += 1
            var n = 0
            while n < 8 && popupUp(n == 0 ? 6 : 2) { closePopup(prefer: ["report-continue", "alarm-choice-0", "moment-continue", "alert-continue"]); n += 1 }
            if until() { break }
        }
        return played
    }

    func testT11_TeamHiring() {
        step("team: hiring screen opens and Back returns to Team") {
            guard openHiring() else { return .skip("no company / Team section / Hire button") }
            let h: R = health("hire workers")
            guard tapBack() else { return .fail("no Back on the hiring screen") }
            return isSelected("company-tab-team") ? h : .fail("Back did not return to the Team section: \(signature().text)")
        }
        step("hire: the Post the ad button is in view without scrolling") {
            guard openHiring() else { return .skip("hiring screen not reachable") }
            return primaryInView("hire-post-ad")
        }
        step("hire: 'How to look' Agency segment switches the action to Engage the agency") {
            guard openHiring() else { return .skip("hiring screen not reachable") }
            guard tapID("segment-Agency", wait: 3) || tapLabel("Agency") else { return .skip("no Agency segment") }
            let ok: Bool = has("hire-engage-agency", wait: 2) || has("hire-engage-agency-blocked")
            _ = tapID("segment-Job ad") || tapLabel("Job ad")
            return ok ? .pass() : .fail("no hire-engage-agency after choosing Agency: " + tabState())
        }
        roundTrip("hire: Post the ad -> confirm, Cancel keeps the hiring screen", closeWith: ["confirm-cancel"], prepare: { openHiring() && pickFirstRole() }) { tapEnabled("hire-post-ad") }
        roundTrip("hire: Post the ad -> confirm, Post keeps the hiring screen (its outcome popup is closed)", closeWith: ["confirm-go"], strictText: false, prepare: { openHiring() && pickFirstRole() }) { tapEnabled("hire-post-ad") }
        step("hire: an applicant arrives within a few days of the ad") {
            if openHiring() && has("hire-talk-terms", wait: 2) { return .pass("already waiting") }
            let played: Int = advanceDays(4) { openHiring() && has("hire-talk-terms", wait: 2) }
            return (openHiring() && has("hire-talk-terms", wait: 2)) ? .pass("after \(played) day(s)") : .waiting("no applicant after \(played) day(s)")
        }
        step("hire: terms page -> 'Offer the going rate' in view -> Next -> Back -> walk away") {
            guard openHiring(), tapID("hire-talk-terms", wait: 4) else { return .waiting("no applicant waiting") }
            guard has("hire-quick-offer", wait: 4) else { return .fail("terms page has no 'Offer the going rate'") }
            var problems: [String] = []
            if case .fail(let m) = primaryInView("hire-quick-offer") { problems.append(m) }
            if case .fail(let m) = health("hire terms page", clip: false) { problems.append(m) }
            guard tapID("hire-next") else { return .fail("terms page has no Next (Change the offer)") }
            guard has("hire-make-offer", wait: 4) || has("hire-make-offer-blocked") else { return .fail("page 2 has no 'Make the offer'") }
            if case .fail(let m) = primaryInView("hire-make-offer") { problems.append("page 2: " + m) }
            guard tapID("hire-back") else { return .fail("page 2 has no Back") }
            guard has("hire-quick-offer", wait: 4) else { return .fail("Back did not return to page 1 (\(signature().text))") }
            _ = tapID("hire-walk-away")
            return problems.isEmpty ? .pass() : .fail(problems.joined(separator: "; "))
        }
        roundTrip("hire: Offer the going rate -> confirm, Cancel keeps the terms page", closeWith: ["confirm-cancel"], prepare: { openHiring() && tapID("hire-talk-terms", wait: 4) }) { tapEnabled("hire-quick-offer") }
        step("hire: Offer the going rate -> confirm -> the result shows and Done returns") {
            guard openHiring(), tapID("hire-talk-terms", wait: 4) else { return .waiting("no applicant waiting") }
            guard tapEnabled("hire-quick-offer") else { return .fail("no 'Offer the going rate'") }
            if popupUp(2) { closePopup(prefer: ["confirm-go"]) }
            _ = waitPopupGone(3)
            var n = 0
            while n < 2 && popupUp(1) { closePopup(); n += 1 }
            let raw: [String] = rawProblems("hire result")
            if has("hire-done", wait: 4) {
                _ = tapID("hire-done")
                return raw.isEmpty ? .pass("answer page, then Done -> \(signature().text)") : .fail(raw.joined(separator: "; "))
            }
            return raw.isEmpty ? .pass("no result page: \(signature().text)") : .fail(raw.joined(separator: "; "))
        }
        step("team: a worker profile opens from the roster and Back returns to Team") {
            guard openCompany("Caf"), tapID("company-tab-team") else { return .skip("no company / Team section") }
            guard let group = bringIn({ $0.type == .button && ($0.label.contains(" people") || $0.label.contains(" person")) && !$0.label.hasPrefix("Staff") }, wait: 4) else { return .skip("no role group in the roster") }
            touch(group)
            guard tapWhere(wait: 2, { $0.type == .button && $0.frame.minY >= group.frame.maxY - 2 && $0.frame.minY < group.frame.maxY + 90 && !$0.label.contains(" people") }) else { return .fail("the role group did not list anyone") }
            guard has("back-button", wait: 3) else { return .fail("the profile did not open as a page: \(signature().text)") }
            let h: R = health("worker profile")
            guard tapBack() else { return .fail("no Back on the profile") }
            return isSelected("company-tab-team") ? h : .fail("Back did not return to the Team section: \(signature().text)")
        }
        roundTrip("team: Perks popup closes and keeps Team", prepare: { openCompany("Caf") && tapID("company-tab-team") }) { tapLabel("Perks") }
        step("team: Goals page opens and Back returns") {
            guard openCompany("Caf"), tapID("company-tab-team") else { return .skip("no company / Team section") }
            guard tapLabel("Goals") else { return .skip("no Goals row") }
            let h: R = health("team goals")
            _ = tapBack()
            return isSelected("company-tab-team") ? h : .fail("Back did not return to Team: \(signature().text)")
        }
    }

    private func openSuppliers() -> Bool {
        guard openCompany("Caf"), tapID("company-tab-overview") else { return false }
        return tapLabel("Suppliers") && has("back-button", wait: 3)
    }

    func testT12_ManageAndSuppliers() {
        roundTrip("manage: Stock sheet closes and keeps Manage", prepare: { openCompany("Caf") && tapID("company-tab-overview") }) { tapText("Stock") }
        step("manage: Suppliers page opens, health, Back returns to Manage") {
            guard openSuppliers() else { return .skip("no Suppliers row (the company buys nothing)") }
            let h: R = health("suppliers page")
            guard tapBack() else { return .fail("no Back on Suppliers") }
            return isSelected("company-tab-overview") ? h : .fail("Back did not return to Manage: \(signature().text)")
        }
        step("suppliers: every line lists its supplier and a line opens the supplier page") {
            guard openSuppliers() else { return .skip("Suppliers not reachable") }
            let rows: [String] = ids(prefix: "supplier-row-", wait: 4)
            guard let first = rows.first else { return .fail("the Suppliers page lists no supplier-row-*") }
            guard tapID(first) else { return .fail("cannot tap \(first)") }
            guard has("supplier-profile", wait: 4) else { return .fail("a line did not open the supplier page: \(signature().text)") }
            let h: R = health("supplier page")
            guard tapBack() else { return .fail("no Back on the supplier page") }
            return has(first, wait: 3) ? h : .fail("Back did not return to Suppliers: \(signature().text)")
        }
        step("suppliers: the contract supplier shows Hold to end and the pending offer shows its status") {
            guard openSuppliers() else { return .skip("Suppliers not reachable") }
            var contract = false
            var pending = false
            for id in ids(prefix: "supplier-row-", wait: 4).prefix(8) {
                guard tapID(id), has("supplier-profile", wait: 4) else { continue }
                if has("supplier-end", wait: 1) { contract = true }
                if allTexts().contains(where: { (t: (text: String, id: String)) -> Bool in t.id.isEmpty && t.text.localizedCaseInsensitiveContains("offer") && !t.text.localizedCaseInsensitiveContains("make an offer") }) { pending = true }
                _ = tapBack()
            }
            if !contract { return .fail("no line has a supplier contract") }
            return pending ? .pass() : .fail("no line shows a pending offer")
        }
        step("suppliers: Find a supplier -> pick one -> Send weekly offer shows Offer sent") {
            guard openSuppliers() else { return .skip("Suppliers not reachable") }
            return sendWeeklyOffer()
        }
        step("manage: Premises page opens and Back returns to Manage") {
            guard openCompany("Caf"), tapID("company-tab-overview") else { return .skip("no Manage section") }
            guard tapLabel("Premises", wait: 3) else { return .skip("no Premises row") }
            if popupUp(1) { closePopup(); return waitPopupGone(3) ? .pass("a popup") : .fail("its popup did not close") }
            let h: R = health("premises")
            guard tapBack() else { return .fail("no Back on Premises") }
            return isSelected("company-tab-overview") ? h : .fail("Back did not return to Manage: \(signature().text)")
        }
    }

    private func readout() -> String {
        allTexts().map { $0.text }.filter { (t: String) -> Bool in t.rangeOfCharacter(from: .decimalDigits) != nil }.sorted().joined(separator: "|")
    }

    private func openFirstItem() -> Bool {
        guard let add = bringIn({ $0.id == "sales-add-item" }, wait: 4) else { return false }
        let head: CGFloat = find({ $0.type == .staticText && ($0.label == "Items" || $0.label == "ITEMS") })?.frame.maxY ?? (add.frame.minY - 400)
        return tapWhere(wait: 1) { $0.type == .button && $0.frame.minY > head && $0.frame.maxY < add.frame.minY && !$0.label.isEmpty } && popupUp(3)
    }

    func testT13_SalesItemAndMarketing() {
        var onSales = false
        step("sales: section lists items") {
            guard openCompany("Caf"), tapID("company-tab-sales") else { return .skip("no company / Sales section") }
            onSales = true
            return health("sales list")
        }
        step("sales: item popup opens with the price slider in view") {
            guard onSales, openCompany("Caf"), tapID("company-tab-sales") else { return .skip("Sales not reachable") }
            guard openFirstItem() else { return .fail("no item row opens a popup: " + tabState()) }
            let r: R = primaryInView("sales-item-price")
            let h: R = health("sales item", clip: true)
            closePopup(); _ = waitPopupGone(3)
            if case .fail(let m) = r { return .fail(m) }
            return h
        }
        step("sales: dragging the price slider changes the price, closing returns to Sales") {
            guard onSales, openCompany("Caf"), tapID("company-tab-sales") else { return .skip("Sales not reachable") }
            let sales: TourSig = signature()
            guard openFirstItem(), let sl = hit("sales-item-price", wait: 3) else { return .fail("no item popup with a price slider") }
            let before: String = readout()
            let o: XCUICoordinate = app.coordinate(withNormalizedOffset: .zero)
            let y: CGFloat = sl.frame.midY
            o.withOffset(CGVector(dx: sl.frame.minX + sl.frame.width * 0.45, dy: y)).press(forDuration: 0.2, thenDragTo: o.withOffset(CGVector(dx: sl.frame.minX + sl.frame.width * 0.7, dy: y)))
            pause(1)
            let moved: Bool = readout() != before
            var problems: [String] = []
            if !moved { problems.append("the price readout did not change when the slider was dragged") }
            if popupUp() { problems.append("the price change raised a popup"); closePopup() }
            if let sl2 = hit("sales-item-price") {
                o.withOffset(CGVector(dx: sl2.frame.minX + sl2.frame.width * 0.7, dy: sl2.frame.midY)).press(forDuration: 0.2, thenDragTo: o.withOffset(CGVector(dx: sl2.frame.minX + sl2.frame.width * 0.45, dy: sl2.frame.midY)))
                pause(0.8)
            }
            closePopup(); if !waitPopupGone(3) { problems.append("the item popup did not close") }
            let after: TourSig = signature()
            if !sales.same(after, strictText: false) { problems.append("Closing changed the screen: \(sales.text) -> \(after.text)") }
            return problems.isEmpty ? .pass("") : .fail(problems.prefix(3).joined(separator: "; "))
        }
        step("sales: typing a price in the price field sets it") {
            guard onSales, openCompany("Caf"), tapID("company-tab-sales"), openFirstItem() else { return .skip("no item popup") }
            guard let f = bringIn({ $0.id == "item-price-field" && $0.type == .textField }, wait: 3) else { return .skip("no typed-price field") }
            let before: String = readout()
            touch(f)
            guard let field = find(wait: 2, { $0.id == "item-price-field" && $0.type == .textField }) else { closePopup(); return .fail("the field is not editable") }
            let old: String = field.value
            let num: Double = Double(old.filter { "0123456789.".contains($0) }) ?? 0
            guard num > 0 else { closePopup(); return .skip("the field shows no price to start from ('\(old)')") }
            app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: max(old.count, 8)) + (num * 1.05).formatted(.number.precision(.fractionLength(2)).grouping(.never)))
            pause(0.4)
            if !tapID("item-price-set", wait: 1) { app.typeText("\n") }
            pause(1)
            let changed: Bool = readout() != before
            closePopup(); _ = waitPopupGone(3)
            return changed ? .pass() : .fail("typing a price and return did not change the item popup")
        }
        roundTrip("sales: Marketing popup closes and keeps Sales", prepare: { openCompany("Caf") && tapID("company-tab-sales") }) { tapLabel("Marketing") }
        step("marketing: switching a channel on shows its effect, switching it off again") {
            guard openCompany("Caf"), tapID("company-tab-sales"), tapLabel("Marketing", wait: 3), popupUp(2) else { return .skip("Marketing not reachable") }
            guard let sw = bringIn({ $0.type == .button && $0.value == "Off" && $0.enabled }, wait: 2) else { closePopup(); return .skip("no channel that can be switched on") }
            let before: String = readout()
            touch(sw)
            pause(1)
            let on: Bool = find({ $0.type == .button && $0.value == "On" }) != nil
            let changed: Bool = readout() != before
            if let back = find({ $0.type == .button && $0.value == "On" }) { touch(back); pause(0.8) }
            let raw: [String] = rawProblems("marketing")
            closePopup(); _ = waitPopupGone(3)
            if !on { return .fail("the switch did not turn on (blocked without a reason?)") }
            if !changed { return .fail("turning a channel on changed no figure in the popup") }
            return raw.isEmpty ? .pass() : .fail(raw.joined(separator: "; "))
        }
        step("sales: Add item opens and closes back to Sales") {
            guard openCompany("Caf"), tapID("company-tab-sales") else { return .skip("no company / Sales section") }
            let before: TourSig = signature()
            guard tapID("sales-add-item") else { return .skip("no Add item button") }
            if popupUp(2) { let raw = rawProblems("add item"); closePopup(); _ = waitPopupGone(3); return before.same(signature(), strictText: false) ? (raw.isEmpty ? .pass("popup") : .fail(raw.joined(separator: "; "))) : .fail("closing changed the screen: \(signature().text)") }
            let h: R = health("sales add item")
            _ = tapBack()
            return before.same(signature(), strictText: false) ? h : .fail("Back did not return to Sales: \(signature().text)")
        }
    }

    func testT14_CompanyPopups() {
        roundTrip("home: 'About' info popup closes and keeps Home", prepare: { goTab("Home") }) { tapLabel("About ") }
        roundTrip("company overview: an 'About' info popup closes and keeps the page", prepare: { openCompany("Caf") }) { tapLabel("About ") }
        roundTrip("company stats: an 'About' info popup closes and keeps the page", prepare: { openCompany("Gym") && tapID("company-tab-overview") }) { tapLabel("About ") }
    }
}
