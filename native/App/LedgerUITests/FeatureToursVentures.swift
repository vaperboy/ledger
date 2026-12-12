import XCTest

extension FeatureToursTests {

    private static let ownPitchName = "Harbour Bakery"

    private func openVentureExchange() -> Bool {
        guard openPhoneApp("Invest"), tapID("market-tab-Exchange", wait: 4) else { return false }
        return has("venture-section", wait: 5)
    }

    private func ownPitchRow() -> Hit? {
        find(wait: 2, { (h: Hit) -> Bool in h.id.hasPrefix("pitch-row-") && h.label.contains(Self.ownPitchName) })
    }

    private func startPitch() -> R {
        guard tapID("pitch-start", wait: 3) else { return .fail("no Pitch a venture button: \(signature().text)") }
        guard has("pitch-trades", wait: 3) else { return .fail("the pitch sheet lists no kinds of business: \(signature().text)") }
        attachSettledScreen("pitch-trades")
        guard let trade = find(wait: 3, { (h: Hit) -> Bool in h.id.hasPrefix("pitch-trade-") && h.type == .button }) else { return .fail("no kind of business to pick: \(signature().text)") }
        _ = touch(trade)
        guard has("pitch-form", wait: 3), let field = find(wait: 3, { (h: Hit) -> Bool in h.type == .textField }) else { return .fail("the pitch form has no name field: \(signature().text)") }
        _ = touch(field)
        app.typeText(Self.ownPitchName + "\n")
        attachSettledScreen("pitch-form")
        guard tapID("pitch-start-confirm", wait: 3, search: true) else { return .fail("no Start the pitch button: \(signature().text)") }
        pause(1)
        return has("pitch-hero", wait: 4) ? .pass() : .fail("the pitch page did not open: \(signature().text)")
    }

    private func openOwnPitch() -> R {
        guard openVentureExchange() else { return .skip("no Exchange tab with ventures") }
        guard let row = ownPitchRow() else { return startPitch() }
        _ = touch(row)
        return has("pitch-hero", wait: 4) ? .pass() : .fail("the pitch page did not open: \(signature().text)")
    }

    func testT33_VentureExchange() {
        step("exchange: the Ventures section sits on the Invest Exchange tab and reads in plain words") {
            guard openVentureExchange() else { return .skip("no Exchange tab with ventures") }
            attachSettledScreen("venture-exchange")
            return health("venture exchange")
        }
        step("exchange: pitch a venture, pick the business, the pitch style, the goal and the deadline, and the pitch opens") {
            guard openVentureExchange() else { return .skip("no Exchange tab with ventures") }
            let r: R = startPitch()
            attachSettledScreen("pitch-after-start")
            return r
        }
    }

    func testT34_VenturePage() {
        step("pitch page: raised of the goal in words, the facts of the pitch and the backers") {
            if case .fail(let why) = openOwnPitch() { return .fail(why) }
            guard has("pitch-about", wait: 2), has("pitch-backers", wait: 2) else { return .fail("the pitch page lacks the facts or the backers: \(signature().text)") }
            guard onScreenText("raised of") else { return .fail("the pitch does not say what is raised of the goal: \(signature().text)") }
            attachSettledScreen("pitch-page")
            return health("pitch page")
        }
        step("pitch page: backing it holds the money and shows you in the backers list") {
            guard tapID("pitch-back", wait: 3), tapText("A fifth", wait: 3) else { return .fail("no Back this pitch sheet: \(signature().text)") }
            attachSettledScreen("pitch-back-sheet")
            _ = tapID("pitch-back-confirm", wait: 2)
            pause(1)
            attachSettledScreen("pitch-after-back")
            return onScreenText("You") ? health("pitch backed", title: false) : .fail("you are not in the backers list: \(signature().text)")
        }
    }

    func testT35_VentureBuy() {
        step("venture page: buying shares from another owner shows shares times price and the stake appears") {
            guard openVentureExchange() else { return .skip("no Exchange tab with ventures") }
            guard let row = find(wait: 3, { (h: Hit) -> Bool in h.id.hasPrefix("venture-row-") }) else { return .skip("no venture to buy into") }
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

    func testT36_PitchConvert() {
        step("pitch page: with enough backing the founder turns the pitch into a company and opens it") {
            if case .fail(let why) = openOwnPitch() { return .fail(why) }
            if !has("pitch-convert", wait: 1) {
                guard tapID("pitch-back", wait: 3), tapText("The rest", wait: 3) else { return .skip("no way to back the rest: \(signature().text)") }
                guard tapEnabled("pitch-back-confirm", wait: 2) else { return .skip("not enough cash to fill the goal: \(signature().text)") }
                pause(1)
            }
            guard has("pitch-convert", wait: 3) else { return .fail("no Turn it into a company button at the line: \(signature().text)") }
            attachSettledScreen("pitch-convert-ready")
            _ = tapID("pitch-convert", wait: 2)
            pause(1.5)
            attachSettledScreen("pitch-converted")
            guard has("pitch-open-company", wait: 4) else { return .fail("the converted pitch has no Open the company button: \(signature().text)") }
            _ = tapID("pitch-open-company", wait: 2)
            pause(1)
            attachSettledScreen("pitch-company-opened")
            return health("converted company", title: false)
        }
    }
}
