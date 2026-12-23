import XCTest

final class PopupShotsTests: FeatureTourCase {

    override var seedFlags: [String] {
        ["-ui-probe"] + (name.contains("testPopupsDecisions") ? ["-ui-tour-decisions"] : [])
    }

    private var triedPieces: Set<String> = []

    private func clearPopups() {
        var n = 0
        while n < 12 && popupUp(n == 0 ? 1 : 0.5) {
            closePopup(prefer: ["report-continue", "alarm-choice-0", "moment-continue", "alert-continue", "confirm-cancel", "store-celebrate-done"])
            n += 1
        }
    }

    private func popupStep(_ name: String, requiresPopup: Bool = true, _ open: @escaping () -> Bool) {
        step("popup " + name) {
            clearPopups()
            guard open() else { return .fail("could not reach the pop-up") }
            if requiresPopup { guard popupUp(4) else { return .fail("no pop-up on screen: \(signature().text)") } }
            pause(1.2)
            return health(name, title: false)
        }
    }

    private func playDay() -> Bool {
        guard goTab("Home"), tapID("next-day", wait: 4) else { return false }
        return true
    }

    private func playDayToReport() -> Bool {
        guard playDay() else { return false }
        let end: Date = Date().addingTimeInterval(75)
        while Date() < end {
            if has("report-continue") { return true }
            if has("alarm-choice-0") { closePopup(prefer: ["alarm-choice-0"]) }
            pause(0.5)
        }
        return false
    }

    private func tapDownTheStore(_ pred: (Hit) -> Bool) -> Bool {
        guard goTab("Store") else { return false }
        var drags = 0
        while drags < 40 {
            if let h = find(pred), h.frame.midY > win().minY + 100, h.frame.midY < win().maxY - 120 { break }
            dragPage(-300, x: win().minX + 12)
            drags += 1
        }
        return tapWhere(wait: 3, pred)
    }

    private func buyAffordablePiece(_ buy: Hit) -> Bool {
        _ = hold(buy, 1.8)
        return has("receipt", wait: 12)
    }

    private func waitReceiptGone() {
        let end: Date = Date().addingTimeInterval(12)
        while Date() < end && has("receipt") { pause(0.5) }
    }

    private func openAnyCompany() -> Bool {
        guard goTab("Home") else { return false }
        guard tapWhere(wait: 6, search: true, { $0.type == .button && $0.id.hasPrefix("home-company-") }) else { return false }
        return has("company-tab-team", wait: 5)
    }

    private func openAffordablePiece() -> Bool {
        guard openPhoneApp("Luxury") else { return false }
        for _ in 0..<10 {
            clearPopups()
            let isPiece: (Hit) -> Bool = { (h: Hit) -> Bool in h.type == .button && (h.id == "luxury-hero" || h.id.hasPrefix("luxury-piece-")) && !self.triedPieces.contains(h.id) }
            guard let piece = bringIn(isPiece, wait: 4, search: true) else { return false }
            triedPieces.insert(piece.id)
            guard touch(piece), let buy = bringIn({ $0.id == "luxury-confirm" }, wait: 4) else { continue }
            if buy.enabled { return true }
            closePopup()
        }
        return false
    }

    private func answer(_ title: String) -> (Hit) -> Bool {
        { (h: Hit) -> Bool in h.type == .button && h.id.hasPrefix("chat-answer-") && h.label.hasPrefix(title) }
    }

    func testPopupsDays() {
        popupStep("day-result") { self.playDay() && self.find(wait: 6, { $0.id == "report-continue" || $0.id == "day-result" || $0.id == "popup-card" }) != nil }
        step("popup week-report") {
            var days = 0
            var found = false
            while days < 9 && !found {
                self.clearPopups()
                guard self.playDayToReport() else { break }
                days += 1
                found = self.has("period-report", wait: 2)
            }
            guard found else { return .fail("no week report after \(days) days: \(self.signature().text)") }
            self.pause(2.0)
            return self.health("week-report", title: false)
        }
        step("popup week-report-detail") {
            guard self.has("recap-day", wait: 4) else { return .fail("the week report has no day table: \(self.signature().text)") }
            self.dragPage(-300)
            guard self.has("period-report", wait: 2) else { return .fail("scrolling the week report closed it: \(self.signature().text)") }
            return self.health("week-report-detail", title: false)
        }
    }

    func testPopupsDecisions() {
        popupStep("decision-message") {
            guard self.openPhoneApp("Inbox") else { return false }
            _ = self.tapWhere(wait: 3, { $0.type == .button && ($0.id == "segment-Needs you" || $0.label.hasPrefix("Needs you")) })
            return self.tapWhere(wait: 4, search: true, { $0.id == "inbox-row" })
        }
        popupStep("decision-confirm") {
            guard self.openPhoneApp("Inbox") else { return false }
            _ = self.tapWhere(wait: 3, { $0.type == .button && ($0.id == "segment-Needs you" || $0.label.hasPrefix("Needs you")) })
            return self.tapWhere(wait: 4, search: true, { $0.type == .button && $0.id == "inbox-inline-option" && $0.label.hasPrefix("Payment plan") })
                && self.has("confirm-go", wait: 4)
        }
    }

    func testPopupsMoney() {
        func openLoans() -> Bool {
            guard self.openPhoneApp("Bank"), self.has("bank-tab-Account", wait: 4) else { return false }
            return self.tapWhere(wait: 3) { $0.type == .button && ($0.label == "Loans" || $0.label.hasPrefix("Loans,") || $0.label.hasPrefix("Loans ")) && $0.frame.minY < self.win().minY + 260 }
        }
        func pick(_ prefix: String, wait: TimeInterval = 20) -> Bool {
            guard let h = self.answerInPane({ (x: Hit) -> Bool in x.type == .button && x.label.hasPrefix(prefix) }, wait: wait) else { return false }
            return self.touch(h)
        }
        popupStep("loan-1-offer", requiresPopup: false) { openLoans() && self.tapID("bank-apply-loan", wait: 3) && self.find(wait: 25, { $0.id.hasPrefix("chat-answer-") }) != nil }
        popupStep("loan-2-amount", requiresPopup: false) { pick("Choose an amount") && self.find(wait: 6, { $0.type == .button && $0.label.hasPrefix("50%") }) != nil }
        popupStep("loan-3-agreement", requiresPopup: false) { pick("50%", wait: 4) && pick("Continue", wait: 4) && pick("Use ", wait: 25) }
        step("popup loan-4-papers") {
            if self.find(wait: 3, { $0.type == .button && $0.label.hasPrefix("Bank statements") }) != nil { _ = pick("Bank statements", wait: 3) }
            var papers = 0
            while papers < 3 && self.find({ $0.type == .button && $0.label.hasPrefix("Sign the loan") }) == nil {
                guard self.find(wait: 3, { $0.id.hasPrefix("chat-answer-") && $0.type == .button }) != nil else { break }
                let answers: [Hit] = self.hits().filter { $0.id.hasPrefix("chat-answer-") && $0.type == .button }
                    .sorted { (a: Hit, b: Hit) -> Bool in (Int(a.id.dropFirst(12)) ?? 0) < (Int(b.id.dropFirst(12)) ?? 0) }
                guard let strongest = answers.last, self.tapID(strongest.id) else { break }
                papers += 1
                self.pause(0.6)
            }
            guard self.tapWhere(wait: 3, { $0.type == .button && $0.label.hasPrefix("Sign the loan") }) else { return .fail("no Sign the loan: \(self.signature().text)") }
            self.pause(1.0)
            return self.health("loan-4-papers", title: false)
        }
        step("popup loan-5-approved-moment") {
            guard let sign = self.bringIn({ $0.id == "confirm-go" }, wait: 3) else { return .fail("no confirm card to sign") }
            _ = self.tapCenter(sign)
            guard self.has("moment-continue", wait: 12) else { return .fail("signing showed no approved moment: \(self.probe()) \(self.signature().text)") }
            self.pause(3.0)
            return self.health("loan-approved-moment", title: false)
        }
        step("popup store-confirm-deal") {
            self.clearPopups()
            guard self.goTab("Store"), self.tapWhere(wait: 6, search: true, { $0.type == .button && ($0.id.hasPrefix("store-deal-") || $0.id.hasPrefix("store-season-") || $0.id == "store-banner-buy") }) else { return .fail("no deal to buy: \(self.signature().text)") }
            guard self.find(wait: 8, { $0.id == "confirm-go" || $0.id == "store-celebrate-done" || $0.id == "popup-card" }) != nil else { return .fail("buying a deal showed no confirm card and no celebration: \(self.signature().text)") }
            self.pause(1.2)
            return self.health("store-confirm-deal", title: false)
        }
        step("popup store-box-page") {
            self.clearPopups()
            guard self.tapDownTheStore({ $0.type == .button && $0.id.hasPrefix("store-box-") }) else { return .fail("no box on the Store: \(self.signature().text)") }
            guard self.find(wait: 4, { $0.id == "box-open" || $0.id == "box-xray" }) != nil else { return .fail("the box tile opened no box page: \(self.signature().text)") }
            self.pause(1.0)
            let result: R = self.health("store-box-page", title: false)
            self.toRoot()
            return result
        }
        popupStep("store-plan") { self.tapDownTheStore({ $0.id == "plan-plus" }) }
    }

    func testPopupsLuxury() {
        popupStep("luxury-item") { self.openAffordablePiece() }
        step("popup luxury-receipt") {
            guard let buy = self.bringIn({ $0.id == "luxury-confirm" }, wait: 4) else { return .fail("no confirm button on the item sheet: \(self.signature().text)") }
            guard self.buyAffordablePiece(buy) else { return .fail("buying showed no receipt: \(self.signature().text)") }
            self.pause(0.6)
            return self.health("luxury-receipt", title: false)
        }
        popupStep("luxury-inspect") {
            self.clearPopups()
            guard self.openPhoneApp("Luxury"), self.tapID("luxury-tab-vault", wait: 4) else { return false }
            return self.tapWhere(wait: 4, search: true, { $0.type == .button && $0.id.hasPrefix("luxury-inspect-") && $0.id != "luxury-inspect-sheet" })
        }
    }

    func testPopupsChanges() {
        step("view insurance-one-list") {
            self.clearPopups()
            guard self.openPhoneApp("Insurance"), self.find(wait: 6, { $0.id.hasPrefix("atlas-policy-") || $0.id.hasPrefix("atlas-cancel-") }) != nil else { return .fail("no policy list: \(self.signature().text)") }
            self.pause(1.0)
            return self.health("insurance", title: false)
        }
        step("view profile-collection") {
            self.clearPopups()
            guard self.openAffordablePiece(), let buy = self.bringIn({ $0.id == "luxury-confirm" }, wait: 4) else { return .fail("no affordable luxury item") }
            _ = self.buyAffordablePiece(buy)
            self.waitReceiptGone()
            self.clearPopups()
            self.toRoot()
            guard self.openPhoneApp("Profile"), self.bringIn({ $0.id == "profile-collection" }, wait: 5, search: true) != nil else { return .fail("no Collection row on the profile: \(self.signature().text)") }
            self.pause(1.0)
            return self.health("profile", title: false)
        }
        step("view store-plans") {
            self.clearPopups()
            guard self.tapDownTheStore({ $0.id == "plan-pro" }), self.popupUp(4) else { return .fail("no Pro plan on the Store: \(self.signature().text)") }
            self.pause(1.0)
            return self.health("store plans", title: false)
        }
    }

    func testPopupsCompany() {
        popupStep("sales-item") {
            guard self.openAnyCompany(), self.tapID("company-tab-sales") else { return false }
            return self.tapWhere(wait: 4, search: true, { $0.type == .button && $0.id.hasPrefix("sales-item-") && $0.id != "sales-item-price" })
        }
        func openHiring() -> Bool {
            guard self.openAnyCompany(), self.tapID("company-tab-team") else { return false }
            return self.tapID("team-hire-workers", wait: 4) && self.has("back-button", wait: 3)
        }
        step("popup hire-applicant-terms") {
            self.clearPopups()
            guard openHiring() else { return .fail("no hiring screen") }
            if !self.has("hire-talk-terms", wait: 2) {
                _ = self.tapWhere(wait: 3, { $0.type == .button && $0.id.hasPrefix("hire-role-") })
                _ = self.tapEnabled("hire-post-ad", wait: 3)
                if self.has("confirm-go", wait: 3) { self.closePopup(prefer: ["confirm-go"]) }
                self.clearPopups()
                var days = 0
                while days < 5 && !(openHiring() && self.has("hire-talk-terms", wait: 2)) {
                    guard self.playDayToReport() else { break }
                    days += 1
                    self.clearPopups()
                }
            }
            guard openHiring(), self.tapID("hire-talk-terms", wait: 4) else { return .fail("no applicant to talk to: \(self.signature().text)") }
            guard self.find(wait: 12, { $0.id.hasPrefix("chat-answer-") }) != nil else { return .fail("the talk shows no answers") }
            self.pause(1.0)
            return self.health("hire-applicant-terms", title: false)
        }
        step("popup hire-applicant-offer") {
            guard self.tapWhere(wait: 4, self.answer("Change the terms")) || self.tapWhere(wait: 2, self.answer("The going rate")) else { return .fail("no terms answer in the talk") }
            self.pause(1.2)
            return self.health("hire-applicant-offer", title: false)
        }
    }

    func testPopupsInfo() {
        popupStep("info") {
            guard self.openPhoneApp("Luxury") else { return false }
            return self.tapWhere(wait: 4, { $0.type == .button && $0.label == "What this app does" })
        }
    }
}
