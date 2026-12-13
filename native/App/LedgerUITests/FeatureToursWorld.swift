import XCTest

extension FeatureTourCase {

    func snap(_ title: String) {
        let attachment: XCTAttachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = title
        attachment.lifetime = .keepAlways
        add(attachment)
    }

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
}

extension FeatureToursTests {

    private func openFactorySales() -> Bool { openCompany("Fact") && tapID("company-tab-sales") }

    func testT15_FactoryCustomers() {
        step("factory customers: the customer split shows consumers and business customers") {
            guard openCompany("Fact"), tapID("company-tab-sales") else { return .skip("factory Sales not reachable") }
            guard tapID("sales-part-customers", wait: 3) else { return .fail("no Customers part on the factory Sales") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "customer-sales" }, wait: 4, search: true) != nil else { return .fail("no customer-sales split on the factory Customers part") }
            return health("factory customers")
        }
        step("factory: Back returns to Home") {
            guard openFactorySales() else { return .skip("factory Sales not reachable") }
            guard tapBack() else { return .fail("no Back button") }
            return find(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("home-company-") }) != nil ? .pass() : .fail("Back did not land on Home: \(signature().text)")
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
            guard find(wait: 12, { (h: Hit) -> Bool in h.id == "box-done" }) != nil else { return .fail("the box did not land its prize: \(signature().text)") }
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
                guard tapID("board-scope-\(scope)", wait: 3) else { problems.append("no \(scope) scope"); continue }
                if seen("board-row-", wait: 5).isEmpty { problems.append("\(scope) lists nobody") }
            }
            return problems.isEmpty ? health("rankings scopes") : .fail(problems.joined(separator: "; "))
        }
        step("rankings: Net worth and Trading result both list the bots") {
            guard openBoard() else { return .skip("Rankings board not reachable") }
            let kinds: [String] = ids(prefix: "board-kind-", wait: 3)
            guard kinds.count >= 2 else { return .fail("the board has \(kinds.count) boards to choose from") }
            for k in kinds {
                guard tapID(k, wait: 3) else { return .fail("cannot pick \(k)") }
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

    func testT50_RankingsAndFriends() {
        step("rankings board: net worth, world") {
            guard openPhoneApp("Rankings"), !seen("board-row-", wait: 6).isEmpty else { return .fail("no board: \(signature().text)") }
            pause(2)
            return health("rankings net worth")
        }
        step("rankings board: trading result") {
            guard tapID("board-kind-tradingResult", wait: 3) else { return .fail("no trading result chip") }
            pause(2)
            return health("rankings trading result")
        }
        step("rankings board: country") {
            guard tapID("board-scope-country", wait: 3) else { return .fail("no country chip") }
            pause(2)
            return health("rankings country")
        }
        step("rankings: another player's profile from the board") {
            guard let rowID = seen("board-row-", wait: 3).first, tapID(rowID) else { return .skip("no board row") }
            pause(2.5)
            return health("board player profile")
        }
        step("rankings reviews") {
            if !tapBack() { swipeBackFromEdge() }
            guard tapID("phone-tab-Reviews", wait: 5) else { return .fail("no Reviews tab") }
            pause(2)
            return health("rankings reviews")
        }
        step("rankings reviews: bottom of the page") {
            _ = bringIn({ (h: Hit) -> Bool in h.label.localizedCaseInsensitiveContains("What customers say") }, wait: 2, search: true)
            pause(1)
            return health("rankings reviews bottom")
        }
        step("rankings board: bottom of the page") {
            guard tapID("phone-tab-Board", wait: 5) else { return .fail("no Board tab") }
            pause(1.5)
            _ = bringIn({ (h: Hit) -> Bool in h.id == "rankings-records" }, wait: 2, search: true)
            pause(1)
            return health("rankings board bottom")
        }
    }

    func testT51_FriendsEmpty() {
        step("friends: nobody yet") {
            guard openPhoneApp("Profile") else { return .skip("no Profile") }
            for _ in 0..<3 { dragPage(-300) }
            guard tapID("profile-add-friend", wait: 5) else { return .skip("no Friends row on Profile") }
            pause(2.5)
            guard has("empty-friends", wait: 4) else { return .fail("no empty state: \(signature().text)") }
            return health("friends empty")
        }
    }

    func testT52_FriendsListed() {
        step("friends: requests, search and friends") {
            guard !seen("friends-row-", wait: 15).isEmpty else { return .fail("no friend rows: \(signature().text)") }
            pause(2)
            return health("friends list")
        }
        step("friends: bottom of the page") {
            _ = bringIn({ (h: Hit) -> Bool in h.id == "friends-race" }, wait: 2, search: true)
            pause(1)
            return health("friends bottom")
        }
        step("friends: a friend's profile") {
            var rows: [String] = seen("friends-row-", wait: 4)
            if rows.isEmpty {
                _ = bringIn({ (h: Hit) -> Bool in h.id.hasPrefix("friends-row-") }, wait: 2, search: true)
                rows = seen("friends-row-", wait: 3)
            }
            guard let rowID = rows.first, tapID(rowID) else { return .skip("no friend row") }
            pause(2.5)
            return health("friend profile")
        }
    }
}
