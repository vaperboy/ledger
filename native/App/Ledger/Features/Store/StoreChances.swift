import SwiftUI
import Simulation

enum StoreChances {
    static var kinds: [BoxKind] {
        let events: [BoxKind] = EventBoxes.current().isEmpty ? [] : [.eventBasic, .eventPremium, .eventElite]
        return events + [.cabinet, .grand, .elite] + BoxKind.cardPacks + [.free]
    }

    static func name(_ kind: BoxKind) -> String {
        switch kind {
        case .free: return "Season box"
        case .eventBasic, .eventPremium, .eventElite:
            let set: String = EventBoxes.box(kind)?.setTitle ?? "Event"
            return (set.split(separator: " ").last.map(String.init) ?? set) + ", " + StoreOdds.tierTitle(kind)
        default: return kind.title
        }
    }

    static func betterText(_ kind: BoxKind) -> String {
        StoreOdds.percentText(StoreOdds.shares(kind).filter { $0.rarity != .common }.reduce(0) { $0 + $1.percent })
    }

    static func headline(_ kind: BoxKind) -> String {
        let shares: [(rarity: BoxRarity, percent: Double)] = StoreOdds.shares(kind)
        if !shares.contains(where: { $0.rarity == .common }) { return "Always rare or better" }
        return "Rare or better: " + betterText(kind)
    }

    static func share(_ kind: BoxKind, _ rarity: BoxRarity) -> String {
        StoreOdds.shares(kind).first { $0.rarity == rarity }.map { StoreOdds.percentText($0.percent) } ?? "0%"
    }
}

struct StoreChanceBar: View {
    var kind: BoxKind
    var labels = true

    var body: some View {
        let shares: [(rarity: BoxRarity, percent: Double)] = StoreOdds.shares(kind)
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            GeometryReader { (g: GeometryProxy) in
                HStack(spacing: 0) {
                    ForEach(shares, id: \.rarity) { (share: (rarity: BoxRarity, percent: Double)) in
                        Rectangle().fill(MBRarity(share.rarity).vivid).frame(width: g.size.width * share.percent / 100)
                    }
                }
            }
            .frame(height: 10)
            .clipShape(Capsule())
            .accessibilityHidden(true)
            if labels {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: MB.Space.m) { ForEach(shares, id: \.rarity) { label($0) } }
                    VStack(alignment: .leading, spacing: MB.Space.xxs) { ForEach(shares, id: \.rarity) { label($0) } }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StoreOdds.line(kind))
    }

    private func label(_ share: (rarity: BoxRarity, percent: Double)) -> some View {
        Text(share.rarity.title + " " + StoreOdds.percentText(share.percent))
            .storeText(.note, MBStoreTone.soft)
            .lineLimit(1)
            .fixedSize()
    }
}

struct StoreRowLink: View {
    var title: String
    var note: String = ""
    var trailing: String = ""
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button { MBHaptics.play(.tick); action() } label: {
            HStack(spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).storeText(.name)
                    if !note.isEmpty { Text(note).storeText(.note, MBStoreTone.soft) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                if !trailing.isEmpty { Text(trailing).storeText(.note, MBStoreTone.gold).multilineTextAlignment(.trailing) }
                MBIconView(.chevron, size: 14, color: MBStoreTone.faint)
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .storeTile(radius: MBStoreTone.tileRadius)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(identifier)
    }
}
