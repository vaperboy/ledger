import SwiftUI

struct MBDecisionCard: View {
    let summary: DecisionCardSummary
    let state: DecisionCardState
    let currencyCode: String
    let onOpen: () -> Void
    let onLater: () -> Void
    let onOpenLink: (NavRoute) -> Void

    @Environment(\.ledgerReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch state {
            case .asked:
                asked
            case .resolved(let line), .expired(let line):
                folded(line)
            }
        }
        .animation(reduceMotion ? MBMotion.fade : MBMotion.enter, value: state)
    }

    private var asked: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                MBPortrait(face: summary.face, name: summary.sender, mood: nil, size: .m, label: summary.sender,
                           ring: summary.expiry.map { MBPortrait.Ring.thinning($0) } ?? .none)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(summary.sender).mbText(.name, color: MB.ink)
                    if !summary.role.isEmpty { Text(summary.role).mbText(.caption, color: MB.inkSoft) }
                }
                Spacer(minLength: MB.Space.s)
                if let company = summary.companyName {
                    Text(company).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                }
            }
            Text(summary.question).mbText(.body, color: MB.ink).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: MB.Space.m) {
                Button("Reply", action: onOpen)
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("home-decision-reply")
                Button("Later", action: onLater)
                    .buttonStyle(MBPostponeButtonStyle(size: .regular))
                    .accessibilityIdentifier("home-decision-later")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .overlay {
            if summary.isStrategic {
                RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brassEdge, lineWidth: MB.Stroke.hair)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(headerLabel)
        .accessibilityAddTraits(.isHeader)
    }

    private var headerLabel: String {
        var parts: [String] = ["Decision from " + summary.sender + (summary.role.isEmpty ? "" : ", " + summary.role)]
        if !summary.expiryText.isEmpty { parts.append(summary.expiryText.lowercased()) }
        return parts.joined(separator: ", ")
    }

    private func folded(_ line: ResolvedLine) -> some View {
        HStack(spacing: MB.Space.m) {
            Circle().fill(line.good ? MB.gain : MB.loss).frame(width: 6, height: 6)
            Text(line.text).mbText(.caption, color: MB.ink).lineLimit(2)
            Spacer(minLength: MB.Space.s)
            if let amount = line.amount {
                MBRollingFigure(value: amount, format: { (v: Double) -> String in Self.signed(v, code: line.currencyCode) },
                                tint: MB.change(amount), feedback: false)
                    .mbText(.rowFigure)
            }
        }
        .padding(.horizontal, MB.Space.l)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { if let link = line.link { onOpenLink(link) } }
        .transition(.opacity)
        .accessibilityElement(children: .combine)
    }

    static func signed(_ v: Double, code: String) -> String {
        let body: String = abs(v).formatted(.currency(code: code.isEmpty ? "USD" : code).precision(.fractionLength(0)))
        return (v > 0 ? "+" : v < 0 ? "\u{2212}" : "") + body
    }
}
