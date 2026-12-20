import SwiftUI
import GameCore
import Countries
import Simulation

struct PitchBackSheet: View {
    @Environment(GameStore.self) var store
    var page: PitchPage
    var currency: Currency
    var done: () -> Void
    @State private var amount = 0.0

    private var least: Double { max(1, (page.leastBacking / currency.rate).rounded(.up)) }
    private var most: Double { max(least, (min(page.room, page.cash) / currency.rate).rounded(.down)) }
    private var money: Double { amount * currency.rate }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack {
                Text("You put in").mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: $amount, range: least...most, step: max(1, (most / 20).rounded(.down)), label: "Money for the pitch")
            }
            HStack(spacing: MB.Space.s) {
                MBChip(title: "A fifth") { amount = clamp(page.room / currency.rate / 5) }
                MBChip(title: "Half") { amount = clamp(page.room / currency.rate / 2) }
                MBChip(title: "The rest") { amount = clamp(page.room / currency.rate) }
            }
            Text("\(currency.amount(money)) leaves your account and is held until the goal is reached. If the deadline passes first, you get all of it back.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button("Back with \(currency.compact(money))") { back() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(page.cash < money || money <= 0)
                .accessibilityIdentifier("pitch-back-confirm")
        }
        .onAppear { amount = clamp(page.room / currency.rate / 5) }
    }

    private func clamp(_ value: Double) -> Double { min(most, max(least, value.rounded(.down))) }

    private func back() {
        let rest = (page.room / currency.rate).rounded(.down)
        let exact = amount >= rest && page.cash >= page.room ? page.room : money
        guard let result = store.act({ $0.backPitch(pitchID: page.id, amount: exact) }) else { return }
        MBHaptics.play(result.isDone ? .outcomeGood : .refuse)
        store.show(result.words, tone: result.isDone ? "good" : "warn")
        if result.isDone { done() }
    }
}
