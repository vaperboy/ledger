import SwiftUI
import Simulation

/// Time left on a real deadline.
enum StoreTimer {
    static func text(_ seconds: Double) -> String {
        let m: Int = max(0, Int(seconds / 60))
        if m >= 1_440 { return "\(m / 1_440)d \((m % 1_440) / 60)h" }
        if m >= 60 { return "\(m / 60)h \(m % 60)m" }
        return "\(max(1, m))m"
    }

    /// The next server day starts at midnight UTC.
    static var nextServerDay: Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        let now: Date = TrustedClock.now()
        return cal.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0, second: 0), matchingPolicy: .nextTime) ?? now.addingTimeInterval(86_400)
    }
}

struct StoreSectionHeader: View {
    var title: String
    var ends: Date? = nil
    var info: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: MB.Space.s) {
            Text(title).mbText(.cardTitle).lineLimit(1).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let ends {
                TimelineView(.periodic(from: .now, by: 60)) { tl in
                    MBStatusPill(text: "Ends in " + StoreTimer.text(ends.timeIntervalSince(tl.date)), state: .live)
                }
            }
            if let info {
                MBRoundButton(icon: .info, label: "Odds and rules", size: 32, action: info)
                    .accessibilityIdentifier("box-info")
            }
        }
        .frame(height: 44)
    }
}

struct StorePricePill: View {
    private enum Content {
        case gold(Int)
        case text(String)
    }

    private let content: Content

    init(gold: Int) { content = .gold(gold) }
    init(text: String) { content = .text(text) }

    var body: some View {
        HStack(spacing: 4) {
            switch content {
            case .gold(let n):
                MBIconView(.coin, size: 14, color: MB.brassInk)
                Text(n.formatted()).mbText(.buttonS, color: MB.brassInk).monospacedDigit()
            case .text(let t):
                Text(t).mbText(.buttonS, color: MB.brassInk).monospacedDigit()
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Capsule().fill(MB.litBrass))
        .overlay(alignment: .top) { Capsule().fill(Color.white.opacity(0.7)).frame(height: 1).padding(.horizontal, 10) }
        .accessibilityHidden(true)
    }
}

extension BoxKind {
    var storeRarity: MBRarity? {
        switch self {
        case .elite, .eventElite: return .legendary
        case .grand, .cardElite, .eventPremium: return .epic
        case .cardPremium: return .rare
        default: return nil
        }
    }
}

struct StoreCard<Picture: View>: View {
    enum Size {
        case half
        case wide
    }

    var size: Size = .half
    var name: String
    var fact: String = ""
    var counter: String = ""
    var tag: String? = nil
    var rarity: MBRarity? = nil
    var edge: Color? = nil
    var soldOutBack: String? = nil
    var scene: MBArtKey? = nil
    var flat = false
    var price: StorePricePill? = nil
    var owned = false
    var action: () -> Void
    @ViewBuilder var picture: () -> Picture
    @Environment(GameStore.self) private var store

    private var pictureHeight: CGFloat { size == .wide ? 112 : 96 }
    private var height: CGFloat { size == .wide ? 200 : 168 }

    var body: some View {
        let radius: CGFloat = MB.Radius.card
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let closed: Bool = soldOutBack != nil
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 0) {
                pictureArea(closed: closed)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).mbText(.name).lineLimit(1).minimumScaleFactor(0.8)
                    if !fact.isEmpty { Text(fact).mbText(.caption, color: MB.brass).lineLimit(1) }
                    Spacer(minLength: 0)
                    HStack(spacing: MB.Space.s) {
                        if !counter.isEmpty { Text(counter).mbText(.micro).lineLimit(1).minimumScaleFactor(0.8) }
                        Spacer(minLength: 0)
                        if owned { MBStatusPill(text: "Owned", state: .ok) } else if !closed, let price { price }
                    }
                }
                .padding(MB.Space.m)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .padding(-MB.Space.l)
            .mbCard(radius: radius, lift: flat ? .flat : .card)
            .overlay { if let rarity { RarityEdge(rarity: rarity, shape: shape) } else if let edge { shape.strokeBorder(edge, lineWidth: 1.5) } }
        }
        .buttonStyle(MBPressStyle())
        .disabled(owned)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label(closed: closed))
    }

    @ViewBuilder private func pictureArea(closed: Bool) -> some View {
        ZStack(alignment: .top) {
            if let scene {
                MBPictureBand(art: scene, kind: "", height: pictureHeight)
            } else {
                Ellipse()
                    .fill(RadialGradient(colors: [MB.brassHi.opacity(0.14), .clear], center: .center, startRadius: 0, endRadius: 60))
                    .frame(width: 120, height: 80)
                picture().frame(width: 80, height: 80).frame(height: pictureHeight)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: pictureHeight)
        .saturation(closed ? 0.3 : 1)
        .overlay(alignment: .topLeading) {
            if let tag { MBStatusPill(text: tag, state: .live, overPicture: true).padding(9) }
        }
        .overlay(alignment: .topTrailing) {
            if let back = soldOutBack { MBStatusPill(text: back, state: .closed, overPicture: true).padding(9) }
        }
    }

    private func tap() {
        if let back = soldOutBack {
            MBHaptics.play(.refuse)
            store.tell("", "Sold out. " + back + ".", tone: "warn")
        } else {
            action()
        }
    }

    private func label(closed: Bool) -> String {
        var parts: [String] = [name]
        if !fact.isEmpty { parts.append(fact) }
        if closed, let back = soldOutBack { parts.append("Sold out, " + back) } else if !counter.isEmpty { parts.append(counter) }
        return parts.joined(separator: ", ")
    }
}

private struct RarityEdge: View {
    var rarity: MBRarity
    var shape: RoundedRectangle

    var body: some View {
        shape.strokeBorder(rarity.vivid, lineWidth: 1.5)
            .shadow(color: rarity.vivid.opacity(rarity.glowOpacity * 1.5), radius: rarity.glowRadius)
            .modifier(RaritySheen(on: rarity == .legendary))
            .allowsHitTesting(false)
    }
}

private struct RaritySheen: ViewModifier {
    var on: Bool

    func body(content: Content) -> some View {
        if on { content.mbSheen(cornerRadius: MB.Radius.card, period: 3) } else { content }
    }
}

struct StoreOfferCard<Inside: View, Actions: View>: View {
    var title: String
    var fact: String
    var art: String = ""
    var tag: String? = nil
    @ViewBuilder var inside: () -> Inside
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        GeometryReader { geo in
            let side: CGFloat = geo.size.width * 0.42
            ZStack(alignment: .topTrailing) {
                if let source = StoreArt.source(art) {
                    ArtLoaded(source: source, size: CGSize(width: side, height: side)) { phase in
                        if let picture = phase.image {
                            picture.resizable().scaledToFit().frame(width: side, height: side)
                                .mask(LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: UnitPoint(x: 0.35, y: 0.5)))
                        }
                    }
                    .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    if let tag { MBStatusPill(text: tag, state: .live) }
                    Text(title).mbText(.screenTitle, color: MB.brassInk).lineLimit(2)
                    Text(fact).mbText(.caption, color: MB.brassInkSoft).lineLimit(2)
                    inside()
                    actions()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MB.Space.l)
            }
        }
        .frame(minHeight: 238)
        .mbFeatureCard()
        .accessibilityElement(children: .contain)
    }
}

/// A box as its picture (box.<kind>, or the event set's picture); the drawn box only while a picture is missing.
struct BoxPicture: View {
    var kind: BoxKind
    var size: CGFloat

    var body: some View {
        BoxArt(kind: kind, size: size / 1.1)
    }

    /// The picture file of a box: the chest its opening shows.
    static func name(_ kind: BoxKind) -> String { EventBoxes.box(kind)?.art ?? "box." + kind.rawValue }
}

/// One thing inside an offer: the shared reward thumbnail with its amount, or a symbol for what has no reward picture.
struct StoreInside: Identifiable {
    var item: Unlockable? = nil
    var symbol: String = "shippingbox.fill"
    var amount: String
    var id: String { (item?.title ?? symbol) + amount }
}

struct StoreInsideRow: View {
    var items: [StoreInside]
    var size: CGFloat = 24

    var body: some View {
        HStack(spacing: MB.Space.s) {
            ForEach(items) { (i: StoreInside) in
                HStack(spacing: 3) {
                    if let item = i.item {
                        RewardThumb(item: item, size: size, opensPreview: false)
                    } else {
                        Image(systemName: i.symbol).font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(MB.brassInk)
                            .frame(width: size, height: size)
                            .background(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous).fill(MB.brassInk.opacity(0.15)))
                    }
                    Text(i.amount).mbText(.smallFigure, color: MB.brassInk).monospacedDigit().lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// An item picture standing in a card, or a symbol while the picture is missing.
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
                Image(systemName: symbol).font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(MB.ink)
                    .frame(width: size, height: size).accessibilityHidden(true)
            }
        }
    }
}

/// The longer text of an offer, shown from its info button.
struct StoreDetail: Identifiable {
    let id = UUID()
    var title: String
    var lines: [String]
}

struct StoreDetailCard: View {
    var detail: StoreDetail

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            ForEach(Array(detail.lines.enumerated()), id: \.offset) { (_: Int, line: String) in
                Text(line).textStyle(.body, tint: Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .centerSheetTitle(detail.title)
    }
}

/// A 2:1 picture (an offer or a collection) across the top of its card; nothing until the picture exists.
struct OfferPicture: View {
    var name: String

    var body: some View {
        ArtLoaded(source: StoreArt.source(name), size: CGSize(width: 430, height: 215)) { phase in
            switch phase {
            case .image(let picture):
                Color.clear
                    .aspectRatio(2, contentMode: .fit)
                    .overlay { picture.resizable().scaledToFill() }
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card - 4, style: .continuous))
                    .accessibilityHidden(true)
            case .loading:
                Color.clear
                    .aspectRatio(2, contentMode: .fit)
                    .overlay { ArtPlaceholder(shape: .rounded(0.22)) }
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card - 4, style: .continuous))
            case .missing: EmptyView()
            }
        }
    }
}

/// The open Supporter badge on player cards.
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
