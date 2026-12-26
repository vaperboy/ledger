import XCTest

extension FeatureToursTests {

    func testT61_BackPhone() {
        step("bank: back on Loans returns to the account, back again leaves the bank") {
            guard openPhoneApp("Bank"), tapID("bank-tab-Loans", wait: 5) else { return .skip("no Bank") }
            guard tapID("back-button", wait: 5) else { return .fail("no back on Loans") }
            guard has("bank-balance", wait: 4) else { return .fail("back on Loans left the account: " + signature().text) }
            guard tapID("back-button", wait: 4) else { return .fail("no back on the account") }
            return gridUp(4) ? .pass() : .fail("back on the account did not return to the grid: " + signature().text)
        }
        step("inbox: back on News returns to the messages") {
            guard openPhoneApp("Inbox"), tapID("phone-tab-News", wait: 5) else { return .skip("no Inbox") }
            guard tapID("back-button", wait: 5) else { return .fail("no back on News") }
            guard has("inbox-filter-Needs you", wait: 4) else { return .fail("back on News left the Inbox: " + signature().text) }
            return .pass()
        }
        step("invest: back from a pitch form returns to the trades") {
            guard openPhoneApp("Invest"), tapLabel("Exchange", wait: 5), tapLabel("Pitch a venture", wait: 5) else { return .skip("no pitch door") }
            guard tapPrefix("pitch-trade-", wait: 5), has("pitch-form", wait: 4) else { return .skip("no trade to pick") }
            guard tapID("back-button", wait: 4) else { return .fail("no back on the form") }
            return has("pitch-trades", wait: 4) ? .pass() : .fail("back did not return to the trades: " + signature().text)
        }
        step("invest: back from a sell ticket returns to what to sell") {
            guard openPhoneApp("Invest"), tapID("invest-sell", wait: 5) else { return .skip("nothing to sell") }
            guard tapPrefix("invest-sell-pick-", wait: 4) else { return .skip("one holding only") }
            guard tapID("back-button", wait: 4) else { return .fail("no back on the ticket") }
            let listed: Bool = find(wait: 4) { $0.id.hasPrefix("invest-sell-pick-") } != nil
            return listed ? .pass() : .fail("back did not return to the list: " + signature().text)
        }
        step("airstay: back from a contract returns to the listing") {
            guard openPhoneApp("AirStay"), tapPrefix("stay-listing-", wait: 5) else { return .skip("no listing") }
            guard tapID("stay-contract", wait: 3, search: true) else { return .skip("this listing is not for sale on contract") }
            guard tapID("back-button", wait: 5) else { return .fail("no back on the contract") }
            return has("stay-rent", wait: 4) || has("stay-contract", wait: 2) ? .pass() : .fail("back did not return to the listing: " + signature().text)
        }
    }
}
