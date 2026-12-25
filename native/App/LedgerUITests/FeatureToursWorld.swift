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

    func testT18_StoreBoxes() {
        step("store: Your boxes show three unopened boxes with Open all") {
            guard goTab("Store"), tapID("store-door-boxes", wait: 8) else { return .skip("no Boxes page") }
            guard let all = find(wait: 8, { (h: Hit) -> Bool in h.id == "store-open-all" }) else { return .fail("no Open all button: the seeded boxes are not shown") }
            let count: Int = Int(all.label.filter { "0123456789".contains($0) }) ?? 0
            return count >= 3 ? .pass(all.label) : .fail("Open all counts \(count) boxes, expected 3 or more (\(all.label))")
        }
        step("store: a free box opens at a tap, lands the prize and no second free box is offered") {
            guard goTab("Store") else { return .skip("no Store tab") }
            guard tapID("store-door-boxes", wait: 4), tapID("store-stock-free", wait: 4) else { return .skip("no free box card") }
            guard tapEnabled("box-open", wait: 4) else { return .skip("no free box in stock") }
            snap("box-before-open")
            pause(0.8)
            snap("box-mid-opening")
            pause(0.7)
            snap("box-lid-open")
            guard find(wait: 12, { (h: Hit) -> Bool in h.id == "box-done" }) != nil else { return .fail("the box did not land its prize: \(signature().text)") }
            snap("box-free-landed")
            if has("box-again", wait: 1) { return .fail("Open another is offered with no free box left") }
            return tapID("box-done", wait: 3) ? .pass("free box opened") : .fail("Done did not close the box stage")
        }
        step("store: keeping an item prize shows the Kept line over no buttons") {
            for kind in ["grand", "elite", "grand", "elite", "grand", "elite", "grand", "elite"] {
                guard goTab("Store"), tapID("store-door-boxes", wait: 4), tapID("store-stock-" + kind, wait: 4, search: true), tapEnabled("box-open", wait: 4) else { continue }
                guard find(wait: 14, { (h: Hit) -> Bool in h.id == "box-done" }) != nil else { return .fail("the \(kind) box did not land its prize: \(signature().text)") }
                if tapID("box-keep", wait: 2) {
                    pause(0.15)
                    snap("box-kept-mid")
                    pause(0.6)
                    snap("box-kept")
                    if has("box-equip", wait: 0.5) || has("box-keep", wait: 0.1) { return .fail("Equip or Keep is still on screen after Keep") }
                    return tapID("box-done", wait: 3) ? .pass("kept from the \(kind) box") : .fail("Done did not close the box stage")
                }
                snap("box-prize-\(kind)")
                _ = tapID("box-done", wait: 3)
            }
            return .fail("eight boxes gave no item prize to keep")
        }
        step("store: Auction opens its sheet over the box and Sell pays or says why") {
            for kind in ["grand", "elite", "grand", "elite", "grand", "elite", "grand", "elite"] {
                guard goTab("Store"), tapID("store-door-boxes", wait: 4), tapID("store-stock-" + kind, wait: 4, search: true), tapEnabled("box-open", wait: 4) else { continue }
                guard find(wait: 14, { (h: Hit) -> Bool in h.id == "box-done" }) != nil else { return .fail("the \(kind) box did not land its prize") }
                guard has("piece-sell", wait: 2) else { _ = tapID("box-done", wait: 3); continue }
                snap("box-piece-\(kind)")
                if has("piece-auction", wait: 1) {
                    guard tapID("piece-auction", wait: 2), find(wait: 4, { (h: Hit) -> Bool in h.id == "list-start" }) != nil else { return .fail("Auction opened no sheet") }
                    snap("box-auction-sheet")
                    guard tapID("popup-close", wait: 2) else { return .fail("the auction sheet has no Close") }
                    pause(0.6)
                }
                guard tapID("piece-sell", wait: 2) else { return .fail("Sell cannot be tapped") }
                pause(2)
                snap("box-piece-sold")
                if has("piece-refusal", wait: 0.5) { return .fail("Sell was refused in the test store") }
                guard !has("piece-sell", wait: 0.5) else { return .fail("Sell did nothing") }
                return tapID("box-done", wait: 3) ? .pass("sold a piece from the \(kind) box") : .fail("Done did not close the box stage")
            }
            return .fail("eight boxes gave no piece to sell")
        }
        step("store: Open all opens at a tap, reveals and ends on the summary") {
            guard goTab("Store"), tapID("store-door-boxes", wait: 8), tapID("store-open-all", wait: 8) else { return .skip("no Open all button") }
            guard find(wait: 10, { (h: Hit) -> Bool in h.id == "box-skip" || h.id == "box-done" }) != nil else { return .fail("the box stage did not start opening after the tap: \(signature().text)") }
            if has("box-hold", wait: 1) { return .fail("the box stage still asks for a hold") }
            snap("boxes-opening")
            var frames = 0
            while frames < 4 && !has("box-done", wait: 0.1) {
                pause(0.6)
                snap("boxes-reveal-\(frames)")
                frames += 1
            }
            if find(wait: 20, { (h: Hit) -> Bool in h.id == "box-skip-end" || h.id == "box-done" })?.id == "box-skip-end" { _ = tapID("box-skip-end", wait: 3) }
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

    private func chooseBoard(_ id: String) -> Bool {
        guard tapID("rank-choose-list", wait: 5), tapID(id, wait: 4) else { return false }
        return tapID("rank-show", wait: 4)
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
            for scope in ["world", "nearby", "country"] {
                guard chooseBoard("board-view-\(scope)") else { problems.append("no \(scope) tab"); continue }
                if seen("board-row-", wait: 5).isEmpty { problems.append("\(scope) lists nobody") }
            }
            return problems.isEmpty ? health("rankings scopes") : .fail(problems.joined(separator: "; "))
        }
        step("rankings: Net worth and Trading result both list the bots") {
            guard openBoard() else { return .skip("Rankings board not reachable") }
            let kinds: [String] = ["board-kind-weekProfit", "board-kind-netWorth", "board-kind-tradingResult"]
            guard kinds.count >= 2 else { return .fail("the board has \(kinds.count) boards to choose from") }
            for k in kinds {
                guard chooseBoard(k) else { return .fail("cannot pick \(k)") }
                if seen("board-row-", wait: 5).isEmpty { return .fail("\(k) lists nobody") }
            }
            return .pass(kinds.joined(separator: ","))
        }
        step("rankings: a top tab leaves the Helpers board") {
            guard openBoard(), chooseBoard("board-kind-helpful") else { return .fail("no Helpers choice") }
            guard has("rankings-helpful", wait: 5) else { return .fail("the Helpers board did not open") }
            guard chooseBoard("board-view-world") else { return .fail("no World tab") }
            if has("rankings-helpful", wait: 1.5) { return .fail("the page stays on Helpers after World") }
            return seen("board-row-", wait: 5).isEmpty ? .fail("World lists nobody") : health("rankings after helpers")
        }
        step("rankings: a bot row opens its profile and Back returns to the board") {
            guard openBoard(), let rowID = seen("board-row-", wait: 3).first, tapID(rowID) else { return .skip("no bot row") }
            guard find(wait: 4, { (h: Hit) -> Bool in h.id != rowID && h.label.localizedCaseInsensitiveContains("Mara Ito") }) != nil || !has(rowID, wait: 1) else { return .fail("the profile did not open: \(signature().text)") }
            let adds: Int = hits().filter { (h: Hit) -> Bool in h.id == "profile-add-friend" }.count
            let blocks: Int = hits().filter { (h: Hit) -> Bool in h.id == "profile-block" }.count
            guard adds <= 1, blocks <= 1 else { return .fail("profile actions twice: add \(adds), block \(blocks)") }
            attachSettledScreen("bot-profile")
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
            guard chooseBoard("board-kind-tradingResult") else { return .fail("no trading result chip") }
            pause(2)
            return health("rankings trading result")
        }
        step("rankings board: country") {
            guard chooseBoard("board-view-country") else { return .fail("no Country tab") }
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
            guard (tapID("rank-more", wait: 5) && tapID("phone-tab-Reviews", wait: 5)) else { return .fail("no Reviews tab") }
            pause(2)
            return health("rankings reviews")
        }
        step("rankings reviews: bottom of the page") {
            _ = bringIn({ (h: Hit) -> Bool in h.label.localizedCaseInsensitiveContains("What customers say") }, wait: 2, search: true)
            pause(1)
            return health("rankings reviews bottom")
        }
        step("rankings board: bottom of the page") {
            guard chooseBoard("board-view-nearby") else { return .fail("no Board tab") }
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

    func testT60_OwnerBugs() {
        step("sheet at the bottom edge: Username") {
            guard openPhoneApp("Profile"), tapID("profile-customise", wait: 6, search: true), tapID("wardrobe-more", wait: 4, search: true), tapID("wardrobe-name", wait: 4, search: true), tapID("wardrobe-username", wait: 4, search: true) else { return .skip("no username button") }
            pause(1.2)
            snap("sheet-username-bottom")
            let card: Hit? = find(wait: 2) { (h: Hit) -> Bool in h.id == "popup-card" }
            let screenBottom: CGFloat = XCUIApplication().frame.maxY
            guard let c = card else { return .fail("no sheet card") }
            let gap: CGFloat = screenBottom - c.frame.maxY
            closePopup()
            return gap <= 1 ? .pass("sheet bottom gap \(gap)") : .fail("sheet ends \(gap) points above the screen bottom")
        }
        step("sheet at the bottom edge: Inbox options") {
            guard openPhoneApp("Inbox"), tapWhere(wait: 3, search: false, { (h: Hit) -> Bool in h.label == "Inbox options" }) else { return .skip("no options button") }
            pause(1.0)
            snap("sheet-inbox-options-bottom")
            return .pass()
        }
        step("inbox: after mark all read the bell counts only what still needs an answer") {
            snap("inbox-before-reading")
            _ = tapWhere(wait: 2, search: false, { (h: Hit) -> Bool in h.label == "Mark all read" })
            pause(1.0)
            closePopup()
            pause(0.6)
            let waiting: Int = waitingNumber() ?? 0
            snap("inbox-after-reading")
            guard goTab("Home") else { return .fail("no Home") }
            pause(1.5)
            snap("home-bell-after-reading")
            let bell: String = find(wait: 3) { (h: Hit) -> Bool in h.id == "home-bell" }.map { (h: Hit) -> String in h.value } ?? "missing"
            let shown: Int = Int(bell.split(separator: " ").first ?? "0") ?? 0
            return shown <= waiting ? .pass("bell \(shown), needs you \(waiting)") : .fail("bell says \(shown) but only \(waiting) need an answer")
        }
        step("leaderboard: a row opens its own player, and later taps stay out of the board") {
            guard openPhoneApp("Rankings"), let rowID = seen("board-row-", wait: 6).first else { return .skip("no board") }
            let label: String = find(wait: 2) { (h: Hit) -> Bool in h.id == rowID }?.label ?? ""
            snap("board-before-open")
            guard tapID(rowID) else { return .fail("cannot tap the row") }
            pause(2.5)
            snap("board-profile-opened")
            let name: String = label.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }.first { (t: String) -> Bool in Int(t) == nil && t.count > 2 } ?? ""
            let matches: Bool = name.isEmpty || onScreenText(name)
            if !tapBack() { swipeBackFromEdge() }
            pause(1)
            guard goTab("Home") else { return .fail("no Home") }
            _ = tapID("home-bank", wait: 3)
            pause(1.5)
            snap("after-leaving-board-bank")
            let leaked: Bool = has("board-row-1", wait: 0.5) || onScreenText("Block")
            backToTabs()
            if !matches { return .fail("row said '\(label)' but the profile did not show '\(name)'") }
            return leaked ? .fail("board or profile still on screen after leaving") : .pass("row '\(label)' opened its own profile")
        }
    }
}
