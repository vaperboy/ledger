import SwiftUI
import Countries
import Simulation

enum TradeCardWords {
    static func tag(_ choice: TradeChoice) -> String? {
        switch choice.pill {
        case .easier?: return "Easier start"
        case .care?, .lowCost?: return choice.lowCost ? "Low cost" : "Needs care"
        case nil: return nil
        }
    }

    static func payback(_ choice: TradeChoice) -> String {
        guard choice.choosable else { return choice.reason ?? "" }
        if let p = choice.payback { return "\(p) to earn back" }
        return "Working out payback"
    }

    static func spoken(_ choice: TradeChoice, cost: String) -> String {
        var s: String = "\(choice.name), \(choice.sector), \(cost) to open"
        if let p = choice.payback { s += ", payback \(p)" }
        s += ", " + TradeListWords.demand(choice.demand)
        if !choice.choosable, let r = choice.reason { s += ", not available: \(r)" }
        return s
    }

    static func demandTone(_ choice: TradeChoice) -> Color {
        switch choice.demand {
        case .high: return MB.gain
        case .medium: return MB.inkSoft
        case .low: return MB.caution
        }
    }
}

struct SuggestedTradeCard: View {
    var choice: TradeChoice
    var currency: Currency
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                TradeTilePicture(trade: choice.id, width: 130, height: 110)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
                    .overlay(alignment: .bottomLeading) {
                        if let tag = TradeCardWords.tag(choice) {
                            Text(tag).mbText(.caption, color: MB.ink)
                                .padding(.horizontal, MB.Space.s)
                                .padding(.vertical, MB.Space.xxs)
                                .background(Capsule().fill(MBInk(MB.ground)))
                                .padding(MB.Space.s)
                        }
                    }
                Text(choice.name).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text(choice.cost.map { currency.amount($0) + " to open" } ?? "Adding up the cost").mbText(.rowFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
                Text(TradeCardWords.payback(choice)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                Text(TradeListWords.demand(choice.demand)).mbText(.caption, color: TradeCardWords.demandTone(choice))
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("trade-\(choice.id)")
        .accessibilityLabel(TradeCardWords.spoken(choice, cost: currency.amount(choice.cost ?? 0)))
    }
}

struct TradeRow: View {
    var choice: TradeChoice
    var currency: Currency
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: MB.Space.m) {
                TradeTilePicture(trade: choice.id, width: 52, height: 52)
                    .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MBInk(MB.well)))
                    .grayscale(choice.choosable ? 0 : 1)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(choice.name).mbText(.name, color: MB.ink)
                    Text(TradeCardWords.payback(choice)).mbText(.caption, color: choice.choosable ? MB.inkSoft : MB.caution)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    if let cost = choice.cost {
                        Text(currency.amount(cost)).mbText(.rowFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
                        Text("to open").mbText(.caption, color: MB.inkSoft)
                        Text(TradeListWords.demand(choice.demand)).mbText(.caption, color: TradeCardWords.demandTone(choice))
                    } else {
                        Text("Adding up the cost").mbText(.caption, color: MB.inkFaint)
                    }
                }
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(choice.choosable ? 1 : 0.7)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("trade-\(choice.id)")
        .accessibilityLabel(TradeCardWords.spoken(choice, cost: currency.amount(choice.cost ?? 0)))
    }
}
