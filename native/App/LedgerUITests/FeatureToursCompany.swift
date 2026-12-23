import XCTest

extension FeatureToursTests {

    private var sections: [String] { ["dashboard", "team", "manage", "sales", "results"] }

    func testT10b_Suppliers() {
        var opened = false
        step("suppliers: open the cafe Manage tab") {
            guard openCompany("Caf") else { return .skip("no Cafe on Home") }
            opened = true
            return tapID("company-tab-manage") ? .pass() : .fail("no company-tab-manage button")
        }
        step("suppliers: the Suppliers card opens the page or says why it is locked") {
            guard opened else { return .skip("company not opened") }
            guard tapID("manage-suppliers", wait: 3, search: true) else { return .fail("no Suppliers card on Manage") }
            pause(1)
            guard has("empty-supply", wait: 3) || find(wait: 2, { (h: Hit) -> Bool in h.id.hasPrefix("suppliers-choose-") }) != nil else { return .fail("the Suppliers page did not open") }
            return health("suppliers page")
        }
        step("suppliers: a need opens the full-screen supplier list") {
            guard opened else { return .skip("company not opened") }
            guard let choose = find(wait: 3, { (h: Hit) -> Bool in h.id.hasPrefix("suppliers-choose-") }) ?? scrollToFind({ (h: Hit) -> Bool in h.id.hasPrefix("suppliers-choose-") }) else { return .fail("no need row on the Suppliers page") }
            _ = tapCenter(choose)
            guard has("suppliers-list", wait: 4) else { return .fail("the supplier list did not open") }
            return health("suppliers list")
        }
        step("suppliers: a row opens the profile") {
            guard opened else { return .skip("company not opened") }
            guard tapPrefix("supplier-row-", wait: 4) else { return .fail("no supplier row in the list") }
            guard has("supplier-profile", wait: 4), has("supplier-sign", wait: 2) else { return .fail("the profile or its Sign contract button is missing") }
            return health("supplier profile")
        }
        step("suppliers: signing makes it the supplier") {
            guard opened else { return .skip("company not opened") }
            guard tapID("supplier-sign", wait: 3) else { return .fail("no Sign contract button") }
            pause(1.5)
            guard has("supplier-profile", wait: 1) == false else { return .fail("the profile stayed open after signing") }
            guard find(wait: 3, { (h: Hit) -> Bool in h.id.hasPrefix("supplier-cancel-") }) != nil else { return .fail("no Cancel contract on the signed supplier") }
            return health("supplier signed")
        }
    }

    func testT10_CompanySections() {
        for (part, label) in [("Caf", "Cafe"), ("Gym", "Gym")] {
            var opened = false
            step("company \(label): opens on Dashboard") {
                guard openCompany(part) else { return .skip("no \(label) on Home") }
                opened = true
                return isSelected("company-tab-dashboard") ? .pass(signature().text) : .fail("Dashboard is not the selected section on open")
            }
            for sec in sections {
                step("company \(label): section \(sec) switches in place") {
                    guard opened else { return .skip("company not opened") }
                    guard tapID("company-tab-\(sec)") else { return .fail("no company-tab-\(sec) button") }
                    return isSelected("company-tab-\(sec)") ? .pass() : .fail("tapped but the section is not selected")
                }
                step("company \(label): section \(sec) health") { opened ? health("company \(label) \(sec)") : .skip("company not opened") }
            }
            for p in ["sales", "customers"] {
                step("company \(label): Sales part \(p)") {
                    guard opened else { return .skip("company not opened") }
                    guard tapID("company-tab-sales") else { return .fail("no company-tab-sales button") }
                    guard tapID("sales-part-\(p)") else { return .fail("no sales-part-\(p) segment") }
                    guard isSelected("company-tab-sales") else { return .fail("the \(p) part left the Sales section") }
                    return health("company \(label) sales \(p)")
                }
            }
            step("company \(label): Results shows sales and estimated profit") {
                guard opened else { return .skip("company not opened") }
                guard tapID("company-tab-results") else { return .fail("no company-tab-results button") }
                guard bringIn({ (h: Hit) -> Bool in h.id == "business-results-week" }, wait: 4, search: true) != nil else { return .fail("no business-results-week row on Results") }
                return .pass()
            }
            if label == "Cafe" {
                step("sheets: the Perks sheet closes with the X") {
                    guard opened else { return .skip("company not opened") }
                    guard tapID("company-tab-team") else { return .fail("no company-tab-team button") }
                    guard tapID("team-perks", wait: 3, search: true) else { return .fail("no Perks row on Team") }
                    guard has("popup-card", wait: 4) else { return .fail("the Perks sheet did not open") }
                    guard tapID("popup-close", wait: 2) else { return .fail("no X on the Perks sheet") }
                    return waitPopupGone(3) ? .pass() : .fail("the Perks sheet stays open after the X")
                }
                step("sheets: the Perks sheet closes with a swipe down") {
                    guard opened else { return .skip("company not opened") }
                    guard tapID("team-perks", wait: 3, search: true) else { return .fail("no Perks row on Team") }
                    guard let card = hit("popup-card", wait: 4) else { return .fail("the Perks sheet did not open") }
                    swipeSheetDown(card)
                    return waitPopupGone(3) ? .pass() : .fail("the Perks sheet stays open after a swipe down")
                }
                step("sheets: the Perks sheet closes with a tap outside") {
                    guard opened else { return .skip("company not opened") }
                    guard tapID("team-perks", wait: 3, search: true) else { return .fail("no Perks row on Team") }
                    guard let card = hit("popup-card", wait: 4) else { return .fail("the Perks sheet did not open") }
                    screenPoint(win().midX, max(win().minY + 60, card.frame.minY / 2)).tap()
                    return waitPopupGone(3) ? .pass() : .fail("the Perks sheet stays open after a tap outside")
                }
                do {
                    step("sheets: the manager and prices sheets close when present") {
                        var closed: [String] = []
                        if tapID("company-tab-team"), let row = hit("mgmt-row-m", wait: 2) {
                            _ = tapCenter(row)
                            guard has("popup-card", wait: 4) else { return .fail("the manager sheet did not open") }
                            guard tapID("popup-close", wait: 2), waitPopupGone(3) else { return .fail("the manager sheet stays open after the X") }
                            closed.append("manager")
                        }
                        if tapID("company-tab-manage"), let prices = hit("manage-prices", wait: 2) {
                            _ = tapCenter(prices)
                            guard let card = hit("popup-card", wait: 4) else { return .fail("the prices sheet did not open") }
                            swipeSheetDown(card)
                            guard waitPopupGone(3) else { return .fail("the prices sheet stays open after a swipe down") }
                            closed.append("prices")
                        }
                        return .pass(closed.isEmpty ? "neither sheet exists on this company" : closed.joined(separator: ","))
                    }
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

    func swipeSheetDown(_ card: Hit) {
        let from: XCUICoordinate = screenPoint(card.frame.midX, card.frame.minY + 30)
        let to: XCUICoordinate = screenPoint(card.frame.midX, min(win().maxY - 2, card.frame.minY + 520))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .fast, thenHoldForDuration: 0)
    }

    private func openHiring() -> Bool {
        guard openCompany("Caf"), tapID("company-tab-team") else { return false }
        return tapID("team-hire-workers", wait: 4) && has("back-button", wait: 3)
    }

    private func answerCard(_ title: String) -> (Hit) -> Bool {
        { (h: Hit) -> Bool in h.type == .button && h.id.hasPrefix("chat-answer-") && h.label.hasPrefix(title) }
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
        step("hire: Post the ad posts or asks first, and the hiring screen stays") {
            guard openHiring(), pickFirstRole() else { return .skip("hiring screen not reachable") }
            guard tapEnabled("hire-post-ad") else { return .fail("Post the ad is not tappable after picking a role") }
            var n = 0
            while n < 3 && popupUp(2) { closePopup(prefer: ["confirm-go"]); n += 1 }
            return has("back-button", wait: 3) && onScreenText("Hire") ? .pass(n > 0 ? "asked first" : "posted at once") : .fail("posting left the hiring screen: \(signature().text)")
        }
        step("hire: an applicant arrives within a few days of the ad") {
            if openHiring() && has("hire-talk-terms", wait: 2) { return .pass("already waiting") }
            let played: Int = advanceDays(4) { openHiring() && has("hire-talk-terms", wait: 2) }
            return (openHiring() && has("hire-talk-terms", wait: 2)) ? .pass("after \(played) day(s)") : .waiting("no applicant after \(played) day(s)")
        }
        step("hire: the talk offers the going rate, Change the terms and Walk away, and the terms go there and back") {
            guard openHiring(), tapID("hire-talk-terms", wait: 4) else { return .waiting("no applicant waiting") }
            guard find(wait: 12, { $0.id.hasPrefix("chat-answer-") }) != nil else { return .fail("the talk showed no answers: \(signature().text)") }
            var problems: [String] = []
            if bringIn(answerCard("The going rate"), wait: 4) != nil {
                for title in ["Below the rate", "Above the rate", "Walk away"] where bringIn(answerCard(title), wait: 2) == nil { problems.append("no '\(title)' answer") }
                if case .fail(let m) = health("hire talk", clip: false) { problems.append(m) }
                return problems.isEmpty ? .pass("set terms: three wage tiers") : .fail(problems.joined(separator: "; "))
            }
            for title in ["Offer the going rate", "Change the terms", "Walk away"] where bringIn(answerCard(title), wait: 4) == nil { problems.append("no '\(title)' answer") }
            if case .fail(let m) = health("hire talk", clip: false) { problems.append(m) }
            guard tapWhere(wait: 3, answerCard("Change the terms")) else { return .fail("the talk has no Change the terms: " + problems.joined(separator: "; ")) }
            guard let back = answerInPane(answerCard("Back to the offer"), wait: 4), touch(back) else { return .fail("the terms list has no Back to the offer") }
            guard bringIn(answerCard("Offer the going rate"), wait: 4) != nil else { return .fail("Back to the offer did not return to the offer (\(signature().text))") }
            return problems.isEmpty ? .pass() : .fail(problems.joined(separator: "; "))
        }
        step("hire: Offer the going rate with a tap and the talk answers") {
            guard openHiring(), tapID("hire-talk-terms", wait: 4) else { return .waiting("no applicant waiting") }
            guard tapWhere(wait: 4, answerCard("Offer the going rate")) || tapWhere(wait: 2, answerCard("The going rate")) else { return .fail("no going-rate answer") }
            if find(wait: 1, { $0.id.hasPrefix("chat-hold-") }) != nil { return .fail("the answer still asks for a hold") }
            var n = 0
            while n < 2 && popupUp(1) { closePopup(); n += 1 }
            let raw: [String] = rawProblems("hire result")
            return raw.isEmpty ? .pass(signature().text) : .fail(raw.joined(separator: "; "))
        }
        step("team: a worker profile opens from the roster and closing it returns to Team") {
            guard openCompany("Caf"), tapID("company-tab-team") else { return .skip("no company / Team section") }
            let groupTile: (Hit) -> Bool = { $0.type == .button && $0.id.hasPrefix("team-group-") }
            let workerTile: (Hit) -> Bool = { $0.type == .button && $0.id.hasPrefix("team-worker-") }
            let shownGroup: Hit? = find(wait: 4) { groupTile($0) || workerTile($0) }.flatMap { groupTile($0) ? $0 : nil }
            if let group = shownGroup ?? (find(workerTile) == nil ? bringIn(groupTile, wait: 1, search: true) : nil) {
                touch(group)
                guard tapWhere(wait: 2, { workerTile($0) && $0.frame.minY >= group.frame.maxY - 2 }) else { return .fail("the role group did not list anyone") }
            } else {
                guard let worker = bringIn(workerTile, wait: 1, search: true) else { return .fail("the roster shows no role group and no worker: \(signature().text)") }
                touch(worker)
            }
            guard popupUp(3) else { return .fail("the worker profile did not open: \(signature().text)") }
            let h: R = health("worker profile")
            closePopup()
            guard waitPopupGone(3) else { return .fail("the worker profile did not close with its button") }
            return isSelected("company-tab-team") ? h : .fail("closing the profile did not return to the Team section: \(signature().text)")
        }
        roundTrip("team: Perks popup closes and keeps Team", prepare: { openCompany("Caf") && tapID("company-tab-team") }) { tapLabel("Perks") }
    }

    private func openManage() -> Bool { openCompany("Caf") && tapID("company-tab-manage") }

    func testT13_SettingsCloseAndLocks() {
        step("company: Settings opens from the header and Back keeps the section") {
            guard openCompany("Caf"), tapID("company-tab-team") else { return .skip("no company / Team section") }
            guard tapID("company-settings", wait: 3) else { return .fail("no company-settings button in the header") }
            guard find(wait: 4, { ["settings-close", "settings-closed", "settings-wind-up"] .contains($0.id) }) != nil else {
                return .fail("the settings page did not open: \(signature().text)")
            }
            let h: R = health("company settings")
            guard tapBack() else { return .fail("no Back on Settings") }
            return isSelected("company-tab-team") ? h : .fail("Back did not return to Team: \(signature().text)")
        }
        step("company: Results does not hide the settings") {
            guard openCompany("Caf"), tapID("company-tab-results") else { return .skip("no company / Results section") }
            return has("results-settings", wait: 2) ? .fail("a settings strip is still inside Results") : .pass()
        }
        step("manage: no close button on Manage") {
            guard openManage() else { return .skip("no company / Manage section") }
            return has("company-close", wait: 2) ? .fail("Close company is still at the foot of Manage") : .pass()
        }
        step("settings: Close down for good asks for a hold and Cancel keeps the company") {
            guard openCompany("Caf"), tapID("company-settings", wait: 3) else { return .skip("no company settings") }
            guard bringIn({ $0.id == "company-close" }, wait: 4) != nil, tapID("company-close") else { return .fail("no Close down for good in Settings: \(signature().text)") }
            guard has("company-close-hold", wait: 3) else { return .fail("closing did not ask for a hold") }
            guard tapID("confirm-cancel", wait: 2) else { return .fail("no Cancel on the close sheet") }
            return has("company-close-hold", wait: 1) ? .fail("the close sheet stayed up after Cancel") : .pass()
        }
        step("manage: cards do not overlap") {
            guard openManage() else { return .skip("no company / Manage section") }
            let cards: [Hit] = hits().filter { $0.id.hasPrefix("manage-") && $0.type == .button }
            for (i, a) in cards.enumerated() {
                for b in cards.dropFirst(i + 1) where a.frame.insetBy(dx: 1, dy: 1).intersects(b.frame.insetBy(dx: 1, dy: 1)) {
                    return .fail("\(a.id) overlaps \(b.id)")
                }
            }
            return cards.count >= 2 ? .pass("\(cards.count) cards") : .skip("fewer than two cards")
        }
    }

    private func readout() -> String {
        allTexts().map { $0.text }.filter { (t: String) -> Bool in t.rangeOfCharacter(from: .decimalDigits) != nil }.sorted().joined(separator: "|")
    }

    private func openFirstItem() -> Bool {
        let open: () -> Bool = { self.tapWhere(wait: 4, search: true) { $0.type == .button && $0.id.hasPrefix("sales-item-") && $0.id != "sales-item-price" } && self.popupUp(3) }
        if open() { return true }
        guard tapWhere(wait: 3, search: true, { ($0.type == .switch || $0.type == .button) && $0.id.hasPrefix("offer-item-") }) else { return false }
        pause(1)
        return open()
    }

    private func productRequirementSteps() {
        step("products: the dashboard lists top sellers") {
            guard openCompany("Caf") else { return .skip("no company") }
            guard bringIn({ $0.id == "company-products-all" }, wait: 4, search: true) != nil else { return .fail("no top sellers list on the business page") }
            attachSettledScreen("top sellers")
            return health("top sellers")
        }
        step("products: the Sales list shows the core product on and the rest off") {
            guard openCompany("Caf"), tapID("company-tab-sales") else { return .skip("Sales not reachable") }
            let on: Int = hits().filter { (h: Hit) -> Bool in h.id.hasPrefix("offer-item-") && h.value == "On" }.count
            attachSettledScreen("product list")
            return on >= 1 ? health("product list") : .fail("no product is on")
        }
        step("products: switching on a product without its equipment or staff is blocked with a reason") {
            guard openCompany("Caf"), tapID("company-tab-sales") else { return .skip("Sales not reachable") }
            guard let sw = bringIn({ ($0.type == .switch || $0.type == .button) && $0.id.hasPrefix("offer-item-") && $0.value == "Off" }, wait: 4) else { return .skip("no product that is off") }
            touch(sw)
            pause(1)
            attachSettledScreen("blocked product")
            let reason: Bool = allTexts().contains { (t: (text: String, id: String)) -> Bool in t.text.hasPrefix("Needs ") || t.text.contains("Hire one more") }
            return reason ? .pass() : .fail("no reason shown after switching on a product that needs more: " + signature().text)
        }
    }

    func testT13_SalesItemAndMarketing() {
        var onSales = false
        step("sales: section lists items") {
            guard openCompany("Caf"), tapID("company-tab-sales") else { return .skip("no company / Sales section") }
            onSales = true
            return health("sales list")
        }
        step("sales: one list holds every product with its switch, switching changes the row") {
            guard onSales, openCompany("Caf"), tapID("company-tab-sales") else { return .skip("Sales not reachable") }
            guard let sw = bringIn({ ($0.type == .switch || $0.type == .button) && $0.id.hasPrefix("offer-item-") }, wait: 4) else { return .fail("no switch on the sales list: " + tabState()) }
            let before: String = sw.value
            touch(sw)
            pause(1)
            let after: String = find(wait: 2, { $0.id == sw.id })?.value ?? before
            if before != after, let again = find(wait: 2, { $0.id == sw.id }) { touch(again); pause(1) }
            if before == after {
                guard before == "On", onScreenText("Keep at least one item on sale") else { return .fail("the switch did not change: \(before)") }
                return .pass("the last product stays on, with the reason")
            }
            return health("sales switch")
        }
        step("sales: item popup opens with the price slider in view") {
            guard onSales, openCompany("Caf"), tapID("company-tab-sales") else { return .skip("Sales not reachable") }
            guard openFirstItem() else { return .fail("no item row opens a popup: " + tabState()) }
            let r: R = primaryInView("item-price-bar")
            let h: R = health("sales item", clip: true)
            closePopup(prefer: ["item-price-done"]); _ = waitPopupGone(3)
            if case .fail(let m) = r { return .fail(m) }
            return h
        }
        step("sales: dragging the price slider changes the price, closing returns to Sales") {
            guard onSales, openCompany("Caf"), tapID("company-tab-sales") else { return .skip("Sales not reachable") }
            let sales: TourSig = signature()
            guard openFirstItem(), let sl = hit("item-price-bar", wait: 3) else { return .fail("no item popup with a price slider") }
            let before: String = readout()
            let o: XCUICoordinate = app.coordinate(withNormalizedOffset: .zero)
            let y: CGFloat = sl.frame.midY
            o.withOffset(CGVector(dx: sl.frame.minX + sl.frame.width * 0.45, dy: y)).press(forDuration: 0.2, thenDragTo: o.withOffset(CGVector(dx: sl.frame.minX + sl.frame.width * 0.7, dy: y)))
            pause(1)
            let moved: Bool = readout() != before
            var problems: [String] = []
            if !moved { problems.append("the price readout did not change when the slider was dragged") }
            if hits().filter({ (h: Hit) -> Bool in h.id == "popup-card" }).count > 1 || (popupUp() && !has("item-price-bar")) { problems.append("the price change raised a popup"); closePopup(prefer: ["item-price-done"]) }
            if let sl2 = hit("item-price-bar") {
                o.withOffset(CGVector(dx: sl2.frame.minX + sl2.frame.width * 0.7, dy: sl2.frame.midY)).press(forDuration: 0.2, thenDragTo: o.withOffset(CGVector(dx: sl2.frame.minX + sl2.frame.width * 0.45, dy: sl2.frame.midY)))
                pause(0.8)
            }
            closePopup(prefer: ["item-price-done"]); if !waitPopupGone(3) { problems.append("the item popup did not close") }
            let after: TourSig = signature()
            if !sales.same(after, strictText: false) { problems.append("Closing changed the screen: \(sales.text) -> \(after.text)") }
            return problems.isEmpty ? .pass("") : .fail(problems.prefix(3).joined(separator: "; "))
        }
        step("sales: typing a price in the price field sets it") {
            guard onSales, openCompany("Caf"), tapID("company-tab-sales"), openFirstItem() else { return .skip("no item popup") }
            if !has("item-price-field", wait: 1) { _ = tapID("sales-item-price", wait: 2) }
            guard let f = bringIn({ $0.id == "item-price-field" && $0.type == .textField }, wait: 3) else { return .skip("no typed-price field") }
            let before: String = readout()
            touch(f)
            guard let field = find(wait: 2, { $0.id == "item-price-field" && $0.type == .textField }) else { closePopup(prefer: ["item-price-done"]); return .fail("the field is not editable") }
            let old: String = field.value
            let num: Double = Double(old.filter { "0123456789.".contains($0) }) ?? 0
            guard num > 0 else { closePopup(prefer: ["item-price-done"]); return .skip("the field shows no price to start from ('\(old)')") }
            app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: max(old.count, 8)) + (num * 1.05).formatted(.number.precision(.fractionLength(2)).grouping(.never)))
            pause(0.4)
            if !tapID("item-price-set", wait: 1) { app.typeText("\n") }
            pause(1)
            let changed: Bool = readout() != before
            closePopup(prefer: ["item-price-done"]); _ = waitPopupGone(3)
            return changed ? .pass() : .fail("typing a price and return did not change the item popup")
        }
        roundTrip("sales: Marketing popup closes and keeps Sales", prepare: { openCompany("Caf") && tapID("company-tab-sales") }) { tapID("sales-marketing", search: true) }
        step("marketing: switching a channel on shows its effect, switching it off again") {
            guard openCompany("Caf"), tapID("company-tab-sales"), tapID("sales-marketing", search: true), popupUp(2) else { return .skip("Marketing not reachable") }
            let toggle: (Hit) -> Bool = { (h: Hit) -> Bool in h.type == .switch || h.type == .button }
            guard let sw = bringIn({ toggle($0) && $0.value == "Off" && $0.enabled }, wait: 2, search: true) else { closePopup(); return .fail("Marketing shows no channel that can be switched on: \(signature().text)") }
            let before: String = readout()
            touch(sw)
            pause(1)
            if tapWhere(wait: 2, { (h: Hit) -> Bool in h.type == .button && h.label.hasPrefix("Spend it") }) { log.note("marketing asked to confirm the spend; tapped Spend it"); pause(1) }
            let on: Bool = find(wait: 1, { toggle($0) && $0.value == "On" }) != nil
            if !on {
                log.note("marketing after tapping '\(sw.label)' at \(rectText(sw.frame)): " + hits().filter { (h: Hit) -> Bool in toggle(h) && !h.value.isEmpty }.map { (h: Hit) -> String in "'\(h.label)'=\(h.value)\(h.enabled ? "" : " disabled")" }.joined(separator: " "))
                log.note("marketing texts: " + allTexts().map { $0.text }.prefix(30).joined(separator: " | "))
            }
            let changed: Bool = readout() != before
            if let back = find({ toggle($0) && $0.value == "On" }) { touch(back); pause(0.8) }
            let raw: [String] = rawProblems("marketing")
            closePopup(); _ = waitPopupGone(3)
            if !on { return .fail("the switch did not turn on (blocked without a reason?)") }
            if !changed { return .fail("turning a channel on changed no figure in the popup") }
            return raw.isEmpty ? .pass() : .fail(raw.joined(separator: "; "))
        }
        step("sales: Add item opens and closes back to Sales") {
            guard openCompany("Caf"), tapID("company-tab-sales") else { return .skip("no company / Sales section") }
            let before: TourSig = signature()
            guard tapID("sales-add-item", search: true) else { return .skip("no Add item button") }
            if popupUp(2) { let raw = rawProblems("add item"); closePopup(); _ = waitPopupGone(3); return before.same(signature(), strictText: false) ? (raw.isEmpty ? .pass("popup") : .fail(raw.joined(separator: "; "))) : .fail("closing changed the screen: \(signature().text)") }
            let h: R = health("sales add item")
            _ = tapBack()
            return before.same(signature(), strictText: false) ? h : .fail("Back did not return to Sales: \(signature().text)")
        }
        productRequirementSteps()
    }

    func testT14_CompanyPopups() {
        roundTrip("company sales: a product's price sheet closes and keeps the factory page", prepare: { openCompany("Fact") && tapID("company-tab-sales") }) { tapPrefix("sales-item-") }
    }
}
