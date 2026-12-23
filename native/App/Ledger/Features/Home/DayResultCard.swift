import SwiftUI
import Simulation

struct DayResultCard: View {
    let player: DayResultPlayer
    let offer: DayOffer?
    let onOpenOffer: () -> Void

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            strip
            if let effect = player.effect, player.showsEffect {
                effectLine(effect)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
            }
            if let drop = player.drop, player.stage == .drop {
                Rectangle().fill(MB.hairStrong).frame(height: MB.Stroke.hair)
                dropBody(drop)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
            }
            if let offer, !player.isActive {
                Rectangle().fill(MB.hairStrong).frame(height: MB.Stroke.hair)
                offerRow(offer)
            }
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbGlassPanel(radius: MB.Radius.card)
        .contentShape(Rectangle())
        .onTapGesture { player.skip() }
        .coachAnchor(.dayResult)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(player.isActive ? "day-result" : "day-today")
    }

    private var strip: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
            : AnyLayout(HStackLayout(alignment: .center, spacing: MB.Space.m))
        return layout {
            HStack(spacing: MB.Space.m) {
                MBPortrait(manager: player.mood, size: .s)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(player.day > 0 ? "Day \(player.day) of 7 \u{00B7} \(player.dateText)" : "Today").mbText(.micro, color: MB.inkSoft).lineLimit(2)
                    if !player.headline.isEmpty {
                        Text(player.headline).mbText(.name, color: MB.ink).lineLimit(2)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("day-manager")
            if !type.isAccessibilitySize { Spacer(minLength: MB.Space.xs) }
            figures
                .opacity(player.stage == .waiting ? 0.5 : 1)
                .animation(MBMotion.fade, value: player.stage == .waiting)
        }
    }

    private var figures: some View {
        VStack(alignment: type.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
            if player.hasFigures, let currency = player.currency {
                MBRollingFigure(value: player.profit, currency: currency, role: .rowFigure, kind: .change)
            } else {
                Text("\u{2013}").mbText(.rowFigure, color: MB.inkSoft)
            }
            HStack(spacing: MB.Space.xxs) {
                if player.hasFigures {
                    MBRollingFigure(value: Double(player.customers), format: { (v: Double) -> String in String(Int(v.rounded())) })
                        .mbText(.caption, color: MB.inkSoft)
                } else {
                    Text("\u{2013}").mbText(.caption, color: MB.inkSoft)
                }
                Text(player.customers.noun("customer")).mbText(.caption, color: MB.inkSoft)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func effectLine(_ effect: DayEffect) -> some View {
        HStack(spacing: MB.Space.s) {
            MBIconView(effect.good ? .chartUp : .warning, size: MB.Icon.m, color: effect.good ? MB.gain : MB.caution)
            Text(effect.line).mbText(.bodyStrong, color: MB.inkBright).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("day-effect")
    }

    @ViewBuilder private func dropBody(_ drop: DayDrop) -> some View {
        switch drop {
        case .box(let kind):
            boxBody(kind)
        case .customer(let visit):
            rareBody(name: visit.kind.title, line: visit.line, amount: visit.money)
        case .gold(let amount, let jackpot):
            goldBody(amount, jackpot: jackpot)
        case .offer:
            EmptyView()
        }
    }

    private func boxBody(_ kind: BoxKind) -> some View {
        let shown: BoxRarity = player.climb ?? .common
        let tone: MBRarity = MBRarity(shown)
        return HStack(spacing: MB.Space.m) {
            BoxArt(kind: kind, size: 56)
                .background(
                    Circle()
                        .fill(RadialGradient(colors: [tone.vivid.opacity(player.burst ? 0.55 : 0.3), Color.clear], center: .center, startRadius: 2, endRadius: 52))
                        .frame(width: 104, height: 104)
                )
                .scaleEffect(player.burst && !reduceMotion ? 1.12 : 1)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(player.burst ? kind.title : "Opening").mbText(.cardTitle, color: MB.inkBright)
                Text(shown.title).mbText(.pill, color: tone.ink)
                    .padding(.horizontal, MB.Space.s).frame(minHeight: 20)
                    .background(Capsule().fill(tone.color))
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Box, \(shown.title)")
        .accessibilityIdentifier("day-drop-box")
    }

    private func rareBody(name: String, line: String, amount: Double) -> some View {
        HStack(spacing: MB.Space.m) {
            MBPortrait(face: nil, name: name, mood: nil, size: .m, label: name, ring: .none)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(name).mbText(.cardTitle, color: MB.inkBright)
                Text(line).mbText(.caption, color: MB.inkSoft).lineLimit(2)
            }
            Spacer(minLength: MB.Space.s)
            if let currency = player.currency {
                MBRollingFigure(value: amount, currency: currency, role: .cardFigure, kind: .change, start: .zero, duration: MBMotion.long)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("day-drop-customer")
    }

    private func goldBody(_ amount: Int, jackpot: Bool) -> some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(.coin, size: MB.Icon.l, color: MB.brass)
            MBRollingFigure(value: Double(amount), format: { (v: Double) -> String in "+" + String(Int(v.rounded())) }, start: .zero, duration: MBMotion.long)
                .mbText(.bigFigure, color: MB.brass)
            if jackpot { Text("Jackpot").mbText(.cardTitle, color: MB.brass) }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(jackpot ? "Jackpot, \(amount) gold" : "\(amount) gold")
        .accessibilityIdentifier("day-drop-gold")
    }

    private func offerRow(_ offer: DayOffer) -> some View {
        Button(action: onOpenOffer) {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(offer.title).mbText(.bodyStrong, color: MB.inkBright).lineLimit(2)
                    Text("Waiting for your answer").mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("day-offer-open")
    }
}
