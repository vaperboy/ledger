import SwiftUI
import Countries

struct MBChatOfferCard: View {
    let offer: MBChatOffer

    private var dimmed: Bool { offer.decision == .countered }

    private func headline(_ v: Double) -> String {
        let number: String = offer.symbol + NumberStyle.home.grouped(v)
        return offer.unit.isEmpty ? number : "\(number) \(offer.unit)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(offer.kindLine).mbText(.caption, color: MB.inkSoft)
            MBRollingFigure(value: offer.amount, format: headline, start: .zero)
                .mbText(.cardFigure, color: MB.ink)
            ForEach(offer.details, id: \.label) { (d: MBChatOffer.Detail) in
                HStack {
                    Text(d.label).mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    Text(d.value).mbText(.rowFigure, color: MB.ink)
                }
            }
            if let total = offer.termTotal {
                MBTermCapsules(total: total, done: offer.termDone ?? 0)
            }
            if let decision = offer.decision {
                MBSeal(text: decision == .signed ? "Signed" : decision == .declined ? "Declined" : "Countered",
                       tone: decision == .declined ? .alarm : .gold)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .opacity(dimmed ? 0.6 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private var label: String {
        var parts: [String] = [offer.kindLine + ".", headline(offer.amount) + "."]
        parts += offer.details.map { (d: MBChatOffer.Detail) -> String in "\(d.label) \(d.value)." }
        if let decision = offer.decision { parts.append(decision.rawValue.capitalized + ".") }
        return parts.joined(separator: " ")
    }
}
