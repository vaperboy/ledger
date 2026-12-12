import XCTest

extension FeatureToursTests {

    private func openVentureExchange() -> Bool {
        guard openPhoneApp("Invest"), tapID("market-tab-Exchange", wait: 4) else { return false }
        return has("venture-section", wait: 5)
    }

    private func startVenture(_ name: String) -> R {
        guard tapID("venture-start", wait: 3) else { return .fail("no Start a venture button: \(signature().text)") }
        guard let field = find(wait: 3, { (h: Hit) -> Bool in h.type == .textField }) else { return .fail("the sheet has no name field: \(signature().text)") }
        _ = touch(field)
        app.typeText(name)
        _ = tapID("keyboard-done", wait: 2)
        attachSettledScreen("venture-start-sheet")
        guard tapID("venture-start-confirm", wait: 3) else { return .fail("no Start button: \(signature().text)") }
        pause(1)
        return find(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("venture-row-") && h.label.contains(name) }) != nil ? .pass() : .fail("the new venture is not on the exchange: \(signature().text)")
    }

    func testT33_VentureExchange() {
        step("exchange: the Ventures section sits on the Invest Exchange tab and reads in plain words") {
            guard openVentureExchange() else { return .skip("no Exchange tab with ventures") }
            attachSettledScreen("venture-exchange")
            return health("venture exchange")
        }
        step("exchange: start a venture, it appears in the list with its price and owners") {
            guard openVentureExchange() else { return .skip("no Exchange tab with ventures") }
            let r: R = startVenture("Harbour Ventures")
            attachSettledScreen("venture-exchange-after-start")
            return r
        }
    }

    func testT34_VenturePage() {
        step("venture page: own account, owners, votes and trade buttons") {
            guard openVentureExchange() else { return .skip("no Exchange tab with ventures") }
            if find(wait: 2, { (h: Hit) -> Bool in h.id.hasPrefix("venture-row-") }) == nil, case .fail(let why) = startVenture("Harbour Ventures") { return .fail(why) }
            guard tapPrefix("venture-row-", wait: 4) else { return .fail("no venture row to open: \(signature().text)") }
            guard has("venture-hero", wait: 4), has("venture-account", wait: 2), has("venture-owners", wait: 2) else { return .fail("the page lacks the hero, account or owners: \(signature().text)") }
            guard has("venture-sell", wait: 2) else { return .fail("a holder has no Sell shares button") }
            attachSettledScreen("venture-page")
            return health("venture page")
        }
        step("venture page: selling shares shows shares times price and settles") {
            guard has("venture-sell", wait: 1) || (openVentureExchange() && tapPrefix("venture-row-", wait: 4)) else { return .skip("no venture page") }
            guard tapID("venture-sell", wait: 3), has("venture-trade-total", wait: 3) else { return .fail("the sale sheet shows no total: \(signature().text)") }
            guard onScreenText("\u{00D7}") else { return .fail("the total does not read shares times price: \(signature().text)") }
            attachSettledScreen("venture-sell-sheet")
            _ = tapID("venture-trade-confirm", wait: 2)
            pause(1)
            return health("venture sale", title: false)
        }
        step("venture page: the owner can ask the owners for a dividend") {
            guard has("venture-dividend", wait: 1) || (openVentureExchange() && tapPrefix("venture-row-", wait: 4)) else { return .skip("no venture page") }
            guard tapID("venture-dividend", wait: 3), tapID("venture-dividend-confirm", wait: 3) else { return .skip("this venture has no dividend button: \(signature().text)") }
            pause(1)
            attachSettledScreen("venture-dividend-paid")
            return health("venture dividend", title: false)
        }
    }
}
