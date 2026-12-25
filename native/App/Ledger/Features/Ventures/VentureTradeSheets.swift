import SwiftUI
import GameCore
import Countries
import Simulation
import Ventures

struct VentureTradeSheet: View {
    @Environment(GameStore.self) var store
    var page: Simulation.VenturePage
    var currency: Currency
    var side: VentureTradeSide
    var done: () -> Void
    @State private var shares = 1.0
    @State private var localPrice = 1.0

    private var most: Double { Double(max(1, side == .buy ? page.onOfferShares : page.mineShares)) }
    private var priceRange: ClosedRange<Double> {
        var low = (side == .buy ? page.lowestPrice ?? page.pricePerShare : page.pricePerShare * 0.5) / currency.rate
        var high = (side == .buy ? page.pricePerShare * 2 : page.highestPrice ?? page.pricePerShare * 0.5) / currency.rate
        if side == .buy { low = max(low, page.pricePerShare * (1 + VentureShareRules.spread) / currency.rate) }
        else { high = min(high, page.pricePerShare * (1 - VentureShareRules.spread) / currency.rate) }
        return low...max(low, high)
    }
    private var price: Double { localPrice * currency.rate }
    private var total: Double { (shares * price * 100).rounded() / 100 }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack {
                Text("Shares").mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: $shares, range: 1...most, step: max(1, (most / 20).rounded(.down)), label: "Number of shares")
            }
            HStack(spacing: MB.Space.s) {
                MBChip(title: "A tenth") { shares = max(1, (most / 10).rounded(.down)) }
                MBChip(title: "Half") { shares = max(1, (most / 2).rounded(.down)) }
                MBChip(title: "All") { shares = most }
            }
            HStack {
                Text("Price of a share").mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: $localPrice, range: priceRange, step: max(0.01, page.pricePerShare / currency.rate * 0.05), decimals: 2, label: "Price of a share")
            }
            Text("\(Int(shares).formatted()) shares \u{00D7} \(VentureFormat.price(price, currency)) = \(currency.amount(total))")
                .mbText(.bodyStrong, color: MB.ink)
                .accessibilityIdentifier("venture-trade-total")
            Button(side == .buy ? "Buy for \(currency.compact(total))" : "Sell for \(currency.compact(total))") { confirm() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("venture-trade-confirm")
        }
        .onAppear {
            localPrice = min(max(page.pricePerShare / currency.rate, priceRange.lowerBound), priceRange.upperBound)
            shares = max(1, (most / 10).rounded(.down))
        }
    }

    private func confirm() {
        let count = Int(shares)
        let unit = price
        let result = store.act { (e: inout GameEngine) -> VentureActionResult in
            side == .buy
                ? e.buyVentureShares(ventureID: page.id, shares: count, pricePerShare: unit)
                : e.sellVentureShares(ventureID: page.id, shares: count, pricePerShare: unit)
        }
        guard let result else { return }
        MBHaptics.play(result.isDone ? .outcomeGood : .refuse)
        store.show(result.words, tone: result.isDone ? "good" : "warn")
        if result.isDone { done() }
    }
}

struct VentureDividendSheet: View {
    @Environment(GameStore.self) var store
    var page: Simulation.VenturePage
    var currency: Currency
    var done: () -> Void
    @State private var amount = 0.0

    var body: some View {
        let top = max(1, (page.cash / currency.rate).rounded(.down))
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack {
                Text("Pay out").mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: $amount, range: 1...top, step: max(1, (top / 20).rounded(.down)), label: "Dividend")
            }
            Text("\(currency.amount(amount * currency.rate)) of the venture's \(currency.compact(page.cash)) is shared out by shares. More than half of the shares must agree; yours count when you vote yes.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button("Ask the owners") { propose() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(page.cash < currency.rate)
                .accessibilityIdentifier("venture-dividend-confirm")
        }
        .onAppear { amount = max(1, (top / 10).rounded(.down)) }
    }

    private func propose() {
        let money = amount * currency.rate
        guard let result = store.act({ $0.proposeVentureDividend(ventureID: page.id, amount: money) }) else { return }
        MBHaptics.play(result.isDone ? .outcomeGood : .refuse)
        store.show(result.words, tone: result.isDone ? "good" : "warn")
        if result.isDone { done() }
    }
}
