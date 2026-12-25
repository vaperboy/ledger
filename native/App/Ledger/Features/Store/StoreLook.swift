import SwiftUI
import Simulation

enum StoreRow: String, CaseIterable, Hashable {
    case top, events, looks, deals, outfits, featured, backdrops, bundles, gold, money, pass, plans, boxes

    init?(target: String) {
        switch target {
        case "store-offer": self = .pass
        case "store-plans": self = .plans
        case "store-events": self = .events
        case "store-boxes": self = .boxes
        case "store-gold": self = .gold
        case "store-shelf": self = .deals
        default: return nil
        }
    }
}

enum StoreArt {
    static func source(_ name: String) -> ArtSource? { ArtAsset.source(name) }
}

extension GoldPack {
    var art: String { "goldpack." + (id.split(separator: ".").last.map(String.init) ?? id) }
}

extension StoreSession {
    func offerLimit(_ kind: String, _ id: String) -> ServerStoreInfo.OfferLimit? {
        server?.limits?.first { $0.kind == kind && $0.id == id }
    }
}

extension ServerStoreInfo.OfferLimit {
    var soldOut: Bool { left <= 0 }
    var resets: Date { Date(timeIntervalSince1970: resetsAt) }
    var back: String { soldOut ? "Back in " + StoreTimer.text(resets.timeIntervalSince(TrustedClock.now())) : "" }
}

struct GoldPackPicture: View {
    var pack: GoldPack
    var size: CGFloat

    var body: some View {
        ArtLoaded(source: StoreArt.source(pack.art), size: CGSize(width: size, height: size)) { phase in
            switch phase {
            case .image(let picture): picture.resizable().scaledToFit().frame(width: size, height: size)
            case .loading: ArtPlaceholder(shape: .rounded(0.22)).frame(width: size, height: size)
            case .missing: MBCoin(size: size * 0.8).frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

enum StoreTimer {
    static func text(_ seconds: Double) -> String {
        let m: Int = max(0, Int(seconds / 60))
        if m >= 1_440 { return "\(m / 1_440)d \((m % 1_440) / 60)h" }
        if m >= 60 { return "\(m / 60)h \(m % 60)m" }
        return "\(max(1, m))m"
    }

    static func long(_ seconds: Double) -> String {
        let m: Int = max(0, Int(seconds / 60))
        if m >= 1_440 { return "\(m / 1_440) d \((m % 1_440) / 60) h" }
        if m >= 60 { return "\(m / 60) h \(m % 60) min" }
        return "\(max(1, m)) min"
    }

    static var nextServerDay: Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        let now: Date = TrustedClock.now()
        return cal.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0, second: 0), matchingPolicy: .nextTime) ?? now.addingTimeInterval(86_400)
    }
}

struct BoxPicture: View {
    var kind: BoxKind
    var size: CGFloat

    var body: some View {
        BoxArt(kind: kind, size: size / 1.1)
    }

    static func name(_ kind: BoxKind) -> String {
        if let event = EventBoxes.box(kind)?.art { return event }
        let themed: String = "box.theme." + kind.theme
        return kind.theme != ItemThemes.classicID && StoreArt.source(themed) != nil ? themed : "box." + kind.rawValue
    }
}

struct StoreItemPicture: View {
    var name: String
    var symbol: String
    var size: CGFloat = 100

    var body: some View {
        ArtLoaded(source: StoreArt.source(name), size: CGSize(width: size, height: size)) { phase in
            switch phase {
            case .image(let picture): picture.resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true)
            case .loading: ArtPlaceholder(shape: .rounded(0.22)).frame(width: size, height: size).accessibilityHidden(true)
            case .missing:
                MBSymbolView(symbol, size: size * 0.5, weight: .bold).foregroundStyle(MB.ink)
                    .frame(width: size, height: size).accessibilityHidden(true)
            }
        }
    }
}

enum SupporterBadge {
    static let name = "Supporter"
}

struct SupporterMark: View {
    var body: some View {
        MBStatusPill(text: SupporterBadge.name, state: .live)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(SupporterBadge.name)
            .accessibilityIdentifier("supporter-mark")
    }
}

struct StoreScene: View {
    var item: GoldCosmetic

    var body: some View {
        if item.item.kind == .backdrop, let source = CosmeticArt.source(item.item) {
            StoreBackdrop(source: source)
        } else {
            CosmeticScene(reward: item.item, rarity: MBRarity(item.rarity))
        }
    }
}

private struct StoreBackdrop: View {
    var source: ArtSource

    var body: some View {
        GeometryReader { box in
            ArtLoaded(source: source, size: box.size) { phase in
                if let picture = phase.image {
                    picture.resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                        .frame(width: box.size.width, height: box.size.height).clipped()
                } else {
                    Rectangle().fill(MB.well)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
