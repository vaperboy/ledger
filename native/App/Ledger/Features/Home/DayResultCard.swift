import SwiftUI
import Simulation

struct DayResultCard: View {
    let player: DayResultPlayer
    let onAnswer: (String, Bool) -> Void

    @Environment(\.ledgerReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Day \(player.day) of 7").mbText(.overline, color: MB.inkFaint)
            HStack(alignment: .top, spacing: MB.Space.page) {
                figure("Customers") {
                    MBRollingFigure(value: Double(player.customers), format: { (v: Double) -> String in String(Int(v.rounded())) })
                        .mbText(.bigFigure, color: MB.inkBright)
                }
                figure("Cash") {
                    if let currency = player.currency {
                        MBRollingFigure(value: player.cash, currency: currency, role: .bigFigure, kind: .change)
                    } else {
                        Text("\u{2013}").mbText(.bigFigure, color: MB.inkFaint)
                    }
                }
            }
            if let effect = player.effect, player.stage >= .effect {
                effectLine(effect)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
            }
            if let drop = player.drop, player.stage == .drop {
                Rectangle().fill(MB.hairStrong).frame(height: MB.Stroke.hair)
                dropBody(drop)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .contentShape(Rectangle())
        .onTapGesture { player.skip() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-result")
    }

    private func figure<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            content()
            Text(label).mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        switch drop.kind {
        case .box:
            boxBody
        case .rareCustomer(let name, let line, let amount):
            rareBody(name: name, line: line, amount: amount)
        case .gold(let amount):
            goldBody(amount)
        case .event(let offer):
            eventBody(drop.id, offer)
        }
    }

    private var boxBody: some View {
        let tone: MBRarity = MBRarity(player.climb ?? .common)
        return HStack(spacing: MB.Space.m) {
            BoxArt(kind: .free, size: 56)
                .background(
                    Circle()
                        .fill(RadialGradient(colors: [tone.vivid.opacity(player.burst ? 0.55 : 0.3), Color.clear], center: .center, startRadius: 2, endRadius: 52))
                        .frame(width: 104, height: 104)
                )
                .scaleEffect(player.burst && !reduceMotion ? 1.12 : 1)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(player.burst ? "A box" : "Opening").mbText(.cardTitle, color: MB.inkBright)
                Text((player.climb ?? .common).title).mbText(.pill, color: tone.ink)
                    .padding(.horizontal, MB.Space.s).frame(minHeight: 20)
                    .background(Capsule().fill(tone.color))
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Box, \((player.climb ?? .common).title)")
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
                MBRollingFigure(value: amount, currency: currency, role: .cardFigure, kind: .change, start: .zero, duration: 0.7)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func goldBody(_ amount: Int) -> some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(.coin, size: MB.Icon.l, color: MB.brass)
            MBRollingFigure(value: Double(amount), format: { (v: Double) -> String in "+" + String(Int(v.rounded())) }, start: .zero, duration: 0.6)
                .mbText(.bigFigure, color: MB.brass)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(amount) gold")
    }

    private func eventBody(_ id: String, _ offer: DayEventOffer) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(offer.title).mbText(.cardTitle, color: MB.inkBright)
            Text(offer.line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: MB.Space.m) {
                Button(offer.takeLabel) { onAnswer(id, true) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("day-event-take")
                Button(offer.skipLabel) { onAnswer(id, false) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("day-event-skip")
            }
        }
    }
}
