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
        h.type == .button && h.id.hasPrefix("bank-loan-")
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
            if find(wait: 1, isLoanRow) == nil { return "no loan in this game" }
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
        screen("loan-choose") { ok(tapID("chat-answer-0", wait: 6), "no loan choice") }
        screen("loan-continue") { ok(tapID("talk-send", wait: 6), "no continue button") }
        screen("fund-manager") {
            openFromHome("market:invest")
            guard tapID("invest-fund-manager") else { return "no fund manager card" }
            return ok(bringIn({ (h: Hit) -> Bool in h.id == "fund-meet" || h.id == "fund-amount" }, wait: 4, search: true) != nil, "the fund manager page is empty")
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
            _ = tapID("news-section-world", wait: 3)
            return ok(seekID("news-paper-link", drags: 14), "no paper link")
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
