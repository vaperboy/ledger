import XCTest

extension FeatureTourCase {

    func snap(_ title: String) {
        let attachment: XCTAttachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = title
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func supplierRowIDs() -> [String] { ids(prefix: "supplier-row-", wait: 4) }

    func seen(_ prefix: String, wait: TimeInterval = 3, excluding: [String] = []) -> [String] {
        _ = find(wait: wait) { (h: Hit) -> Bool in h.id.hasPrefix(prefix) }
        var out: [String] = []
        for h in hits().sorted(by: { (a: Hit, b: Hit) -> Bool in a.frame.minY < b.frame.minY }) where h.id.hasPrefix(prefix) && !out.contains(h.id) {
            if excluding.contains(where: { (x: String) -> Bool in h.id.hasSuffix(x) }) { continue }
            out.append(h.id)
        }
        return out
    }

    func listed(_ prefix: String, wait: TimeInterval = 2, excluding: [String] = []) -> [String] {
        _ = find(wait: wait) { (h: Hit) -> Bool in h.id.hasPrefix(prefix) }
        var out: [String] = []
        func visit(_ n: TreeNode) {
            if n.id.hasPrefix(prefix), !out.contains(n.id), !excluding.contains(where: { (x: String) -> Bool in n.id.hasSuffix(x) }) { out.append(n.id) }
            for c in n.children { visit(c) }
        }
        visit(readTree())
        return out
    }

    func openSupplyDirectory() -> Bool {
        guard goGroup("Suppliers") else { return false }
        if hit("group-supply-each", wait: 2) != nil, !isSelected("group-supply-each") { _ = tapID("group-supply-each") }
        return find(wait: 5, { (h: Hit) -> Bool in h.id.hasPrefix("group-supply-") }) != nil
    }

    func supplyCompanyIDs() -> [String] {
        var out: [String] = []
        var still = 0
        var tries = 0
        while tries < 8 && still < 2 {
            let now: [String] = seen("group-supply-company-", wait: 1)
            let fresh: [String] = now.filter { !out.contains($0) }
            out.append(contentsOf: fresh)
            still = fresh.isEmpty ? still + 1 : 0
            dragPage(-360)
            tries += 1
        }
        return out
    }

    func pickSupplierOffer() -> Hit? {
        guard has("item-supplier-chooser", wait: 5) else { return nil }
        let choices: [String] = listed("supply-choice-", wait: 3)
        for id in choices.prefix(6) {
            guard let row = bringIn({ (h: Hit) -> Bool in h.id == id }, wait: 1, search: true) else { continue }
            if row.label.contains("Offer sent") { continue }
            touch(row)
            let use: String = "supply-use-" + String(id.dropFirst("supply-choice-".count))
            guard has("supply-detail", wait: 3) else { continue }
            guard let go = bringIn({ (h: Hit) -> Bool in h.id == use && h.type == .button }, wait: 1.5, search: true) else {
                _ = tapID("supply-detail-back", wait: 1)
                continue
            }
            touch(go)
            if has("supply-offer-send", wait: 3) { return hit("supply-offer-send") }
            if popupUp(1) && has("confirm-cancel") { closePopup(prefer: ["confirm-cancel"]) }
            if has("supply-detail", wait: 0.5) { _ = tapID("supply-detail-back", wait: 1) }
        }
        return nil
    }

    func termSheet() -> String { hit("supply-terms", wait: 2)?.label ?? "" }

    func checkTermSheet() -> [String] {
        var problems: [String] = []
        if has("item-supplier-chooser") { problems.append("the supplier list still shows under the offer") }
        let normal: String = termSheet()
        if !normal.hasPrefix("You ask ") || !normal.contains(" a week at their price") || !normal.contains("no end date") {
            problems.append("the term sheet reads '\(normal)'")
        }
        for g in ["lean", "generous", "normal"] where !has("supply-generosity-\(g)", wait: 1) { problems.append("no \(g) orders choice") }
        if tapID("supply-generosity-generous", wait: 1) {
            pause(0.5)
            let generous: String = termSheet()
            if !generous.contains("Generous orders") { problems.append("choosing Generous left the terms at '\(generous)'") }
            if has("item-supplier-chooser") { problems.append("choosing orders brought the supplier list back") }
        }
        return problems
    }

    func sendFromChooser() -> R {
        guard pickSupplierOffer() != nil else { return .waiting("no supplier to ask") }
        let raw: [String] = rawProblems("supply offer")
        let terms: [String] = checkTermSheet()
        guard tapEnabled("supply-offer-send", wait: 2) else { return .fail("Send is not tappable on the offer") }
        let sent: Bool = find(wait: 6, { (h: Hit) -> Bool in h.label.localizedCaseInsensitiveContains("Offer sent") || h.value.localizedCaseInsensitiveContains("Offer sent") }) != nil
        let overlap: Bool = has("supply-offer") && has("item-supplier-chooser")
        if !sent { return .fail("after Send nothing says the offer was sent") }
        let problems: [String] = raw + terms + (overlap ? ["the offer and the supplier list show at once after Send"] : [])
        return problems.isEmpty ? .pass() : .fail(problems.joined(separator: "; "))
    }

    func sendWeeklyOffer() -> R {
        for id in supplierRowIDs().prefix(8) {
            guard tapID(id), has("supplier-profile", wait: 4) else { continue }
            guard tapID("supplier-change", wait: 2, search: true) else { _ = tapBack(); continue }
            guard has("item-supplier-chooser", wait: 5) else { return .fail("Find a supplier did not open the chooser: \(signature().text)") }
            if has("supply-want-open", wait: 1) || has("order-request-open", wait: 0) { return .fail("the chooser still offers a second way to ask for supply") }
            let r: R = sendFromChooser()
            _ = tapID("item-supplier-done", wait: 2)
            _ = tapBack()
            if case .waiting = r { continue }
            return r
        }
        return .fail("no line offers a supplier to ask")
    }
}

extension FeatureToursTests {

    private func openFactorySales() -> Bool { openCompany("Fact") && tapID("company-tab-sales") }

    private func orderButton(_ prefix: String) -> (Hit) -> Bool {
        { (h: Hit) -> Bool in h.type == .button && h.id.hasPrefix(prefix) && !h.id.hasSuffix("field") && !h.id.hasSuffix("send") && !h.id.hasSuffix("save") && !h.id.hasSuffix("remove") }
    }

    func testT15_FactorySalesDesk() {
        var opened = false
        step("factory: opens from Companies") {
            guard openCompany("Fact") else { return .skip("no factory with a sales desk in Companies (\(companyRows().count) company rows)") }
            opened = true
            return .pass(signature().text)
        }
        step("factory sales desk: Sales shows free output, requests and deliveries") {
            guard opened, tapID("company-tab-sales") else { return .skip("factory not opened") }
            var missing: [String] = []
            for (what, prefix, empty) in [("free output", "desk-free", "desk-free"), ("requests", "desk-order-", "desk-empty-orders"), ("deliveries", "desk-delivery-", "desk-empty-deliveries")] {
                if bringIn({ (h: Hit) -> Bool in h.id.hasPrefix(prefix) || h.id == empty }, wait: 3, search: true) == nil { missing.append(what) }
            }
            if !missing.isEmpty { return .fail("missing on the sales desk: " + missing.joined(separator: ", ")) }
            return health("factory sales desk")
        }
        step("factory sales desk: a request reads as an ask at your price with Accept and Decline only") {
            guard openFactorySales() else { return .skip("factory Sales not reachable") }
            guard let ask = bringIn({ (h: Hit) -> Bool in h.id.hasPrefix("desk-ask-") }, wait: 3, search: true) else { return .fail("no request on the desk") }
            if !ask.label.contains("asks you for about") || !ask.label.contains("at your price") || !ask.label.contains("orders") { return .fail("the request reads '\(ask.label)'") }
            if find(wait: 1, { (h: Hit) -> Bool in h.id.hasPrefix("desk-counter-") }) != nil { return .fail("a Counter button is still on the desk") }
            return .pass(ask.label)
        }
        step("factory sales desk: Accept moves a request into the deliveries") {
            guard openFactorySales() else { return .skip("factory Sales not reachable") }
            let before: Int = listed("desk-delivery-").count
            guard tapWhere(wait: 3, search: true, orderButton("desk-accept-")) else { return .fail("no request to accept") }
            if popupUp(2) { closePopup(prefer: ["confirm-go"]) }
            _ = waitPopupGone(3)
            pause(1)
            let after: Int = listed("desk-delivery-").count
            return after > before ? .pass("\(before) -> \(after) deliveries") : .fail("accepting added no delivery (\(before) -> \(after))")
        }
        step("factory sales desk: Decline turns a request down") {
            guard openFactorySales() else { return .skip("factory Sales not reachable") }
            let before: Int = listed("desk-decline-").count
            guard tapWhere(wait: 3, search: true, orderButton("desk-decline-")) else { return .fail("no request to decline") }
            if popupUp(2) { closePopup(prefer: ["confirm-go"]) }
            _ = waitPopupGone(3)
            pause(1)
            let after: Int = listed("desk-decline-", wait: 2).count
            return after < before ? .pass("\(before) -> \(after) open") : .fail("declining left the request open (\(after))")
        }
        step("factory sales desk: End supply stops a running delivery") {
            guard openFactorySales() else { return .skip("factory Sales not reachable") }
            let before: Int = listed("desk-end-").count
            guard before > 0, tapWhere(wait: 3, search: true, orderButton("desk-end-")) else { return .fail("no running delivery to end") }
            guard popupUp(3) else { return .fail("End supply asked nothing") }
            closePopup(prefer: ["confirm-go"])
            _ = waitPopupGone(3)
            pause(1)
            let after: Int = listed("desk-end-", wait: 2).count
            return after < before ? .pass("\(before) -> \(after) running") : .fail("ending left the delivery running (\(after))")
        }
        step("factory customers: the customer split shows consumers and business customers") {
            guard openCompany("Fact"), tapID("company-tab-sales") else { return .skip("factory Sales not reachable") }
            guard tapID("sales-part-customers", wait: 3) else { return .fail("no Customers part on the factory Sales") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "customer-sales" }, wait: 4, search: true) != nil else { return .fail("no customer-sales split on the factory Customers part") }
            return health("factory customers")
        }
        step("factory: Back returns to Companies") {
            guard openFactorySales() else { return .skip("factory Sales not reachable") }
            guard tapBack() else { return .fail("no Back button") }
            return find(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("home-company-") }) != nil ? .pass() : .fail("Back did not land on Companies: \(signature().text)")
        }
    }

    func testT16_GroupSuppliers() {
        step("group suppliers: every company has its card") {
            guard openSupplyDirectory() else { return .skip("no Suppliers tab in Group") }
            let h: R = health("group suppliers", title: false)
            let cards: [String] = supplyCompanyIDs()
            if cards.count < 3 { return .fail("\(cards.count) company cards, expected the cafe, the gym and the factory: " + tabState()) }
            return h
        }
        step("group suppliers: a supply line opens its supplier page and Back returns") {
            guard openSupplyDirectory() else { return .skip("no Suppliers tab in Group") }
            guard let line = seen("group-supply-line-", wait: 3).first else { return .fail("no company lists a product to supply") }
            guard tapID(line) else { return .fail("cannot tap \(line)") }
            guard has("supplier-change", wait: 4) || has("supplier-profile", wait: 1) else { return .fail("the line opened no supplier page: \(signature().text)") }
            let h: R = health("supplier page")
            guard tapBack() else { return .fail("no Back on the supplier page") }
            return has("supplier-change", wait: 2) || has("supplier-profile") ? .fail("Back did not close the supplier page: \(signature().text)") : h
        }
        step("group suppliers: one way in, a line -> Find a supplier -> term sheet -> Send shows Offer sent") {
            guard openSupplyDirectory() else { return .skip("no Suppliers tab in Group") }
            if find(wait: 1, { (h: Hit) -> Bool in h.id.hasPrefix("group-supply-offer-") }) != nil { return .fail("the directory still has its own Send weekly offer button") }
            for line in seen("group-supply-line-", wait: 3).prefix(6) {
                guard tapID(line), has("supplier-change", wait: 4) else { _ = tapBack(); continue }
                guard tapID("supplier-change", wait: 2, search: true), has("item-supplier-chooser", wait: 5) else { _ = tapBack(); continue }
                let r: R = sendFromChooser()
                var n = 0
                while popupUp(1) && n < 3 { closePopup(prefer: ["item-supplier-done"]); n += 1 }
                _ = tapBack()
                if case .waiting = r { _ = openSupplyDirectory(); continue }
                return r
            }
            return .waiting("no player or bot lists a product the group buys")
        }
    }

    private func openCompaniesForSale() -> Bool {
        guard goTab("Group"), tapID("group-add", wait: 3, search: true), popupUp(3) else { return false }
        guard tapID("group-add-buy", wait: 3) else { closePopup(); return false }
        _ = waitPopupGone(3)
        return find(wait: 6, { (h: Hit) -> Bool in h.id.hasPrefix("company-listing-") }) != nil
    }

    private func offerButton() -> (Hit) -> Bool {
        { (h: Hit) -> Bool in h.type == .button && h.id.hasPrefix("company-offer-") && h.id != "company-offer-send" }
    }

    func testT17_CompaniesForSale() {
        step("for sale: Group > Add > Buy a company lists a company a player sells") {
            guard openCompaniesForSale() else { return .skip("no Companies for sale listing (group-add > group-add-buy)") }
            return health("companies for sale")
        }
        roundTrip("for sale: Make an offer opens the offer sheet and closes back to the list", prepare: { openCompaniesForSale() }) { tapWhere(wait: 3, offerButton()) }
        step("for sale: Send offer opens the deal chat and Back shows the offer was sent") {
            guard openCompaniesForSale(), tapWhere(wait: 3, offerButton()), popupUp(3) else { return .skip("no offer sheet") }
            let raw: [String] = rawProblems("offer sheet")
            guard tapEnabled("company-offer-send", wait: 3) else { closePopup(); return .fail("Send offer is not tappable (not enough cash?)") }
            guard find(wait: 8, { (h: Hit) -> Bool in h.id == "deal-chat" }) != nil else { return .fail("the deal chat did not open after sending the offer: \(signature().text)") }
            let chat: R = health("deal chat", clip: false)
            guard tapBack() else { return .fail("no Back on the deal chat") }
            guard find(wait: 4, { (h: Hit) -> Bool in h.label.localizedCaseInsensitiveContains("Your offer is with") }) != nil else { return .fail("the list does not say the offer is with the seller") }
            if !raw.isEmpty { return .fail(raw.joined(separator: "; ")) }
            return chat
        }
    }

    func testT18_StoreBoxes() {
        step("store: Your boxes show three unopened boxes with Open all") {
            guard goTab("Store") else { return .skip("no Store tab") }
            guard let all = find(wait: 8, { (h: Hit) -> Bool in h.id == "store-open-all" }) else { return .fail("no Open all button: the seeded boxes are not shown") }
            let count: Int = Int(all.label.filter { "0123456789".contains($0) }) ?? 0
            return count >= 3 ? .pass(all.label) : .fail("Open all counts \(count) boxes, expected 3 or more (\(all.label))")
        }
        step("store: a free box opens at a tap, lands the prize and no second free box is offered") {
            guard goTab("Store") else { return .skip("no Store tab") }
            guard tapID("store-stock-free", wait: 4) else { return .skip("no free box card") }
            guard tapEnabled("box-open", wait: 4) else { return .skip("no free box in stock") }
            guard let first = find(wait: 8, { (h: Hit) -> Bool in h.id == "box-skip" || h.id == "box-done" }) else { return .fail("the box stage did not open: \(signature().text)") }
            if first.id == "box-skip" { touch(first) }
            guard find(wait: 8, { (h: Hit) -> Bool in h.id == "box-done" }) != nil else { return .fail("the box did not land its prize: \(signature().text)") }
            snap("box-free-landed")
            if has("box-again", wait: 1) { return .fail("Open another is offered with no free box left") }
            if let keep = hit("box-keep") { touch(keep); pause(0.6) }
            return tapID("box-done", wait: 3) ? .pass("free box opened") : .fail("Done did not close the box stage")
        }
        step("store: Open all opens at a tap, reveals and ends on the summary") {
            guard goTab("Store"), tapID("store-open-all", wait: 8) else { return .skip("no Open all button") }
            guard find(wait: 10, { (h: Hit) -> Bool in h.id == "box-skip" || h.id == "box-done" }) != nil else { return .fail("the box stage did not start opening after the tap: \(signature().text)") }
            if has("box-hold", wait: 1) { return .fail("the box stage still asks for a hold") }
            snap("boxes-opening")
            var frames = 0
            while frames < 4 && !has("box-done", wait: 0.1) {
                pause(0.6)
                snap("boxes-reveal-\(frames)")
                frames += 1
            }
            guard let done = find(wait: 20, { (h: Hit) -> Bool in h.id == "box-done" }) else { return .fail("the box stage never reached its summary with a Done button: \(signature().text)") }
            snap("boxes-summary")
            if has("box-again", wait: 1) { return .fail("Open another is offered after every box was opened") }
            let raw: [String] = rawProblems("box summary")
            touch(done)
            pause(1)
            if has("store-open-all", wait: 2) { return .fail("boxes are still owned after Open all") }
            return raw.isEmpty ? .pass("\(frames) reveal frames") : .fail(raw.joined(separator: "; "))
        }
    }

    func testT19_RankingsBots() {
        func openBoard() -> Bool { openPhoneApp("Rankings") && !seen("board-row-", wait: 6).isEmpty }
        step("rankings: bots appear on the board under player-style names") {
            guard openBoard() else { return .fail("no other player on the Rankings board: \(signature().text)") }
            let rows: Int = seen("board-row-", wait: 1).count
            let named: Bool = onScreenText("Mara Ito")
            return rows >= 3 && named ? .pass("\(rows) rows") : .fail("\(rows) rows, first bot named: \(named)")
        }
        step("rankings: World, City and Country each list rows") {
            guard openBoard() else { return .skip("Rankings board not reachable") }
            var problems: [String] = []
            for scope in ["global", "city", "country"] {
                guard tapID("board-scope", wait: 3), tapID("board-scope-\(scope)", wait: 3) else { problems.append("no \(scope) scope"); if popupUp() { closePopup() }; continue }
                _ = waitPopupGone(3)
                if seen("board-row-", wait: 5).isEmpty { problems.append("\(scope) lists nobody") }
            }
            return problems.isEmpty ? health("rankings scopes") : .fail(problems.joined(separator: "; "))
        }
        step("rankings: Net worth and Trading result both list the bots") {
            guard openBoard() else { return .skip("Rankings board not reachable") }
            guard tapID("board-kind", wait: 3) else { return .fail("no board selector") }
            let kinds: [String] = ids(prefix: "board-kind-", wait: 3)
            if popupUp(1) { closePopup(); _ = waitPopupGone(3) }
            guard kinds.count >= 2 else { return .fail("the board has \(kinds.count) boards to choose from") }
            for k in kinds {
                guard tapID("board-kind", wait: 3), tapID(k, wait: 3) else { return .fail("cannot pick \(k)") }
                _ = waitPopupGone(3)
                if seen("board-row-", wait: 5).isEmpty { return .fail("\(k) lists nobody") }
            }
            return .pass(kinds.joined(separator: ","))
        }
        step("rankings: a bot row opens its profile and Back returns to the board") {
            guard openBoard(), let rowID = seen("board-row-", wait: 3).first, tapID(rowID) else { return .skip("no bot row") }
            guard find(wait: 4, { (h: Hit) -> Bool in h.id != rowID && h.label.localizedCaseInsensitiveContains("Mara Ito") }) != nil || !has(rowID, wait: 1) else { return .fail("the profile did not open: \(signature().text)") }
            let h: R = health("bot profile")
            if !tapBack() { swipeBackFromEdge() }
            return has(rowID, wait: 4) ? h : .fail("Back did not return to the board: \(signature().text)")
        }
    }
}
