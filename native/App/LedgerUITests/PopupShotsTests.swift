import XCTest

final class PopupShotsTests: FeatureTourCase {

    override var seedFlags: [String] {
        name.contains("testPopupsDecisions") ? ["-ui-tour-decisions", "-ui-tour-decision-confirm"] : []
    }

    private var triedPieces: Set<String> = []

    private func clearPopups() {
        var n = 0
        while n < 4 && popupUp(n == 0 ? 1 : 0.5) {
            closePopup(prefer: ["report-continue", "alarm-choice-0", "moment-continue", "alert-continue", "confirm-cancel"])
            n += 1
        }
    }

    private func popupStep(_ name: String, requiresPopup: Bool = true, clearFirst: Bool = true, _ open: @escaping () -> Bool) {
        step("popup " + name) {
            if clearFirst { clearPopups() }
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
            self.clearPopups()
            var days = 0
            var found = false
            while days < 9 && !found {
                guard self.playDay() else { break }
                days += 1
                found = self.onScreenText("or swipe up to finish") || self.find(wait: 6, { $0.label.contains("or swipe up to finish") }) != nil
                if !found { self.clearPopups() }
            }
            guard found else { return .fail("no week report after \(days) days: \(self.signature().text)") }
            self.pause(2.5)
            return self.health("week-report", title: false)
        }
        step("popup week-report-detail") {
            guard self.onScreenText("or swipe up to finish") else { return .fail("the week report is not up: \(self.signature().text)") }
            self.dragPage(-380)
            self.pause(1.5)
            return self.health("week-report-detail", title: false)
        }
    }

    func testPopupsDecisions() {
        popupStep("decision-message", requiresPopup: false) {
            guard self.openPhoneApp("Inbox") else { return false }
            _ = self.tapWhere(wait: 3, { $0.type == .button && ($0.id == "segment-Needs you" || $0.label.hasPrefix("Needs you")) })
            return self.bringIn({ $0.id == "decision-panel" }, wait: 4, search: true) != nil
        }
        popupStep("decision-confirm", clearFirst: false) {
            for _ in 0..<12 {
                guard self.tapWhere(wait: 4, search: true, { $0.type == .button && $0.id.hasPrefix("home-decision-option-") && $0.label.contains("Costs") }) else { return false }
                if self.popupUp(2) { return true }
            }
            return false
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
            guard self.has("moment-continue", wait: 12) else { return .fail("signing showed no approved moment: \(self.signature().text)") }
            self.pause(3.0)
            let money: [String] = self.allTexts().map { $0.text }.filter { $0.contains("\u{00A3}") }
            let figure: String? = money.first { $0.hasPrefix("\u{00A3}") && !$0.contains(" ") }
            let copy: String = money.first { $0.contains("lent you") } ?? ""
            if let figure, !copy.contains(figure) { return .fail("contract value \(figure) differs from the text: \(copy)") }
            return self.health("loan-approved-moment", title: false)
        }
        popupStep("store-confirm-deal") {
            guard self.goTab("Store") else { return false }
            return self.tapWhere(wait: 6, search: true, { $0.type == .button && ($0.id.hasPrefix("store-deal-") || $0.id.hasPrefix("store-season-") || $0.id == "store-banner-buy") })
        }
        popupStep("store-box-screen", requiresPopup: false) {
            guard self.goTab("Store") else { return false }
            return self.tapWhere(wait: 6, search: true, { $0.type == .button && $0.id.hasPrefix("store-box-") })
        }
        step("popup store-box-reveal") {
            guard self.tapID("box-open", wait: 4) else { return .fail("no open button on the box screen: \(self.signature().text)") }
            self.pause(2.5)
            return self.health("store-box-reveal", title: false)
        }
        popupStep("store-plan") {
            guard self.goTab("Store") else { return false }
            return self.tapWhere(wait: 6, search: true, { $0.id == "plan-plus" })
        }
    }

    func testPopupsLuxury() {
        popupStep("luxury-item") { self.openAffordablePiece() }
        step("popup luxury-moment") {
            guard let buy = self.bringIn({ $0.id == "luxury-confirm" }, wait: 4) else { return .fail("no confirm button on the item sheet: \(self.signature().text)") }
            _ = self.hold(buy, 1.8)
            guard self.has("receipt", wait: 12) else { return .fail("buying showed no receipt: \(self.signature().text)") }
            self.pause(1.3)
            guard self.has("receipt") else { return .fail("the receipt left before the picture: \(self.signature().text)") }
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
            guard self.openPhoneApp("Insurance"), self.find(wait: 6, { $0.type == .button && $0.label.contains(" a year") || $0.id.hasPrefix("atlas-policy-") || $0.id.hasPrefix("atlas-cancel-") }) != nil else { return .fail("no policy list: \(self.signature().text)") }
            self.pause(1.0)
            return self.health("insurance", title: false)
        }
        step("view profile-collection") {
            self.clearPopups()
            guard self.openAffordablePiece(), let buy = self.bringIn({ $0.id == "luxury-confirm" }, wait: 4) else { return .fail("no affordable luxury item") }
            _ = self.hold(buy, 1.8)
            _ = self.has("moment-continue", wait: 12)
            self.clearPopups()
            self.toRoot()
            guard self.openPhoneApp("Profile"), self.bringIn({ $0.id == "profile-collection" }, wait: 5, search: true) != nil else { return .fail("no Collection row on the profile: \(self.signature().text)") }
            var tries = 0
            while tries < 5, let row = self.hit("profile-collection"), row.frame.maxY > self.win().maxY - 160 {
                self.dragPage(-260)
                self.pause(0.6)
                tries += 1
            }
            self.pause(1.0)
            return self.health("profile", title: false)
        }
        step("view store-plans") {
            self.clearPopups()
            guard self.goTab("Store") else { return .fail("no Store tab") }
            var drags = 0
            while !self.has("plan-pro") && drags < 30 {
                self.dragPage(-380, x: self.win().minX + 12)
                drags += 1
            }
            guard self.tapID("plan-pro", wait: 4), self.popupUp(4) else { return .fail("no Pro plan on the Store: \(self.signature().text)") }
            self.pause(1.0)
            return self.health("store plans", title: false)
        }
    }

    func testPopupsCompany() {
        popupStep("sales-item") {
            guard self.openAnyCompany(), self.tapID("company-tab-sales") else { return false }
            return self.tapWhere(wait: 4, search: true, { $0.type == .button && $0.id.hasPrefix("sales-item-") && $0.id != "sales-item-price" })
        }
        var hiringCompany: String?
        func openHiring() -> Bool {
            if let id = hiringCompany {
                guard self.goTab("Home"), self.tapWhere(wait: 6, search: true, { $0.type == .button && $0.id == id }), self.has("company-tab-team", wait: 5), self.tapID("company-tab-team") else { return false }
                return self.tapID("team-hire-workers", wait: 4) && self.has("back-button", wait: 3)
            }
            guard self.goTab("Home"), let card = self.bringIn({ $0.type == .button && $0.id.hasPrefix("home-company-") }, wait: 6, search: true) else { return false }
            hiringCompany = card.id
            guard self.openAnyCompany(), self.tapID("company-tab-team") else { return false }
            return self.tapID("team-hire-workers", wait: 4) && self.has("back-button", wait: 3)
        }
        step("popup hire-applicant-terms") {
            self.clearPopups()
            guard openHiring() else { return .fail("no hiring screen") }
            if !self.has("hire-talk-terms", wait: 2) {
                var picked = false
                for _ in 0..<4 where !picked {
                    guard self.tapWhere(wait: 4, { $0.id.hasPrefix("hire-role-") && !$0.label.contains("filled") }) else { return .fail("no open role chip: \(self.signature().text)") }
                    self.pause(0.8)
                    picked = !self.onScreenText("Pick a role first")
                }
                guard picked else { return .fail("the role chip tap did not pick a role: \(self.signature().text)") }
                guard self.has("hire-post-ad", wait: 3), self.tapWhere(wait: 4, search: true, { $0.id == "hire-post-ad" && $0.enabled }) else { return .fail("the ad button stays off after a role is picked: \(self.signature().text)") }
                let sheet = self.signature().text
                var closes = 0
                while closes < 3 && self.popupUp(2) { self.closePopup(prefer: ["confirm-go"]); closes += 1 }
                self.pause(1.5)
                guard !self.onScreenText("No search running") else { return .fail("the ad was not posted; screen after Post the ad: \(sheet)") }
                self.pause(1.0)
                self.clearPopups()
                var days = 0
                while days < 10 && !(openHiring() && self.has("hire-talk-terms", wait: 2)) {
                    guard self.playDay() else { break }
                    days += 1
                    self.pause(1.0)
                    self.clearPopups()
                }
            }
            guard openHiring(), self.tapID("hire-talk-terms", wait: 4) else { return .fail("no applicant to talk to: \(self.signature().text)") }
            guard self.find(wait: 12, { $0.id.hasPrefix("chat-answer-") }) != nil else { return .fail("the talk shows no answers") }
            self.pause(1.0)
            return self.health("hire-applicant-terms", title: false)
        }
        step("popup hire-applicant-offer") {
            guard self.tapWhere(wait: 4, self.answer("Change the terms")) || self.tapWhere(wait: 2, self.answer("Below the rate")) else { return .fail("no terms answer in the talk") }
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
