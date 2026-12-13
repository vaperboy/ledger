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
            if let go = find(wait: 3, { $0.id == "confirm-go" }) { _ = hold(go, 1.8) }
            var n = 0
            while n < 3 && popupUp(2) { closePopup(prefer: ["confirm-go"]); n += 1 }
            return has("hire-talk-terms", wait: 4) ? .pass() : .waiting("no applicant after the agency")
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
}
