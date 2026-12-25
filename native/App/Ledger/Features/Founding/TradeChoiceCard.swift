import SwiftUI
import Countries
import Simulation

struct TradeChoiceCard: View, Equatable {
    var choice: TradeChoice
    var selected: Bool
    var currency: Currency
    var action: () -> Void

    static func == (a: TradeChoiceCard, b: TradeChoiceCard) -> Bool {
        a.choice == b.choice && a.selected == b.selected
    }

    private var status: (text: String, state: MBStatusPill.State)? {
        switch choice.pill {
        case .easier?: return ("Easier start", .ok)
        case .care?: return ("Needs care", .tight)
        case .lowCost?: return ("Low cost", .ok)
        case nil: return nil
        }
    }

    private var spokenCost: String { currency.amount(choice.cost ?? 0) }

    private var spoken: String {
        var s = "\(choice.name), \(choice.sector), start-up cost \(spokenCost)"
        if let p = choice.payback { s += ", payback \(p)" }
        if !choice.choosable, let r = choice.reason { s += ", not available: \(r)" }
        return s
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                MBPictureBand(art: .cell(sheet: "premises", cell: choice.premisesKey), kind: "",
                              status: choice.choosable ? status : nil, height: 66)
                    .overlay(alignment: .bottomLeading) {
                        CompanyCrest(art: .file("trade.\(choice.id)"), size: .s44, label: choice.name)
                            .offset(x: MB.Space.l, y: 22)
                    }
                    .padding(.horizontal, -MB.Space.card)
                    .padding(.top, -MB.Space.card)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(choice.name).mbText(.name, color: MB.ink)
                    MBRollingFigure(value: choice.cost ?? 0, currency: currency, role: .rowFigure, kind: .cost)
                    caption
                }
                .padding(.top, MB.Space.stageSide)
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            }
            .mbCard(lift: .card)
            .frame(minHeight: 188)
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.selectedEdge, lineWidth: 1.5)
                }
            }
            .opacity(choice.choosable ? 1 : 0.4)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("trade-\(choice.id)")
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var caption: some View {
        if !choice.choosable, let r = choice.reason {
            Text(r).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
        } else if let p = choice.payback {
            Text("Payback \(p)").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
        } else if selected {
            Text("Working out payback").mbText(.caption, color: MB.inkFaint)
        }
    }
}
