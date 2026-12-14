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

    private func openGroupCompany() -> Bool {
        guard openEntityTab(groupEntity(), "Overview") else { return false }
        guard tapID("group-open-company", wait: 4, search: true) else { return false }
        return find(wait: 5) { (h: Hit) -> Bool in h.id == "company-tab-dashboard" } != nil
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
            guard openGroupCompany(), tapID("company-tab-sales") else { return .skip("no company Sales") }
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
            guard openGroupCompany(), tapID("company-tab-manage"), tapID("manage-equipment", search: true) else { return .skip("no Equipment") }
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

    func testL05_AbroadOneHome() {
        step("layout: Grow has one way abroad and registration is blocked when it cannot be paid") {
            guard openEntityTab(groupEntity(), "Overview"), tapID("group-grow", wait: 4, search: true) else { return .skip("no Grow button") }
            guard has("grow-abroad", wait: 4) || bringIn({ (h: Hit) -> Bool in h.id == "grow-abroad" }, wait: 3, search: true) != nil else { return .skip("no abroad entry on Grow (locked?)") }
            attachSettledScreen("layout-grow-abroad")
            if onScreenText("weeks to open") { return .fail("Grow still lists countries with 'weeks to open'") }
            guard tapID("grow-abroad", wait: 3) else { return .fail("grow-abroad not tappable") }
            guard let row = find(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("abroad-country-") }) else { return .fail("no country list on Where to?") }
            touch(row)
            guard bringIn({ (h: Hit) -> Bool in h.id == "abroad-register" }, wait: 4, search: true) != nil else { return .fail("no register button") }
            attachSettledScreen("layout-abroad-detail")
            guard let reg = find({ (h: Hit) -> Bool in h.id == "abroad-register" }) else { return .fail("no register button") }
            if reg.label.contains("for about") { return .fail("register label still carries the cost and is cut: \(reg.label)") }
            let blocked: Bool = has("abroad-blocked")
            return blocked == !reg.enabled ? .pass(blocked ? "blocked with a reason" : "affordable and enabled") : .fail("blocked reason \(blocked) but register enabled \(reg.enabled)")
        }
    }

    func testL06_ChatLayout() {
        step("layout: chat notices span the width and the answer panel does not cover the last message") {
            guard goGroup("Overview") else { return .skip("no Group") }
            let entities: [String] = ids(prefix: "group-entity-", wait: 4)
            for id in entities where openEntityTab(id, "Boardroom") {
                guard tapWhere(wait: 3, search: true, { (h: Hit) -> Bool in h.type == .button && h.label.hasPrefix("Call the meeting") }) else { continue }
                pause(3)
                attachSettledScreen("layout-chat")
                let panel: Hit? = find(wait: 3) { (h: Hit) -> Bool in h.label == "Choose your response" }
                let lines: [Hit] = hits().filter { (h: Hit) -> Bool in h.id == "chat-system-line" }
                let narrow: [Hit] = lines.filter { (h: Hit) -> Bool in h.frame.width < win().width * 0.6 && h.label.count > 40 }
                if !narrow.isEmpty { return .fail("a long notice is only \(Int(narrow[0].frame.width)) pt wide") }
                if let panel {
                    let covered: [Hit] = hits().filter { (h: Hit) -> Bool in h.label.contains(" says: ") && h.shown.minY < panel.frame.minY && h.shown.maxY > panel.frame.minY + 2 }
                    if !covered.isEmpty { return .fail("the answer panel at \(Int(panel.frame.minY)) cuts the message ending at \(Int(covered[0].frame.maxY))") }
                }
                return .pass("\(lines.count) notices")
            }
            return .skip("no boardroom review chat")
        }
    }

    func testL07_AbroadCannotAfford() {
        step("layout: with no cash Register is disabled and says why") {
            guard openEntityTab(groupEntity(), "Overview"), tapID("group-grow", wait: 4, search: true) else { return .skip("no Grow button") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "grow-abroad" }, wait: 3, search: true) != nil, tapID("grow-abroad", wait: 3) else { return .skip("no abroad entry") }
            guard let row = find(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("abroad-country-") }) else { return .fail("no country list") }
            touch(row)
            guard let reg = bringIn({ (h: Hit) -> Bool in h.id == "abroad-register" }, wait: 4, search: true) else { return .fail("no register button") }
            attachSettledScreen("layout-abroad-poor")
            guard !reg.enabled else { return .fail("Register is enabled with no cash") }
            return has("abroad-blocked", wait: 2) ? .pass("disabled with a reason") : .fail("disabled but no reason shown")
        }
    }

    func testL08_ManagerPayTalk() {
        step("layout: the Manager pay talk has full-width notices and nothing over the answers") {
            guard goTab("Home") else { return .skip("no Home") }
            _ = find(wait: 6) { (h: Hit) -> Bool in h.id.hasPrefix("home-company-") }
            let rows: [String] = companyRows().map { (h: Hit) -> String in h.id }
            log.note("pay talk: company rows \(rows)")
            var reached = false
            for id in rows {
                var closes = 0
                while closes < 4 && popupUp(1) { closePopup(); _ = waitPopupGone(2); closes += 1 }
                _ = goTab("Home")
                guard tapWhere(wait: 1.5, search: true, { (h: Hit) -> Bool in h.id == id }) else { log.note("pay talk: \(id) not tappable"); continue }
                if !tapID("company-tab-team", wait: 4) {
                    log.note("pay talk: \(id) has no Team tab: \(signature().text)")
                    attachSettledScreen("layout-no-team-\(id)")
                }
                let hasRow: Bool = tapID("manager-row", wait: 2)
                let up: Bool = hasRow && popupUp(3)
                if up, tapID("manager-pay-talk", wait: 3, search: true) { reached = true; break }
                log.note("pay talk: \(id) row \(hasRow) sheet \(up) ids \(hits().map { (h: Hit) -> String in h.id }.filter { (i: String) -> Bool in i.hasPrefix("manager-") }.joined(separator: ","))")
                if up { attachSettledScreen("layout-manager-sheet-\(id)") }
                if popupUp(1) { closePopup(); _ = waitPopupGone(2) }
                _ = tapBack()
                _ = goTab("Home")
            }
            guard reached else { return .skip("no company with a manager and a pay talk") }
            pause(4)
            attachSettledScreen("layout-pay-talk")
            let lines: [Hit] = hits().filter { (h: Hit) -> Bool in h.id == "chat-system-line" }
            let narrow: [Hit] = lines.filter { (h: Hit) -> Bool in h.frame.width < win().width * 0.6 && h.label.count > 40 }
            let panel: Hit? = find { (h: Hit) -> Bool in h.label == "Choose your response" }
            closePopup()
            if !narrow.isEmpty { return .fail("a notice is only \(Int(narrow[0].frame.width)) pt wide") }
            return panel != nil ? .pass("\(lines.count) notices, answers shown") : .fail("no answer panel")
        }
    }

    func testL09_HomeProfitTitle() {
        step("layout: the Home profit title is whole at Week, Month and Year") {
            guard goTab("Home") else { return .skip("no Home") }
            for range in ["week", "month", "year"] {
                guard tapID("profit-range-\(range)", wait: 4, search: true) else { return .fail("no \(range) chip") }
                pause(0.8)
                guard let title = find(wait: 3, { (h: Hit) -> Bool in h.id == "home-profit-title" }) else { return .fail("no profit title at \(range)") }
                attachSettledScreen("layout-profit-\(range)")
                if title.label.contains("\u{2026}") || title.label.contains("...") { return .fail("title cut at \(range): \(title.label)") }
                guard let chip = find({ (h: Hit) -> Bool in h.id == "profit-range-\(range)" }) else { return .fail("chip lost") }
                if title.frame.maxX > chip.frame.minX + 1 && abs(title.frame.midY - chip.frame.midY) < 20 { return .fail("title \(rectText(title.frame)) overlaps the chips \(rectText(chip.frame)) at \(range)") }
            }
            return .pass()
        }
    }
}
