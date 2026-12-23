import SwiftUI
import Countries

struct MBDecisionCard: View {
    let summary: DecisionCardSummary
    let state: DecisionCardState
    let currencyCode: String
    let onAnswer: (DecisionOptionSummary) -> Void
    let onOpenInbox: () -> Void
    let onOpenLink: (NavRoute) -> Void

    @Environment(\.ledgerReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch state {
            case .asked:
                asked
            case .resolved(let line):
                folded(line)
            }
        }
        .animation(reduceMotion ? MBMotion.fade : MBMotion.enter, value: state)
    }

    private var asked: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let band = summary.look.band {
                MBPictureBand(art: .painting(band), kind: "", height: 84)
                    .padding(.horizontal, -MB.Space.l)
                    .padding(.top, -MB.Space.l)
            }
            HStack(spacing: MB.Space.m) {
                senderMark
                    .frame(width: MBPortrait.Size.m.rawValue, height: MBPortrait.Size.m.rawValue)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(summary.sender).mbText(.name, color: MB.ink)
                    if !summary.role.isEmpty { Text(summary.role).mbText(.caption, color: MB.inkSoft) }
                }
                Spacer(minLength: MB.Space.s)
                if summary.hasSenderArt, let lead = summary.look.lead { leadView(lead) }
            }
            if let caption = summary.look.caption {
                Text(caption).mbText(.micro, color: MB.inkFaint)
            }
            Text(summary.question).mbText(.body, color: MB.ink).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("home-decision-question")
            if !summary.facts.isEmpty {
                Text(summary.facts).mbText(.caption, color: MB.inkSoft).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("home-decision-facts")
            }
            VStack(spacing: MB.Space.s) {
                ForEach(summary.options) { (o: DecisionOptionSummary) in optionRow(o) }
            }
            if summary.waiting > 1 {
                Button {
                    MBHaptics.play(.tick)
                    onOpenInbox()
                } label: {
                    HStack(spacing: MB.Space.xs) {
                        Text(summary.waiting.countText("decision") + " waiting").mbText(.caption, color: MB.inkSoft)
                        MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
                    }
                    .frame(minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("home-decisions-waiting")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .overlay {
            if summary.look.goldEdge || summary.isStrategic {
                RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MBEdge(MB.brassEdge), lineWidth: MB.Stroke.hair)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(headerLabel)
        .accessibilityAddTraits(.isHeader)
    }

    private func optionRow(_ o: DecisionOptionSummary) -> some View {
        Button {
            MBHaptics.play(.press)
            onAnswer(o)
        } label: {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(o.title).mbText(.name, color: o.refusal == nil ? MB.ink : MB.inkFaint)
                    if let refusal = o.refusal {
                        Text(refusal).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("home-decision-refusal-\(o.id)")
                    } else if !o.effect.isEmpty {
                        Text(o.effect).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                    }
                }
                Spacer(minLength: MB.Space.s)
                if o.refusal == nil { MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint) }
            }
            .padding(.horizontal, MB.Space.m)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .mbWell(radius: MB.Radius.control)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .disabled(o.refusal != nil)
        .accessibilityLabel(o.refusal.map { o.title + ", not available. " + $0 } ?? (o.effect.isEmpty ? o.title : o.title + ", " + o.effect))
        .accessibilityIdentifier("home-decision-option-\(o.id)")
    }

    @ViewBuilder
    private var senderMark: some View {
        if let face = summary.face {
            MBPortrait(face: face, name: summary.sender, mood: nil, size: .m, label: summary.sender, ring: .none)
        } else if let crest = summary.crest {
            CompanyCrest(art: crest, size: .s44, label: summary.sender)
        } else {
            leadView(summary.look.lead ?? .glyph(MBEventFamily.decision.glyph))
        }
    }

    @ViewBuilder
    private func leadView(_ lead: MBEventLead) -> some View {
        switch lead {
        case .picture(let art):
            Group {
                if let art { MBArt(art) } else { Color.clear }
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
        case .crest(let art, _), .portraitWithCrest(_, let art):
            CompanyCrest(art: art, size: .s44, label: "")
        case .crestPair(let first, _):
            CompanyCrest(art: first, size: .s44, label: "")
        case .glyph(let icon):
            MBIconView(icon, size: MB.Icon.l, color: MB.brass)
                .frame(width: 44, height: 44)
                .mbWell(radius: 22)
        case .portrait:
            EmptyView()
        }
    }

    private var headerLabel: String {
        "Decision from " + summary.sender + (summary.role.isEmpty ? "" : ", " + summary.role)
    }

    private func folded(_ line: ResolvedLine) -> some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(MBEventFamily.decision.glyph, size: MB.Icon.m, color: line.good ? MB.gain : MB.caution)
                .frame(width: MBPortrait.Size.s.rawValue, height: MBPortrait.Size.s.rawValue)
                .mbWell(radius: MBPortrait.Size.s.rawValue / 2)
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
        .accessibilityIdentifier("decision-result")
    }

    static func signed(_ v: Double, code: String) -> String {
        NumberStyle.home.number(v, signed: true) + "\u{00A0}" + (code.isEmpty ? "USD" : code)
    }
}
