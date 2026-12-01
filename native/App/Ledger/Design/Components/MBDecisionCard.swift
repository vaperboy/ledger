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
            if let band = summary.look.band {
                MBPictureBand(art: .painting(band), kind: "", height: 84)
                    .padding(.horizontal, -MB.Space.l)
                    .padding(.top, -MB.Space.l)
            }
            HStack(spacing: MB.Space.m) {
                if let lead = summary.look.lead {
                    leadView(lead)
                } else {
                    MBPortrait(face: summary.face, name: summary.sender, mood: nil, size: .m, label: summary.sender,
                               ring: summary.expiry.map { MBPortrait.Ring.thinning($0) } ?? .none)
                }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(summary.sender).mbText(.name, color: MB.ink)
                    if !summary.role.isEmpty { Text(summary.role).mbText(.caption, color: MB.inkSoft) }
                }
                Spacer(minLength: MB.Space.s)
                if let company = summary.companyName {
                    Text(company).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                }
            }
            if let caption = summary.look.caption {
                Text(caption).mbText(.micro, color: MB.inkFaint)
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
            if summary.look.goldEdge || summary.isStrategic {
                RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brassEdge, lineWidth: MB.Stroke.hair)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(headerLabel)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func leadView(_ lead: MBEventLead) -> some View {
        switch lead {
        case .portraitWithCrest(let face, let crest):
            MBPoachLead(face: face, crest: crest, name: summary.sender, expiry: summary.expiry, reduceMotion: reduceMotion)
        default:
            ZStack(alignment: .bottomTrailing) {
                leadBody(lead)
                    .frame(width: 48, height: 48)
                if let expiry = summary.expiry {
                    MBRingGauge(value: expiry, label: summary.expiryText, tone: .brass, size: .s28, style: .thinning)
                        .offset(x: 6, y: 6)
                }
            }
        }
    }

    @ViewBuilder
    private func leadBody(_ lead: MBEventLead) -> some View {
        switch lead {
        case .picture(let art):
            Group {
                if let art { MBArt(art) } else { Color.clear }
            }
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
        case .crest(let art, _):
            MBCrestWell(art: art, size: .s44, label: summary.sender)
        case .glyph(let icon):
            MBIconView(icon, size: MB.Icon.l, color: MB.brass)
                .frame(width: 48, height: 48)
                .mbWell(radius: 24)
        default:
            MBPortrait(face: summary.face, name: summary.sender, mood: nil, size: .m, label: summary.sender, ring: .none)
        }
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

struct MBPoachLead: View {
    struct Pull {
        var x: CGFloat = 0
        var angle: Double = 0
    }

    let face: MBArtKey?
    let crest: MBArtKey?
    let name: String
    let expiry: Double?
    let reduceMotion: Bool

    @State private var pulled = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            MBPortrait(face: face, name: name, mood: nil, size: .m, label: name,
                       ring: expiry.map { MBPortrait.Ring.thinning($0) } ?? .none)
                .keyframeAnimator(initialValue: Pull(), trigger: pulled) { view, v in
                    view.rotationEffect(.degrees(reduceMotion ? 0 : v.angle))
                } keyframes: { _ in
                    KeyframeTrack(\.angle) {
                        LinearKeyframe(3, duration: 0.2)
                        LinearKeyframe(0, duration: 0.2)
                        LinearKeyframe(3, duration: 0.2)
                        LinearKeyframe(0, duration: 0.2)
                    }
                }
            Color.clear
                .frame(width: 24, height: 24)
                .overlay { MBCrestWell(art: crest, size: .s44, label: "").scaleEffect(24.0 / 40.0) }
                .keyframeAnimator(initialValue: Pull(), trigger: pulled) { view, v in
                    view.offset(x: reduceMotion ? 0 : v.x)
                } keyframes: { _ in
                    KeyframeTrack(\.x) {
                        LinearKeyframe(-6, duration: 0.2)
                        LinearKeyframe(0, duration: 0.2)
                        LinearKeyframe(-6, duration: 0.2)
                        LinearKeyframe(0, duration: 0.2)
                    }
                }
                .offset(x: 8)
        }
        .frame(width: 48, height: 48)
        .task {
            try? await Task.sleep(for: .milliseconds(400))
            pulled.toggle()
        }
    }
}
