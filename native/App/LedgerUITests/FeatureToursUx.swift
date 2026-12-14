import XCTest

extension FeatureToursTests {

    private func pickRole() -> Bool {
        guard let head = find(wait: 3, { $0.label.localizedCaseInsensitiveCompare("Which role") == .orderedSame }) else { return false }
        return tapWhere(wait: 1) { $0.type == .button && $0.frame.minY > head.frame.maxY && $0.frame.minY < head.frame.maxY + 160 && !$0.label.isEmpty }
    }

    private func openTeamHiring() -> Bool {
        guard openCompany("Caf"), tapID("company-tab-team") else { return false }
        return tapID("team-hire-workers", wait: 4) && has("back-button", wait: 3)
    }

    func testT41_PhoneAppTitles() {
        step("badges: the red bubble sits on the corner of a Home round button and a Phone app icon") {
            guard goTab("Home") else { return .fail("no Home") }
            pause(1)
            attachSettledScreen("badge home round buttons")
            guard goTab("Phone") else { return .fail("no Phone") }
            pause(1)
            attachSettledScreen("badge phone app icons")
            return .pass()
        }
        step("phone apps: titles show in full on one line") {
            var problems: [String] = []
            for app in ["Profile", "Luxury", "Insurance", "Marketplace"] {
                guard goTab("Phone"), openPhoneApp(app) else { continue }
                attachSettledScreen("phone app " + app)
                if find(wait: 2, { $0.label.uppercased() == "PHONE" && $0.type == .staticText }) != nil { problems.append(app + " still shows the PHONE label") }
                if find(wait: 2, { $0.label == app && $0.type == .staticText }) == nil { problems.append(app + " title is not shown in full") }
            }
            return problems.isEmpty ? .pass() : .fail(problems.joined(separator: "; "))
        }
    }

    func testT40_UxPatch() {
        step("phone tab: the red count sits on the top-right corner of the Phone button") {
            guard goTab("Home") else { return .fail("no Home") }
            guard let tab = find(wait: 4, { $0.id == "tab-Phone" && $0.type == .button }) else { return .fail("no Phone tab") }
            attachSettledScreen("home header")
            return tab.value.contains("new") ? .pass(tab.value) : .waiting("no count on the Phone tab: " + tab.value)
        }
        step("business page: the Team section has one Manager row") {
            guard openCompany("Caf"), tapID("company-tab-team") else { return .skip("no company / Team section") }
            guard find(wait: 4, { $0.id == "manager-row" }) != nil else { return .fail("no Manager row on the Team section: \(signature().text)") }
            let rows: Int = hits().filter { $0.id == "manager-row" }.count
            let old: Bool = find { $0.id == "team-manager" } != nil
            return rows == 1 && !old ? .pass() : .fail("\(rows) Manager rows, old manager tile shown: \(old)")
        }
        step("business page: the Manager row opens the manager and closes again") {
            guard openCompany("Caf"), tapID("company-tab-team"), tapID("manager-row", wait: 4) else { return .skip("no Manager row") }
            guard popupUp(3) else { return .fail("the Manager row opened nothing: \(signature().text)") }
            let raw: [String] = rawProblems("manager sheet")
            closePopup()
            return waitPopupGone(3) && raw.isEmpty ? .pass() : .fail(raw.isEmpty ? "the manager sheet did not close" : raw.joined(separator: "; "))
        }
        step("hiring: the manager search lists compact rows with one Hire button each") {
            guard openCompany("Caf"), tapID("company-tab-team"), tapID("manager-row", wait: 4) else { return .skip("no Manager row") }
            guard tapID("manager-search", wait: 4, search: true) else { return .skip("no manager search in the sheet") }
            guard bringIn({ $0.id == "hire-talk-terms" }, wait: 5, search: true) != nil else { return .fail("the search showed no Hire button: \(signature().text)") }
            if find(wait: 1, { $0.label == "Talk terms" }) != nil { return .fail("a Talk terms button is still there") }
            return .pass()
        }
        step("hiring: the agency brings applicants at once") {
            guard openTeamHiring() else { return .skip("hiring screen not reachable") }
            if has("hire-talk-terms", wait: 2) { return .pass("applicants already waiting") }
            guard tapID("segment-Agency", wait: 3) || tapLabel("Agency"), pickRole(), tapEnabled("hire-engage-agency") else { return .skip("could not engage the agency") }
            if let go = find(wait: 3, { $0.id == "confirm-open" }) { _ = hold(go, 0.1) }
            var n = 0
            while n < 3 && popupUp(2) { closePopup(prefer: ["confirm-go"]); n += 1 }
            return has("hire-talk-terms", wait: 4) ? .pass() : .waiting("no applicant after the agency")
        }
        step("hiring: every applicant is one compact row with one Hire button") {
            guard openTeamHiring(), has("hire-talk-terms", wait: 3) else { return .waiting("no applicant waiting") }
            let hires: [Hit] = hits().filter { $0.id == "hire-talk-terms" && $0.type == .button }
            let old: Bool = find { $0.label == "Talk terms" } != nil
            let tall: [Hit] = hits().filter { $0.id.hasPrefix("hire-applicant-") && $0.frame.height > 125 }
            if old { return .fail("a Talk terms button is still there") }
            let tallest: Int = Int(hits().filter { $0.id.hasPrefix("hire-applicant-") }.map { $0.frame.height }.max() ?? 0)
            attachSettledScreen("hiring applicant rows at scroll top")
            for _ in 0..<3 { app.swipeUp(velocity: .fast) }
            attachSettledScreen("hiring applicant rows scrolled to the end")
            return tall.isEmpty && !hires.isEmpty ? .pass("\(hires.count) Hire button(s), tallest row \(tallest)") : .fail("rows taller than 125 points: \(tall.count), tallest \(tallest)")
        }
        step("hiring: Hire opens the talk and the answer is a tap, not a hold") {
            guard openTeamHiring(), tapID("hire-talk-terms", wait: 4) else { return .waiting("no applicant waiting") }
            guard find(wait: 12, { $0.id.hasPrefix("chat-answer-") }) != nil else { return .fail("the talk showed no answers: \(signature().text)") }
            if find(wait: 1, { $0.id.hasPrefix("chat-hold-") }) != nil { return .fail("a hold button is in the talk") }
            attachSettledScreen("hiring talk answers")
            let tall: [Hit] = hits().filter { $0.id.hasPrefix("chat-answer-") && $0.frame.height > 80 }
            return tall.isEmpty ? .pass() : .fail("answer cards taller than 80 points: \(tall.count)")
        }
        step("home: no Recent heading and the day result stays after a day has been played") {
            _ = advanceDays(1)
            guard goTab("Home") else { return .fail("no Home") }
            if find(wait: 2, { $0.label == "Recent" }) != nil { return .fail("the Recent heading is still on Home") }
            return bringIn({ $0.id == "day-manager" || $0.id == "day-today" || $0.id == "day-result" }, wait: 4, search: true) != nil ? .pass() : .fail("no day result card on Home: \(signature().text)")
        }
        let entity: String = groupEntity()
        step("group business page: the Overview shows the info list, no Brand card") {
            guard !entity.isEmpty, tapID(entity, wait: 3) else { return .skip("no entity in the Group picker") }
            guard find(wait: 4, { $0.id == "entity-info" }) != nil else { return .fail("no info list on the Overview: \(signature().text)") }
            if find(wait: 1, { $0.label.hasPrefix("Brand") }) != nil { return .fail("Brand is still shown on the Overview") }
            return .pass()
        }
        step("group business page: one Manager row among the people") {
            guard !entity.isEmpty, goGroup("Overview"), tapID(entity, wait: 3) else { return .skip("no entity page") }
            guard bringIn({ $0.id == "manager-row" }, wait: 3, search: true) != nil else { return .fail("no Manager row on the business page: \(signature().text)") }
            return hits().filter { $0.id == "manager-row" }.count == 1 ? .pass() : .fail("more than one Manager row")
        }
    }

    private func dragAcross(from: CGVector, to: CGVector) {
        let w: CGRect = win()
        let o: XCUICoordinate = app.coordinate(withNormalizedOffset: .zero)
        let start: XCUICoordinate = o.withOffset(CGVector(dx: w.minX + w.width * from.dx, dy: w.minY + w.height * from.dy))
        let stop: XCUICoordinate = o.withOffset(CGVector(dx: w.minX + w.width * to.dx, dy: w.minY + w.height * to.dy))
        start.press(forDuration: 0.05, thenDragTo: stop, withVelocity: .default, thenHoldForDuration: 0)
        pause(1)
    }

    private func answerCardsAreCompact(_ shot: String) -> R {
        guard find(wait: 14, { $0.id.hasPrefix("chat-answer-") }) != nil else { return .fail("the talk showed no answers: \(signature().text)") }
        attachSettledScreen(shot)
        let cards: [Hit] = hits().filter { $0.id.hasPrefix("chat-answer-") }
        let tall: [Hit] = cards.filter { $0.frame.height > 72 }
        let small: [Hit] = cards.filter { $0.frame.height < 44 }
        if !tall.isEmpty { return .fail("\(tall.count) answer card(s) taller than 72 points") }
        if !small.isEmpty { return .fail("\(small.count) answer card(s) under the 44 point touch size") }
        let w: CGRect = win()
        let top: CGFloat = cards.map { $0.frame.minY }.min() ?? w.maxY
        if top < w.minY + w.height * 0.6 { return .fail("the answers start at \(Int(top)) of \(Int(w.height)) points: they cover more than a third of the screen") }
        let said: [Hit] = hits().filter { $0.label.contains(" says: ") && $0.frame.height > 0 }
        if let last = said.max(by: { $0.frame.maxY < $1.frame.maxY }), last.frame.maxY > top { return .fail("the last message ends at \(Int(last.frame.maxY)) under the answers at \(Int(top))") }
        return .pass("\(cards.count) compact answers")
    }

    func testT41_UxPatch3() {
        step("discussion: the hiring talk shows compact answer cards") {
            guard openTeamHiring() else { return .skip("hiring screen not reachable") }
            if !has("hire-talk-terms", wait: 2) {
                guard tapID("segment-Agency", wait: 3) || tapLabel("Agency"), pickRole(), tapEnabled("hire-engage-agency") else { return .skip("could not engage the agency") }
                if let go = find(wait: 3, { $0.id == "confirm-open" }) { _ = hold(go, 0.1) }
                var n = 0
                while n < 3 && popupUp(2) { closePopup(prefer: ["confirm-go"]); n += 1 }
            }
            guard tapID("hire-talk-terms", wait: 5) else { return .skip("no applicant after the agency") }
            return answerCardsAreCompact("ux3-hiring-talk")
        }
        step("discussion: the loan talk stays in the Bank with compact answers") {
            guard openPhoneApp("Bank"), tapID("bank-tab-Loans", wait: 4), tapID("bank-apply-loan", wait: 4) else { return .skip("no loan button") }
            let r: R = answerCardsAreCompact("ux3-loan-talk")
            if has("company-tab-team") { return .fail("the loan talk left the Bank for a business page") }
            return r
        }
        step("bank: opens straight on the account") {
            guard openPhoneApp("Bank") else { return .skip("no Bank tile") }
            guard has("bank-tab-Account", wait: 4), has("bank-balance", wait: 3) else { return .fail("the Bank did not open on the account: \(signature().text)") }
            if !ids(prefix: "bank-pick-").isEmpty { return .fail("a landing row is still there") }
            attachSettledScreen("ux3-bank-account")
            return .pass()
        }
        step("insurance: a business policy is handled inside the Insurance app") {
            guard openPhoneApp("Insurance"), tapPrefix("atlas-policy-", wait: 5) else { return .skip("no policy card") }
            attachSettledScreen("ux3-insurance-policy")
            if has("atlas-no-insurer", wait: 1) {
                guard tapText("Choose an insurer", wait: 3) else { return .fail("no Choose an insurer button") }
                pause(1)
                attachSettledScreen("ux3-insurance-insurer")
            }
            if has("company-tab-team") || has("company-tab-manage") { return .fail("the Insurance app left for a business page") }
            closePopup()
            guard bringIn({ $0.label == "Law firm" }, wait: 4, search: true) != nil else { return .fail("the Insurance app shows no Law firm section: \(signature().text)") }
            attachSettledScreen("ux3-insurance-protection")
            return has("atlas-home", wait: 2) || has("atlas-protection", wait: 2) || onScreenText("Cyber") ? .pass() : .fail("not on the Insurance app: \(signature().text)")
        }
        step("manage: the company screen has no Protection card") {
            guard openCompany("Caf"), tapID("company-tab-manage") else { return .skip("no company / Manage section") }
            return has("manage-protection", wait: 1) ? .fail("Protection is still on the company screen") : .pass()
        }
        step("inbox: opens on All with the filters as chips") {
            guard openPhoneApp("Inbox") else { return .skip("Inbox not opened") }
            guard let all = find(wait: 4, { $0.type == .button && ($0.id == "segment-All" || $0.label == "All" || $0.label.hasPrefix("All,")) }) else { return .fail("no All chip") }
            attachSettledScreen("ux3-inbox-all")
            return all.selected || all.value.contains("selected") || all.label.contains("selected") ? .pass() : .fail("All is not selected on opening: \(all.label) \(all.value)")
        }
        step("gestures: a downward drag does not close an app, the edge swipe goes back") {
            guard openPhoneApp("Bank"), tapID("bank-tab-Loans", wait: 4), tapID("bank-apply-loan", wait: 4) else { return .skip("no page inside the Bank") }
            dragAcross(from: CGVector(dx: 0.5, dy: 0.25), to: CGVector(dx: 0.5, dy: 0.85))
            if gridUp() || !has("back-button", wait: 1) { return .fail("a downward drag left the page: \(signature().text)") }
            dragAcross(from: CGVector(dx: 0.3, dy: 0.25), to: CGVector(dx: 0.8, dy: 0.8))
            if gridUp() || !has("back-button", wait: 1) { return .fail("a diagonal drag left the page: \(signature().text)") }
            attachSettledScreen("ux3-after-drag")
            swipeBackFromEdge()
            return has("bank-tab-Loans", wait: 3) && !gridUp() ? .pass() : .fail("the edge swipe did not go back one level: \(signature().text)")
        }
    }
}
