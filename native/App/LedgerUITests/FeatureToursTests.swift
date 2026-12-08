import XCTest

final class FeatureToursTests: FeatureTourCase {

    func testT01_TabsAndHome() {
        let tabs: [String] = tabIDs()
        step("tabs: the bar shows its side tabs around the round Next day button") {
            let sides: Set<String> = ["tab-Group", "tab-Phone", "tab-Store"]
            let missing: [String] = sides.filter { !tabs.contains($0) }.sorted()
            if !missing.isEmpty { return .fail("missing \(missing.joined(separator: ",")): \(tabs.joined(separator: ","))") }
            if tabs.contains("tab-Home") { return .fail("the round button shows Home while on Home: \(tabs.joined(separator: ","))") }
            return has("next-day", wait: 2) ? .pass(tabs.joined(separator: ",") + " + next-day") : .fail("no round Next day button on Home")
        }
        for id in tabs {
            let title: String = String(id.dropFirst(4))
            step("tab \(title): opens and is selected, or stays put and says why it is locked") {
                let before: String = tabs.first { isSelected($0) } ?? ""
                guard goTab(title) else { return .fail("the tab button is not there") }
                if isSelected(id) { return .pass() }
                guard !before.isEmpty, isSelected(before) else { return .fail("tapped but no tab is marked selected: " + tabState()) }
                return find(wait: 2, { $0.label.contains("is locked") || $0.value.contains("is locked") }) != nil
                    ? .pass("locked, stays on \(before)")
                    : .fail("locked tab shows no reason: " + tabState())
            }
            step("tab \(title): health") { health("tab \(title)", title: false) }
        }
        step("store: the first tab opens on the plans") {
            guard goTab("Store") else { return .fail("no Store tab") }
            guard find(wait: 4, { $0.id == "store-part-featured" && $0.type == .button }) != nil else { return .fail("no Featured part on the Store tab") }
            guard isSelected("store-part-featured") else { return .fail("the Store did not open on Featured: " + tabState()) }
            return find({ $0.id == "plan-plus" }) == nil ? .pass(has("store-open-all") ? "Your boxes on top" : "no boxes owned") : .fail("the plans show on Featured")
        }
        _ = goTab("Home")
        step("home: Next day is the round button in the tab bar") {
            if !has("next-day", wait: 2) { _ = goTab("Home") }
            guard let h = find(wait: 3, { $0.id == "next-day" }) else { return .fail("no next-day on Home") }
            let w: CGRect = win()
            let side: CGFloat = hits().filter { $0.id.hasPrefix("tab-") && $0.type == .button }.map { $0.frame.minY }.min() ?? w.maxY
            if h.frame.maxY > w.maxY || h.frame.minY < w.midY { return .fail("next-day is not in the bottom bar (y \(Int(h.frame.minY))-\(Int(h.frame.maxY)))") }
            if abs(h.frame.midX - w.midX) > 24 { return .fail("next-day is not centred (x \(Int(h.frame.midX)))") }
            return h.frame.minY < side ? .pass("raised above the side tabs") : .fail("next-day is not raised above the side tabs")
        }
        step("home: the companies list shows at most 6 rows or a 'Show all'") {
            guard goTab("Home"), find(wait: 4, { $0.id.hasPrefix("home-company-") }) != nil else { return .fail("no home-companies-box") }
            let rows: Int = hits().filter { $0.type == .button && $0.label.contains("\u{00B7}") && !$0.id.hasPrefix("home-") }.count
            if has("show-all-companies") { return .pass("\(rows) rows + Show all") }
            return rows <= 6 ? .pass("\(rows) rows") : .fail("\(rows) company rows and no Show all")
        }
        let shortcuts: [String] = ids(prefix: "home-")
        step("home: shortcuts are on screen") { shortcuts.isEmpty ? .fail("no home-* buttons") : .pass("\(shortcuts.count): \(shortcuts.joined(separator: ","))") }
        for id in shortcuts where !id.hasSuffix("-later") && !id.hasPrefix("home-decision-option-") && id != "home-goals" && id != "home-decisions-waiting" {
            step("home shortcut \(id): opens something and Back returns") {
                guard goTab("Home") else { return .fail("cannot get to Home") }
                let f: CGRect = hit(id)?.frame ?? .zero
                noteBefore = true
                let tapped: Bool = tapID(id)
                noteBefore = false
                let before: TourSig = lastBefore ?? signature()
                guard tapped else { return .skip("not tappable (off screen)") }
                if popupUp(1) { closePopup(); return waitPopupGone(3) ? .pass("opened a popup that closed") : .fail("its popup did not close") }
                pause(0.6)
                let after: TourSig = signature()
                if before.same(after) { return .fail("nothing changed after tapping it (frame \(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height)))") }
                let backed: Bool = tapBack()
                _ = goTab("Home")
                if !homeVisible(4) { return .fail("did not get back to Home from \(after.text)") }
                return .pass("-> \(after.text)" + (backed ? "" : " (no Back button: left by the tab bar)"))
            }
        }
        for id in shortcuts where id.hasSuffix("-later") {
            step("home shortcut \(id): sets the decision aside on Home") {
                guard goTab("Home") else { return .fail("cannot get to Home") }
                let before: Set<String> = Set(allTexts().map { $0.text })
                guard tapID(id) else { return .skip("not tappable (off screen)") }
                pause(0.8)
                let after: Set<String> = Set(allTexts().map { $0.text })
                return before != after ? .pass() : .fail("Later changed nothing on Home")
            }
        }
        step("home: the goals pill opens Goals and Back returns to Home") {
            guard goTab("Home"), tapID("home-goals") else { return .skip("no goals pill") }
            guard has("goals-app", wait: 3) || onScreenText("Season Pass") else { return .fail("the goals pill opened no Goals: \(signature().text)") }
            guard tapBack() else { return .fail("no Back on Goals: \(signature().text)") }
            _ = goTab("Home")
            return homeVisible(4) ? .pass() : .fail("could not get back to Home: \(signature().text)")
        }
        step("home: tapping the Needs you card opens the decision and closing returns to Home") {
            guard goTab("Home") else { return .fail("no Home") }
            guard tapID("home-decision-question", wait: 4, search: true) else { return .fail("no decision card on Home with a seeded decision: \(signature().text)") }
            guard popupUp(3) else { return .fail("tapping the card opened no decision: \(signature().text)") }
            var problems: [String] = rawProblems("decision sheet")
            if find(wait: 2, { $0.id.hasPrefix("decision-option-") }) == nil { problems.append("the decision opened without its options") }
            closePopup(); _ = waitPopupGone(3)
            if !homeVisible(4) { problems.append("not back on Home: \(signature().text)") }
            return problems.isEmpty ? .pass() : .fail(problems.prefix(3).joined(separator: "; "))
        }
        step("home: 'decisions waiting' on the Needs you card opens the Inbox") {
            guard goTab("Home") else { return .fail("no Home") }
            guard tapID("home-decisions-waiting", wait: 4, search: true) else { return .fail("no 'decisions waiting' link with several seeded decisions: \(signature().text)") }
            let ok: Bool = find(wait: 4, { $0.id == "inbox-row" || $0.label == "Inbox" }) != nil
            backToTabs()
            return ok ? .pass() : .fail("the Inbox did not open: \(signature().text)")
        }
    }

    private func tourApp(_ title: String) {
        var opened = false
        step("phone app \(title): opens") {
            guard openPhoneApp(title) else {
                return lastOpenWhy == "hidden" ? .skip("no tile on the Phone grid: locked by the unlock ladder in this game") : .fail("cannot open phone-app-\(title): \(lastOpenWhy)")
            }
            let gated: Bool = popupUp(1)
            if gated { closePopup(prefer: ["paywall-pass", "popup-close"]); _ = waitPopupGone(3) }
            let sig: TourSig = signature()
            if lastOpenWhy != "pick" && gridUp() {
                return gated ? .skip("the tile opens a popup (paywall or gate) instead of the app") : .fail("the app grid is still on screen after tapping the tile")
            }
            opened = true
            return .pass((lastOpenWhy == "pick" ? "via the Pick tab (not on the Phone grid in this game) " : "") + sig.text)
        }
        step("phone app \(title): health") { opened ? health("app \(title)") : .skip("not opened") }
        step("phone app \(title): Back returns to the grid") {
            guard opened else { return .skip("not opened") }
            if lastOpenWhy == "pick" {
                guard let t = find({ $0.id == "tab-\(title)" && $0.type == .button }) else { return .fail("the Pick tab does not carry the app's name") }
                touch(t)
                return find(wait: 2, { $0.id == "tab-\(title)" && $0.selected }) != nil ? .pass("Pick tab root") : .fail("re-selecting the Pick tab left the app")
            }
            guard tapBack() else { return .fail("no Back button on the app") }
            return gridUp(4) ? .pass() : .fail("Back did not show the app grid")
        }
    }

    func testT02_PhoneAppsA() {
        phoneGridChecks()
        for t in ["Bank", "Inbox", "Profile", "Luxury", "Rankings"] { tourApp(t) }
    }

    private func phoneGridChecks() {
        step("phone grid: a locked app shows its icon and name only, and a tap tells the level") {
            guard goTab("Phone"), gridUp(6) else { return .fail("no phone grid: " + tabState()) }
            if let text = find({ $0.type == .staticText && $0.label.localizedCaseInsensitiveContains("Unlocks at level") }) {
                return .fail("the grid still prints '\(text.label)' under a tile")
            }
            guard let tile = find({ $0.id.hasPrefix("phone-app-") && $0.type == .button && $0.value.hasPrefix("Locked") }) else { return .skip("no locked app on the grid in this game") }
            guard tile.value.localizedCaseInsensitiveContains("level") else { return .fail("the locked tile does not say its level: '\(tile.value)'") }
            touch(tile)
            let told: Bool = find(wait: 3, { $0.label.localizedCaseInsensitiveContains("is locked") || $0.label.localizedCaseInsensitiveContains("Unlocks at level") }) != nil
            if popupUp(1) { closePopup(); _ = waitPopupGone(3) }
            return told ? .pass("\(tile.id): \(tile.value)") : .fail("tapping \(tile.id) said nothing about its level")
        }
        step("phone grid: the last row clears the tab bar") {
            guard goTab("Phone"), gridUp(6) else { return .fail("no phone grid") }
            for _ in 0..<3 { dragPage(-320) }
            let all: [Hit] = hits()
            let tiles: [Hit] = all.filter { $0.id.hasPrefix("phone-app-") && $0.type == .button }
            guard let last = tiles.max(by: { $0.frame.maxY < $1.frame.maxY }) else { return .fail("no tiles") }
            let bar: CGFloat = all.filter { $0.id.hasPrefix("tab-") && $0.type == .button }.map { $0.frame.minY }.min() ?? win().maxY
            return last.frame.maxY <= bar + 1 ? .pass("\(last.id) ends at \(Int(last.frame.maxY)), bar at \(Int(bar))")
                                              : .fail("\(last.id) ends at \(Int(last.frame.maxY)) under the tab bar at \(Int(bar))")
        }
    }

    func testT03_PhoneAppsB() {
        for t in ["Invest", "Goals", "Settings", "AirStay", "TechPro", "Insurance", "Marketplace", "Store"] { tourApp(t) }
    }

    func groupEntity() -> String {
        guard goGroup("Overview") else { return "" }
        _ = find(wait: 4) { (h: Hit) -> Bool in h.id.hasPrefix("group-entity-co") && h.type == .button }
        let companies: [String] = ids(prefix: "group-entity-co", wait: 1).sorted { (a: String, b: String) -> Bool in (Int(a.dropFirst(15)) ?? 0) < (Int(b.dropFirst(15)) ?? 0) }
        return companies.first ?? ids(prefix: "group-entity-", wait: 1).first ?? ""
    }

    func tapGroupTab(_ name: String) -> Bool {
        let id: String = "group-tab-\(name)"
        for i in 0..<5 {
            if let h = find(wait: i == 0 ? 2 : 0.5, { $0.id == id && $0.type == .button }), h.frame.minX >= win().minX - 1, h.frame.maxX <= win().maxX + 1 {
                touch(h); return true
            }
            guard let strip = find({ $0.id.hasPrefix("group-tab-") && $0.type == .button }) else { return false }
            let o: XCUICoordinate = app.coordinate(withNormalizedOffset: .zero)
            let w: CGRect = win()
            let toLeft: Bool = i < 3
            o.withOffset(CGVector(dx: toLeft ? w.maxX - 40 : w.minX + 40, dy: strip.frame.midY))
                .press(forDuration: 0.05, thenDragTo: o.withOffset(CGVector(dx: toLeft ? w.minX + 60 : w.maxX - 60, dy: strip.frame.midY)))
            pause(0.5)
        }
        if let h = find({ $0.id == id && $0.type == .button }) { touch(h); return true }
        return false
    }

    func openEntityTab(_ entity: String, _ name: String) -> Bool {
        guard !entity.isEmpty, goGroup("Overview") else { return false }
        guard tapID(entity, wait: 4) else { return false }
        return tapGroupTab(name)
    }

    func testT04_Group() {
        step("group tab: opens on Overview") { goTab("Group") ? (isSelected("group-home-tab-Overview") ? .pass(signature().text) : .fail("Overview not selected: " + tabState())) : .fail("no Group tab") }
        step("group tab: health") { health("Group", title: false) }
        for home in ["Overview", "People", "Suppliers"] {
            step("group tab: \(home) opens and is clean") {
                guard goGroup(home) else { return .fail("no \(home) tab") }
                if home == "Overview" && ids(prefix: "group-entity-").isEmpty { return .fail("no group-entity-* rows: " + tabState()) }
                return health("Group \(home)", title: false)
            }
        }
        let entity: String = groupEntity()
        step("group entity page: opens, Back returns to the picker") {
            guard !entity.isEmpty, tapID(entity, wait: 3) else { return .skip("no entity in the Group picker") }
            guard has(Self.backID, wait: 3) else { return .fail("the entity page has no Back button") }
            let h: R = health("group entity overview", title: false)
            guard tapBack() else { return .fail("Back not tappable") }
            if !has(Self.backID) && find(wait: 3, { $0.id.hasPrefix("group-entity-") }) != nil { return h }
            return .fail("Back did not return to the picker: \(signature().text)")
        }
        for name in ["Overview", "Boardroom", "Money"] {
            step("group entity page: \(name) tab opens, is selected and is clean") {
                guard openEntityTab(entity, name) else { return .skip("no \(name) tab on the entity page") }
                if !isSelected("group-tab-\(name)") { return .fail("tapped but not selected") }
                return health("group \(name)", title: false)
            }
        }
        step("group entity page: tab strip titles are not cut at the side") {
            guard openEntityTab(entity, "Overview") else { return .skip("no entity page") }
            let cut: [String] = hits().filter { $0.id.hasPrefix("group-tab-") && $0.type == .button && !$0.hScroll && ($0.frame.minX < win().minX - 1 || $0.frame.maxX > win().maxX + 1) }.map { $0.id }
            return cut.isEmpty ? .pass() : .fail("cut: " + cut.joined(separator: ","))
        }
        roundTrip("group money: Policy popup closes and keeps the page", prepare: { openEntityTab(entity, "Money") }) { tapWhere(wait: 3, search: true) { (h: Hit) -> Bool in h.type == .button && h.label.hasPrefix("Policy") } }
        roundTrip("group: Add menu opens and closes back to Overview", prepare: { goGroup("Overview") }) { tapID("group-add", search: true) }
        var board: String = ""
        step("boardroom: the quarterly review opens and Back returns to the Boardroom") {
            board = boardroomEntity()
            guard openEntityTab(board, "Boardroom"), tapWhere(wait: 4, search: true, { (h: Hit) -> Bool in h.id.hasPrefix("boardroom-review-") && h.type == .button }) else { return .fail("no one to review with on the Boardroom: \(signature().text)") }
            guard find(wait: 6, { (h: Hit) -> Bool in h.id.hasPrefix("boardroom-choice-") && h.type == .button }) != nil else { return .fail("the review talk showed no choices: \(signature().text)") }
            let raw: [String] = rawProblems("boardroom review")
            guard tapBack() else { return .fail("no Back button in the review") }
            if !isSelected("group-tab-Boardroom") { return .fail("Back did not return to the Boardroom: \(signature().text)") }
            return raw.isEmpty ? .pass() : .fail(raw.joined(separator: "; "))
        }
        step("boardroom: the review settles a direction and a budget and ends with a result") {
            if board.isEmpty { board = boardroomEntity() }
            guard openEntityTab(board, "Boardroom"), tapWhere(wait: 4, search: true, { (h: Hit) -> Bool in h.id.hasPrefix("boardroom-review-") && h.type == .button }) else { return .fail("no one to review with on the Boardroom: \(signature().text)") }
            guard tapID("boardroom-choice-dir:lean", wait: 6) else { return .fail("the review offered no direction: \(signature().text)") }
            guard tapID("boardroom-choice-bud:2", wait: 4) else { return .fail("the review offered no budget after the direction: \(signature().text)") }
            guard let settle = find(wait: 4, { (h: Hit) -> Bool in h.id == "boardroom-review-settle" && h.type == .button }) else { return .fail("the review did not offer to settle: \(signature().text)") }
            let settled: Bool = settle.enabled && tapID("boardroom-review-settle", wait: 1)
            let raw: [String] = rawProblems("boardroom review")
            guard tapBack() else { return .fail("no Back button in the review") }
            if !isSelected("group-tab-Boardroom") { return .fail("after the review the Boardroom is not showing: \(signature().text)") }
            return raw.isEmpty ? .pass(settled ? "settled" : "nothing to change") : .fail(raw.joined(separator: "; "))
        }
    }

    private func boardroomEntity() -> String {
        guard goGroup("Overview") else { return "" }
        let entities: [String] = ids(prefix: "group-entity-", wait: 4)
        for id in entities where openEntityTab(id, "Boardroom") {
            if bringIn({ (h: Hit) -> Bool in h.id.hasPrefix("boardroom-review-") && h.type == .button }, wait: 3, search: true) != nil { return id }
        }
        return entities.first ?? ""
    }

    private func openSellSection() -> Bool {
        guard openEntityTab(groupEntity(), "Money") else { return false }
        return bringIn({ (h: Hit) -> Bool in h.id == "sell-open" || h.label == "Take it off the market" }, wait: 4, search: true) != nil
    }

    func testT07_Ownership() {
        step("ownership: Owners and sales sits on the Money tab and is clean") {
            guard openEntityTab(groupEntity(), "Money") else { return .skip("no Money tab on the entity page") }
            guard bringIn({ (h: Hit) -> Bool in h.label.localizedCaseInsensitiveContains("Owners and sales") }, wait: 4) != nil else { return .fail("no 'Owners and sales' section on Money") }
            return health("ownership", title: false)
        }
        step("ownership: Sell company is offered") {
            guard openSellSection() else { return .skip("no Sell company button on Money") }
            return has("sell-open", wait: 2) ? .pass() : .fail("the company is already listed: no sell-open")
        }
        roundTrip("ownership: the Sell company sheet opens and closes back to Money", prepare: { openSellSection() && has("sell-open") }) { tapID("sell-open") }
        step("ownership: the sheet offers Offers, Bidding and Go public and a start button for each") {
            guard openSellSection(), tapID("sell-open", wait: 3), popupUp(3) else { return .skip("no Sell company sheet") }
            var problems: [String] = rawProblems("sell sheet")
            if !has("sell-percent", wait: 2) { problems.append("no share slider") }
            for method in ["Offers", "Bidding", "Go public"] {
                guard tapWhere(wait: 2, { (h: Hit) -> Bool in h.type == .button && h.label.hasPrefix(method) }) else { problems.append("no \(method) method"); continue }
                if !has("sell-go", wait: 3) { problems.append("\(method) shows no sell-go") }
            }
            closePopup()
            _ = waitPopupGone(3)
            return problems.isEmpty ? .pass() : .fail(problems.prefix(3).joined(separator: "; "))
        }
        step("ownership: Put on the market lists the company and Take it off the market clears it") {
            guard openSellSection(), tapID("sell-open", wait: 3), popupUp(3) else { return .skip("no Sell company sheet") }
            _ = tapWhere(wait: 2) { (h: Hit) -> Bool in h.type == .button && h.label.hasPrefix("Offers") }
            guard tapEnabled("sell-go", wait: 3) else { closePopup(); return .fail("sell-go is not tappable (blocked without a reason?)") }
            _ = waitPopupGone(4)
            var n = 0
            while n < 2 && popupUp(1) { closePopup(); n += 1 }
            guard bringIn({ (h: Hit) -> Bool in h.label == "Take it off the market" }, wait: 5, search: true) != nil else { return .fail("after Put on the market there is no Take it off the market: \(signature().text)") }
            let h: R = health("ownership listed", title: false)
            guard tapText("Take it off the market", wait: 2) else { return .fail("Take it off the market is not tappable") }
            return bringIn({ (h: Hit) -> Bool in h.id == "sell-open" }, wait: 5) != nil ? h : .fail("Sell company did not come back after taking it off the market")
        }
    }

    func testT06_Startups() {
        step("startups tab: opens") { goTab("Startups") ? .pass(signature().text) : .fail("no Startups tab") }
        for part in ["Yours", "Browse", "Your shares"] {
            step("startups: \(part) part opens and is clean") {
                guard goTab("Startups") else { return .fail("no Startups tab") }
                guard tapLabel(part, wait: 3) else { return .fail("no '\(part)' tab") }
                return health("startups \(part)", title: false)
            }
        }
        step("startups: Yours shows the Open a startup button") {
            guard goTab("Startups"), tapLabel("Yours", wait: 3) else { return .fail("no Yours tab") }
            return has("startups-found", wait: 3) || has("empty-startups", wait: 1) || has("startups-lock", wait: 1) ? .pass() : .fail("no Open a startup button: \(signature().text)")
        }
    }

    func testT05_SwipeBack() {
        step("swipe back: company page returns to Home") {
            guard openCompany("Caf") else { return .skip("no company on Home") }
            swipeBackFromEdge()
            return homeVisible(4) ? .pass() : .fail("an edge swipe did not return to Home (screen: \(signature().text))")
        }
        step("swipe back: company section then Back still needs one swipe") {
            guard openCompany("Caf") else { return .skip("no company on Home") }
            _ = tapID("company-tab-manage")
            swipeBackFromEdge()
            return homeVisible(4) ? .pass() : .fail("after switching section an edge swipe did not return to Home (\(signature().text))")
        }
        for name in ["Inbox", "Settings"] { phoneAppSwipe(name) }
        step("swipe back: pushed page inside an app (Bank account) returns one level") {
            guard openPhoneApp("Bank") else { return .skip("no Bank tile") }
            guard tapPrefix("bank-pick-", wait: 4) else { return .skip("no bank-pick row") }
            let inner: TourSig = signature()
            swipeBackFromEdge()
            let after: TourSig = signature()
            if after.same(inner) { return .fail("the swipe did nothing on \(inner.text)") }
            if gridUp() { return .fail("the swipe left the whole app: \(inner.text) -> grid") }
            return has("bank-pick-personal", wait: 2) ? .pass("\(inner.text) -> chooser") : .fail("not back on the chooser: \(after.text)")
        }
        step("swipe back: hiring screen returns to the Team section") {
            guard openCompany("Caf"), tapID("company-tab-team"), tapID("team-hire-workers", wait: 4) else { return .skip("hiring screen not reachable") }
            swipeBackFromEdge()
            return isSelected("company-tab-team") ? .pass() : .fail("an edge swipe did not return to Team (\(signature().text))")
        }
        phoneAppSwipe("Invest")
        step("back from Records opened on Home returns to Home") {
            guard goTab("Home"), homeVisible(4) else { return .skip("Home not shown") }
            guard tapID("home-networth", wait: 3), find(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("stats-") }) != nil else { return .skip("the net worth card did not open Records") }
            guard tapBack() else { return .fail("no Back on Records") }
            return homeVisible(4) ? .pass() : .fail("Back from Records did not return to Home (\(signature().text))")
        }
        step("the phone Home button goes to the app grid from a page inside an app") {
            guard openPhoneApp("Bank") else { return .skip("no Bank tile") }
            guard tapPrefix("bank-pick-", wait: 4) else { return .skip("no bank-pick row") }
            guard tapID("phone-home-button", wait: 3) else { return .fail("no Home button on a page inside the Bank") }
            return gridUp(3) ? .pass() : .fail("the Home button did not show the app grid (\(signature().text))")
        }
    }

    private func phoneAppSwipe(_ name: String) {
        step("swipe back: Phone app \(name) returns to the grid") {
            let start: Date = Date()
            guard openPhoneApp(name), lastOpenWhy != "pick" else { return .skip("no tile on the grid") }
            swipeBackFromEdge()
            let took: Int = Int(Date().timeIntervalSince(start))
            if !gridUp(4) { return .fail("an edge swipe did not return to the app grid (\(signature().text))") }
            return took > 90 ? .fail("the app stopped answering for minutes after opening \(name) from the grid (\(took)s)") : .pass()
        }
    }
}
