import SwiftUI
import Countries
import Simulation

enum FirstTradeWords {
    private static let people: Set<String> = ["photo", "handy", "carclean"]

    static func thing(_ id: String, noun: String) -> String { people.contains(id) ? noun + " business" : noun }

    static func choose(_ id: String, noun: String) -> String { "Choose the \(thing(id, noun: noun))" }

    static let pick = "Pick one. Today you only pay for the papers."
}

struct FirstTradePage: View {
    var city: String
    var choices: [TradeChoice]
    var needs: [String: TradeSupply]
    var quotes: [String: RegistrationQuote]
    var currency: Currency
    var startMoney: Double
    @Binding var picked: String?
    var open: (TradeChoice) -> Void
    var seeAll: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    private var chosen: TradeChoice? { choices.first { (t: TradeChoice) -> Bool in t.id == picked } ?? choices.first }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter, alignment: .top), count: type.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        VStack(spacing: MB.Space.l) {
            CityPageHeading(title: "\(city) needs these", text: FirstTradeWords.pick)
            LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                ForEach(choices) { (t: TradeChoice) in
                    FirstTradeCard(choice: t, need: needs[t.id]?.reason, now: quotes[t.id].map { (q: RegistrationQuote) -> String in "\(currency.amount(q.total)) now" },
                                   later: quotes[t.id].map { (q: RegistrationQuote) -> String in "then about \(currency.amount(q.openingAbout))" }, selected: t.id == chosen?.id) { pick(t) }
                        .coachAnchor(.tradeList, enabled: picked == nil && t.id == choices.first?.id)
                }
            }
            VStack(spacing: MB.Space.xxs) {
                HStack {
                    Text("You have").mbFace(14, 500, MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    Text(currency.amount(startMoney)).mbFace(14, 650, MB.ink, .figure)
                }
                if quotes.values.contains(where: { (q: RegistrationQuote) -> Bool in q.total + q.openingAbout > startMoney }) {
                    Text("The bank can lend what opening costs beyond that.").mbFace(12.8, 500, MB.inkSoft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .accessibilityElement(children: .combine)
            if let t = chosen {
                Button { open(t) } label: { Text(FirstTradeWords.choose(t.id, noun: needs[t.id]?.noun ?? t.name.lowercased())).mbFace(16, 650, MB.brassInk) }
                    .buttonStyle(MBGoldButtonStyle(height: 50))
                    .coachAnchor(.tradeOpen, enabled: picked != nil)
                    .accessibilityIdentifier("first-trade-open")
            }
            Button { seeAll() } label: {
                Text("See all trades").mbFace(14.5, 600, MB.inkSoft)
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("start-see-all")
        }
    }

    private func pick(_ t: TradeChoice) {
        MBHaptics.play(.tick)
        MBSound.play(.select)
        withAnimation(MBMotion.fade) { picked = t.id }
    }
}

private struct FirstTradeCard: View {
    let choice: TradeChoice
    let need: String?
    let now: String?
    let later: String?
    let selected: Bool
    let action: () -> Void

    private static let ring: CGFloat = 2.5
    private static let badge: CGFloat = 26

    private var spoken: String {
        [choice.name, need, now, later].compactMap { $0 }.joined(separator: ", ")
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MBAppLook.city.radii.card, style: .continuous)
        return Button(action: action) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                TradeTilePicture(trade: choice.id, width: 120, height: 110).frame(maxWidth: .infinity)
                Text(choice.name).mbFace(16.5, 650)
                Text(need ?? " ").mbFace(12.8, 500, MB.inkSoft).lineLimit(2, reservesSpace: true)
                Spacer(minLength: 0)
                Text(now ?? " ").mbFace(15, 650, MB.brass, .figure)
                Text(later ?? " ").mbFace(12, 500, MB.inkSoft, .figure)
            }
            .multilineTextAlignment(.leading)
            .padding(MB.Space.fieldInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(shape.fill(selected ? MBAppLook.city.selected : MBAppLook.city.well))
            .overlay { if selected { shape.strokeBorder(MBAppLook.city.accent, lineWidth: Self.ring) } }
            .overlay(alignment: .topTrailing) {
                if selected {
                    MBIconView(.check, size: MB.Icon.s, color: MBAppLook.city.onAccent)
                        .frame(width: Self.badge, height: Self.badge)
                        .background(Circle().fill(MBAppLook.city.accent))
                        .padding(MB.Space.gutter)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("trade-\(choice.id)")
    }
}
