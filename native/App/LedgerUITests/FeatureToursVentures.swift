import XCTest

extension FeatureToursTests {

    private static let ownVentureName = "Harbour Ventures"

    private func openVentureExchange() -> Bool {
        guard openPhoneApp("Invest"), tapID("market-tab-Exchange", wait: 4) else { return false }
        return has("venture-section", wait: 5)
    }

    private func ownRow() -> Hit? {
        find(wait: 2, { (h: Hit) -> Bool in h.id.hasPrefix("venture-row-") && h.label.contains(Self.ownVentureName) })
    }

    private func startVenture() -> R {
        guard tapID("venture-start", wait: 3) else { return .fail("no Start a venture button: \(signature().text)") }
        guard let field = find(wait: 3, { (h: Hit) -> Bool in h.type == .textField }) else { return .fail("the sheet has no name field: \(signature().text)") }
        _ = touch(field)
        app.typeText(Self.ownVentureName + "\n")
        attachSettledScreen("venture-start-sheet")
        guard tapID("venture-start-confirm", wait: 3) else { return .fail("no Start button: \(signature().text)") }
        pause(1)
        return ownRow() != nil ? .pass() : .fail("the new venture is not on the exchange: \(signature().text)")
    }

    private func openOwnVenture() -> R {
        guard openVentureExchange() else { return .skip("no Exchange tab with ventures") }
        if ownRow() == nil, case .fail(let why) = startVenture() { return .fail(why) }
        guard let row = ownRow() else { return .fail("no row for your venture") }
        _ = touch(row)
        return has("venture-hero", wait: 4) ? .pass() : .fail("the venture page did not open: \(signature().text)")
    }

    func testT33_VentureExchange() {
        step("exchange: the Ventures section sits on the Invest Exchange tab and reads in plain words") {
            guard openVentureExchange() else { return .skip("no Exchange tab with ventures") }
            attachSettledScreen("venture-exchange")
            return health("venture exchange")
        }
        step("exchange: start a venture, it appears in the list with its price and owners") {
            guard openVentureExchange() else { return .skip("no Exchange tab with ventures") }
            let r: R = startVenture()
            attachSettledScreen("venture-exchange-after-start")
            return r
        }
    }

    func testT34_VenturePage() {
        step("venture page: own account, owners, trade buttons and a dividend button for the board") {
            if case .fail(let why) = openOwnVenture() { return .fail(why) }
            guard has("venture-account", wait: 2), has("venture-owners", wait: 2) else { return .fail("the page lacks the account or owners: \(signature().text)") }
            guard has("venture-sell", wait: 2), has("venture-dividend", wait: 2) else { return .fail("a holder and board has no Sell shares or Pay a dividend button: \(signature().text)") }
            attachSettledScreen("venture-page")
            return health("venture page")
        }
        step("venture page: selling shares shows shares times price and settles") {
            guard tapID("venture-sell", wait: 3), has("venture-trade-total", wait: 3) else { return .fail("the sale sheet shows no total: \(signature().text)") }
            guard onScreenText("\u{00D7}") else { return .fail("the total does not read shares times price: \(signature().text)") }
            attachSettledScreen("venture-sell-sheet")
            _ = tapID("venture-trade-confirm", wait: 2)
            pause(1)
            return health("venture sale", title: false)
        }
        step("venture page: the board asks the owners for a dividend and a sole owner gets it at once") {
            guard tapID("venture-dividend", wait: 3), tapID("venture-dividend-confirm", wait: 3) else { return .fail("no dividend sheet: \(signature().text)") }
            pause(1)
            attachSettledScreen("venture-dividend-paid")
            return health("venture dividend", title: false)
        }
    }

    func testT35_VentureBuy() {
        step("venture page: buying shares from another owner shows shares times price and the stake appears") {
            guard openVentureExchange() else { return .skip("no Exchange tab with ventures") }
            guard let row = find(wait: 3, { (h: Hit) -> Bool in h.id.hasPrefix("venture-row-") && !h.label.contains(Self.ownVentureName) }) else { return .skip("no other venture to buy into") }
            _ = touch(row)
            guard tapID("venture-buy", wait: 4), has("venture-trade-total", wait: 3) else { return .fail("no Buy shares sheet: \(signature().text)") }
            guard onScreenText("\u{00D7}") else { return .fail("the total does not read shares times price: \(signature().text)") }
            attachSettledScreen("venture-buy-sheet")
            _ = tapID("venture-trade-confirm", wait: 2)
            pause(1)
            attachSettledScreen("venture-after-buy")
            return health("venture buy", title: false)
        }
    }
}
