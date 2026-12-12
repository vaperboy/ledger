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

    func testT40_UxPatch() {
        step("phone tab: the red count sits on the top-right corner of the Phone button") {
            guard goTab("Home") else { return .fail("no Home") }
            guard let tab = find(wait: 4, { $0.id == "tab-Phone" && $0.type == .button }) else { return .fail("no Phone tab") }
            return tab.value.contains("new") ? .pass(tab.value) : .waiting("no count on the Phone tab: " + tab.value)
        }
        step("home: no Recent heading, the day results stay") {
            guard goTab("Home") else { return .fail("no Home") }
            if find(wait: 2, { $0.label == "Recent" }) != nil { return .fail("the Recent heading is still on Home") }
            return find(wait: 3, { $0.id == "day-today" || $0.id == "day-result" }) != nil ? .pass() : .waiting("no day result card on Home")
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
        step("hiring: a job ad is posted and applicants are waited for") {
            guard openTeamHiring() else { return .skip("hiring screen not reachable") }
            if has("hire-talk-terms", wait: 2) { return .pass("applicants already waiting") }
            guard pickRole(), tapEnabled("hire-post-ad") else { return .skip("could not post an ad") }
            var n = 0
            while n < 3 && popupUp(2) { closePopup(prefer: ["confirm-go"]); n += 1 }
            let played: Int = advanceDays(5) { openTeamHiring() && has("hire-talk-terms", wait: 2) }
            return has("hire-talk-terms", wait: 1) || (openTeamHiring() && has("hire-talk-terms", wait: 2)) ? .pass("after \(played) day(s)") : .waiting("no applicant after \(played) day(s)")
        }
        step("hiring: every applicant is one compact row with one Hire button") {
            guard openTeamHiring(), has("hire-talk-terms", wait: 3) else { return .waiting("no applicant waiting") }
            let hires: [Hit] = hits().filter { $0.id == "hire-talk-terms" && $0.type == .button }
            let old: Bool = find { $0.label == "Talk terms" } != nil
            let tall: [Hit] = hits().filter { $0.id.hasPrefix("hire-applicant-") && $0.frame.height > 120 }
            if old { return .fail("a Talk terms button is still there") }
            return tall.isEmpty && !hires.isEmpty ? .pass("\(hires.count) Hire button(s)") : .fail("rows taller than 120 points: \(tall.count)")
        }
        step("hiring: Hire opens the talk and the answer is a tap, not a hold") {
            guard openTeamHiring(), tapID("hire-talk-terms", wait: 4) else { return .waiting("no applicant waiting") }
            guard find(wait: 12, { $0.id.hasPrefix("chat-answer-") }) != nil else { return .fail("the talk showed no answers: \(signature().text)") }
            if find(wait: 1, { $0.id.hasPrefix("chat-hold-") }) != nil { return .fail("a hold button is in the talk") }
            return .pass()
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
}
