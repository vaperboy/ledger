import XCTest

extension FeatureToursTests {

    private func cashLine(_ h: Hit) -> Bool {
        h.id == "company-kpi-cash" || h.label == "Cash" || h.label.hasPrefix("Cash,") || h.label.hasPrefix("Balance") || h.label.hasPrefix("Loans owed")
            || h.label.hasPrefix("Bank account") || h.label.hasPrefix("Overdrawn")
    }

    func testT31_BusinessResults() {
        step("home: each business shows sales, staff and whether it is open") {
            guard goTab("Home"), bringIn({ (h: Hit) -> Bool in h.id.hasPrefix("home-company-") }, wait: 6, search: true) != nil else { return .skip("no business on Home") }
            guard let row = find(wait: 2, { (h: Hit) -> Bool in h.id.hasPrefix("home-company-") && h.type == .button }) else { return .fail("no business row button") }
            let text: String = row.label.lowercased()
            guard text.contains("sales"), text.contains("estimated profit"), text.contains("staff"), text.contains("open") || text.contains("closed") else {
                return .fail("the row does not read sales, estimated profit, staff and open state: \(row.label)")
            }
            return .pass()
        }
        var opened = false
        step("business page: opens") {
            opened = openCompany("Caf")
            return opened ? .pass() : .skip("no Cafe on Home")
        }
        step("business page: Results shows sales and estimated profit for week, month and year") {
            guard opened, tapID("company-tab-results") else { return .skip("no company / Results section") }
            for period in ["week", "month", "year"] {
                guard bringIn({ (h: Hit) -> Bool in h.id == "business-results-" + period }, wait: 4, search: true) != nil else { return .fail("no \(period) row on Results: \(signature().text)") }
            }
            guard let week = find(wait: 1, { $0.id == "business-results-week" }), week.label.localizedCaseInsensitiveContains("sales"), week.label.localizedCaseInsensitiveContains("estimated profit") else {
                return .fail("the week row does not read sales and estimated profit")
            }
            return health("business results")
        }
        for section in ["dashboard", "team", "manage", "sales", "results"] {
            step("business page: \(section) has no cash, balance, loan or bank line") {
                guard opened, tapID("company-tab-\(section)") else { return .skip("no \(section) section") }
                pause(0.5)
                guard let line = find({ self.cashLine($0) }) else { return .pass() }
                return .fail("a money line of its own on \(section): \(line.label)")
            }
        }
    }

    func testT32_HomeDebtWarning() {
        step("home: the debt warning shows while the account is in its grace period") {
            guard goTab("Home") else { return .fail("no Home") }
            guard find(wait: 6, { $0.id == "home-debt-warning" }) != nil else { return .fail("no debt warning on Home: \(signature().text)") }
            guard onScreenText("weeks left") || onScreenText("week left") else { return .fail("the warning does not say how many weeks are left") }
            return health("home debt warning")
        }
        step("home: the warning opens the bank on the loans tab") {
            guard goTab("Home"), tapID("home-debt-bank", wait: 4, search: true) else { return .skip("no bank button on the warning") }
            guard find(wait: 5, { $0.id == "bank-debt-warning" }) != nil else { return .fail("the bank does not repeat the grace warning: \(signature().text)") }
            pause(1)
            return health("bank grace warning")
        }
    }

    func testT33_BankMovementDetail() {
        step("bank: tapping a movement opens what, who and why") {
            guard openPhoneApp("Bank"), has("bank-balance", wait: 4) else { return .skip("no Bank tile") }
            guard tapID("bank-recent-0", wait: 4, search: true) else { return .skip("no movement yet: \(signature().text)") }
            guard find(wait: 4, { $0.id == "bank-tx-fields" }) != nil else { return .fail("the movement did not open: \(signature().text)") }
            guard onScreenText("Why"), onScreenText("Who") else { return .fail("the detail lacks who or why: \(signature().text)") }
            pause(1)
            return health("bank movement detail")
        }
    }

    func testT34_InvestRealData() {
        step("invest: the overview shows real figures and no dead ends") {
            guard openPhoneApp("Invest"), has("market-overview-hero", wait: 5) else { return .skip("no Invest overview: \(signature().text)") }
            for banned in ["Share unknown", "Try again", "Hire a data analyst", "Not measured"] {
                if onScreenText(banned) { return .fail("the overview still says \(banned)") }
            }
            pause(1)
            return health("invest overview")
        }
    }

    func testT36_RankAndMilestoneMoments() {
        for (event, name) in [("celebration.trophy", "milestone"), ("celebration.rank", "rank-up")] {
            step("moment: the \(name) moment shows what the player got") {
                guard goTab("Home") else { return .fail("no Home") }
                app.open(URL(string: "ledger://test/event?name=" + event)!)
                let open: XCUIElement = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
                if open.waitForExistence(timeout: 2) { open.tap() }
                guard has("moment-continue", wait: 8) else { return .fail("no \(name) moment: \(signature().text)") }
                pause(3)
                guard onScreenText("gold") || onScreenText("Gold") else { return .fail("the \(name) moment does not say the gold: \(signature().text)") }
                let result = health("\(name) moment")
                tapID("moment-continue", wait: 3)
                return result
            }
        }
    }

    func testT49_LoanMomentEveryTime() {
        func answer(_ prefix: String, wait: TimeInterval) -> Bool {
            guard let h = answerInPane({ (x: Hit) -> Bool in x.type == .button && x.label.hasPrefix(prefix) }, wait: wait) else { return false }
            return touch(h)
        }
        for round in 1...4 {
            step("loan \(round): signing always shows the approved moment and the game takes taps after it") {
                guard openPhoneApp("Bank"), tapID("bank-tab-Loans", wait: 4), tapID("bank-apply-loan", wait: 4) else { return .fail("no loan application: \(probe())") }
                guard answer("Choose an amount", wait: 25), answer("50%", wait: 6), answer("Continue", wait: 6), answer("Use ", wait: 25) else { return .fail("the talk stopped before the papers: \(signature().text)") }
                _ = answer("Bank statements", wait: 3)
                guard tapWhere(wait: 6, { $0.type == .button && $0.label.hasPrefix("Sign the loan") }), let sign = bringIn({ $0.id == "confirm-go" }, wait: 4) else { return .fail("no Sign the loan: \(signature().text)") }
                _ = tapCenter(sign)
                guard has("moment-continue", wait: 15) else { return .fail("no approved moment: \(probe())") }
                pause(2)
                tapID("moment-continue", wait: 3)
                pause(1)
                guard goTab("Home"), homeVisible(5) else { return .fail("the game takes no taps after the moment: \(probe())") }
                return .pass(probe())
            }
        }
    }

    func testT50_TaxPaidByHand() {
        step("bank: a tax bill is paid in part and then in full, by hand") {
            guard openPhoneApp("Bank"), tapID("bank-tab-Tax", wait: 4), has("bank-tax-due", wait: 4) else { return .fail("no Tax page: \(signature().text)") }
            guard has("bank-tax-bill", wait: 4) else { return .fail("the bill does not show: \(signature().text)") }
            pause(1)
            guard tapID("bank-tax-pay-part", wait: 4, search: true), tapWhere(wait: 4, { $0.type == .button && $0.label == "Half" }) else { return .fail("no way to pay part: \(signature().text)") }
            guard tapID("bank-tax-amount-pay", wait: 4) else { return .fail("half cannot be paid: \(signature().text)") }
            pause(1)
            guard has("bank-tax-bill", wait: 4) else { return .fail("paying half removed the whole bill: \(signature().text)") }
            guard tapID("bank-tax-pay", wait: 4, search: true), tapID("confirm-go", wait: 4) else { return .fail("the rest cannot be paid: \(signature().text)") }
            pause(2)
            guard !has("bank-tax-bill", wait: 2) else { return .fail("the bill is still there after paying it all: \(signature().text)") }
            return health("tax paid by hand")
        }
    }
}
