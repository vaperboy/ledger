import XCTest

extension ScreenShotsTests {
    func openFromHome(_ route: String) {
        clearPopups()
        var n = 0
        while n < 4 && tapBack() { n += 1 }
        app.open(URL(string: "ledger://test/open?route=" + route)!)
        pause(1.2)
    }

    func isLoanRow(_ h: Hit) -> Bool {
        h.type == .button && h.id.hasPrefix("bank-loan-") && h.id != "bank-loan-choose" && h.id != "bank-loan-continue" && h.id != "bank-loan-sign"
    }

    func applyForLoan() -> Bool {
        guard tapID("bank-apply-loan"), tapID("bank-loan-choose"), tapID("bank-loan-continue") else { return false }
        guard let sign = hit("bank-loan-sign", wait: 3) else { return false }
        hold(sign, 1.5)
        pause(4)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        pause(1)
        return true
    }

    func testM_PhoneAndBank() {
        letter = "M"
        screen("phone-home") {
            openFromHome("phone")
            return ok(has("phone-home", wait: 6), "the phone did not open")
        }
        shotNumber = 2
        screen("bank") {
            openFromHome("bank:personal")
            return ok(has("bank-tab-Loans", wait: 6), "the Bank did not open")
        }
        screen("bank-statements") {
            openFromHome("bank:personal")
            return ok(tapID("bank-tab-Statements"), "no Statements tab")
        }
        screen("bank-loans") {
            openFromHome("bank:personal")
            guard tapID("bank-tab-Loans") else { return "no Loans tab" }
            if find(wait: 1, isLoanRow) == nil && !applyForLoan() { return "no loan and the application did not complete" }
            return ok(has("bank-apply-loan", wait: 3), "the loans list did not show")
        }
        screen("loan-sheet") {
            openFromHome("bank:personal")
            guard tapID("bank-tab-Loans") else { return "no Loans tab" }
            return ok(tapWhere(wait: 3, isLoanRow), "no loan to open")
        }
        screen("loan-apply") {
            openFromHome("bank:personal")
            guard tapID("bank-tab-Loans") else { return "no Loans tab" }
            return ok(tapID("bank-apply-loan"), "no apply button")
        }
        screen("loan-choose") { ok(tapID("bank-loan-choose"), "no loan choice") }
        screen("loan-continue") { ok(tapID("bank-loan-continue"), "no continue button") }
        screen("bank-tx-detail") {
            openFromHome("company:cafe:finances")
            guard seekID("supplier-record-purchase") else { return "no purchase row" }
            return nil
        }
        screen("fund-manager") {
            openFromHome("market:invest")
            return ok(tapID("invest-fund-manager"), "no fund manager card")
        }
        screen("statements-company") {
            openFromHome("bank:personal:statements")
            return ok(tapPrefix("bank-statement-account-company", wait: 3), "no company account on the statements")
        }
        screen("desk") {
            openFromHome("app:desk")
            return nil
        }
        screen("news") {
            openFromHome("app:news")
            return ok(has("news-app", wait: 6), "the News did not open")
        }
        screen("news-players") {
            openFromHome("app:news")
            return ok(tapID("news-section-players"), "no Players section")
        }
        screen("news-paper") {
            openFromHome("app:news")
            return ok(seekID("news-paper-link"), "no paper link")
        }
        screen("news-weather") {
            openFromHome("app:news")
            return ok(tapID("news-section-weather"), "no Weather section")
        }
        screen("rankings") {
            openFromHome("app:rankings")
            return ok(has("rankings-app", wait: 6), "the Rankings did not open")
        }
        screen("reviews") {
            openFromHome("app:competition")
            return nil
        }
        screen("abroad") {
            openFromHome("abroad:cafe")
            return nil
        }
    }

    func testM2_PhoneLocked() {
        letter = "M"
        shotNumber = 1
        screen("phone-locked") {
            openFromHome("phone")
            return ok(has("phone-home", wait: 6), "the phone did not open")
        }
    }
}
