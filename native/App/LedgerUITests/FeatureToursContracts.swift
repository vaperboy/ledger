import XCTest

extension FeatureToursTests {

    private func drawSignature() -> Bool {
        guard let pad = bringIn({ (h: Hit) -> Bool in h.id == "signature-pad" }, wait: 4, search: true) else { return false }
        let origin: XCUICoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let from: XCUICoordinate = origin.withOffset(CGVector(dx: pad.frame.minX + pad.frame.width * 0.15, dy: pad.frame.midY - 20))
        let to: XCUICoordinate = origin.withOffset(CGVector(dx: pad.frame.minX + pad.frame.width * 0.85, dy: pad.frame.midY + 20))
        from.press(forDuration: 0.05, thenDragTo: to)
        pause(0.4)
        return true
    }

    func testT46_ContractSign() {
        step("contract: the plot goes from the land map to the contract") {
            guard goTab("Map"), openMapPanel(), tapID("build-buy-plot", wait: 6) else { return .fail("Buy land did not open") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "plot-district-Outskirts" }, wait: 6, search: true) != nil else { return .fail("no districts") }
            _ = tapID("plot-district-Outskirts", search: true)
            guard tapID("plot-continue", wait: 3, search: true), tapID("plot-read", wait: 6, search: true) else { return .fail("no way to the contract") }
            guard find(wait: 8, { (h: Hit) -> Bool in h.id == "contract-continue" }) != nil, has("contract-costs", wait: 3) else { return .fail("no contract details: " + signature().text) }
            return health("contract details")
        }
        step("contract: the sign button waits for a drawn signature") {
            guard tapID("contract-continue", wait: 3, search: true) else { return .fail("no Go to signing") }
            guard let sign = find(wait: 6, { (h: Hit) -> Bool in h.id == "contract-sign" }) else { return .fail("no signing sheet: " + signature().text) }
            if sign.enabled { return .fail("the sign button is on before anything is drawn") }
            guard drawSignature() else { return .fail("no signature box") }
            guard let drawn = find(wait: 4, { (h: Hit) -> Bool in h.id == "contract-sign" }), drawn.enabled else { return .fail("the sign button stayed off after drawing") }
            return health("signing sheet")
        }
        step("contract: an edge swipe on the signing step goes back to the details") {
            swipeBackFromEdge()
            pause(1)
            guard find(wait: 4, { (h: Hit) -> Bool in h.id == "contract-continue" }) != nil, has("contract-costs", wait: 3) else { return .fail("the swipe left the flow: " + signature().text) }
            guard tapID("contract-continue", wait: 3, search: true), find(wait: 6, { (h: Hit) -> Bool in h.id == "contract-sign" }) != nil else { return .fail("no signing sheet after the swipe") }
            guard drawSignature() else { return .fail("no signature box") }
            return health("signing sheet again")
        }
        step("contract: signing opens the payment agreement with the signature") {
            guard tapID("contract-sign", wait: 3, search: true) else { return .fail("could not sign") }
            guard find(wait: 12, { (h: Hit) -> Bool in h.id == "contract-status" }) != nil else { return .fail("the agreement did not open: " + signature().text) }
            guard bringIn({ (h: Hit) -> Bool in h.id == "contract-signature" }, wait: 4, search: true) != nil else { return .fail("the signature is not shown") }
            return health("payment agreement")
        }
        step("contract: paying extra lowers what is left") {
            guard let before = bringIn({ (h: Hit) -> Bool in h.id == "contract-status" }, wait: 4, search: true)?.label else { return .fail("no status") }
            guard tapID("contract-pay-extra", wait: 4, search: true) else { return .fail("no pay button") }
            pause(1)
            guard let after = bringIn({ (h: Hit) -> Bool in h.id == "contract-status" }, wait: 4, search: true)?.label else { return .fail("no status after paying") }
            return before != after ? .pass(after) : .fail("left to pay did not change: " + after)
        }
    }

    func testT47_ContractLate() {
        step("contract: the Bank lists the late contract and opens it") {
            guard openPhoneApp("Bank"), tapID("bank-tab-Loans", wait: 5) else { return .fail("no Loans tab in the Bank") }
            guard tapPrefix("contract-row-", wait: 6) else { return .fail("no contract row next to the loans: " + signature().text) }
            guard find(wait: 6, { (h: Hit) -> Bool in h.id == "contract-unfreeze" }) != nil else { return .fail("no late screen: " + signature().text) }
            guard bringIn({ (h: Hit) -> Bool in h.id == "contract-frozen" }, wait: 3, search: true) != nil else { return .fail("nothing says what is frozen") }
            return health("late contract")
        }
        step("contract: paying what is overdue unfreezes it") {
            guard tapID("contract-unfreeze", wait: 3) else { return .fail("no unfreeze button") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "contract-pay-extra" }, wait: 8, search: true) != nil else { return .fail("still late after paying: " + signature().text) }
            return has("contract-unfreeze") ? .fail("the unfreeze button is still there") : health("contract after catching up")
        }
    }
}
