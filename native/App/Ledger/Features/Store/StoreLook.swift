import SwiftUI
import Simulation

enum StoreTimer {
    static func text(_ seconds: Double) -> String {
        let m: Int = max(0, Int(seconds / 60))
        if m >= 1_440 { return "\(m / 1_440)d \((m % 1_440) / 60)h" }
        if m >= 60 { return "\(m / 60)h \(m % 60)m" }
        return "\(max(1, m))m"
    }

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
    var note: String? = nil
    var info: (() -> Void)? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
            : AnyLayout(HStackLayout(spacing: MB.Space.s))
        layout {
            Text(title).mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            if !type.isAccessibilitySize { Spacer(minLength: 0) }
            if let actionTitle, let action {
                Button(action: action) { Text(actionTitle) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .small))
                    .accessibilityIdentifier("store-open-all")
            }
            if let note { MBStatusPill(text: note, state: .live) }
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
        .frame(minHeight: 44)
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
        HStack(spacing: MB.Space.xs) {
            switch content {
            case .gold(let n):
                MBIconView(.coin, size: 14, color: MB.brassInk)
                Text(n.formatted()).mbText(.buttonS, color: MB.brassInk).monospacedDigit()
            case .text(let t):
                Text(t).mbText(.buttonS, color: MB.brassInk).monospacedDigit()
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.xxs)
        .frame(minHeight: 30)
        .background(Capsule().fill(MB.litBrass))
        .overlay(alignment: .top) { Capsule().fill(MB.glint.opacity(0.7)).frame(height: 1).padding(.horizontal, MB.Space.s) }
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

    enum Scene {
        case fillTop
        case fit
    }

    enum Art {
        case icon
        case cover(aspect: CGFloat)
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
    var sceneMode: Scene = .fillTop
    var art: Art = .icon
    var priceOnOwnLine = false
    var flat = false
    var price: StorePricePill? = nil
    var owned = false
    var action: () -> Void
    @ViewBuilder var picture: () -> Picture
    @Environment(GameStore.self) private var store

    private var bandHeight: CGFloat { size == .wide ? 104 : 84 }
    private var radius: CGFloat { MB.Radius.card }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let closed: Bool = soldOutBack != nil
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 0) {
                pictureArea(closed: closed)
                info(closed: closed)
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .padding(-MB.Space.l)
            .mbCard(radius: radius, lift: flat ? .flat : .card)
            .mbRarityFrame(rarity, radius: radius)
            .overlay { if rarity == nil, let edge { shape.strokeBorder(edge, lineWidth: 1.5) } }
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label(closed: closed))
        .accessibilityAddTraits(.isButton)
    }

    private func info(closed: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            if let tag { MBStatusPill(text: tag, state: .live) }
            Text(name).mbText(.name).lineLimit(1).minimumScaleFactor(0.8)
            if !fact.isEmpty { Text(fact).mbText(.caption, color: MB.brass).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
            if priceOnOwnLine {
                HStack(spacing: MB.Space.s) { stamp(closed: closed); Spacer(minLength: 0) }.padding(.top, MB.Space.xs)
            } else if !counter.isEmpty || owned || (!closed && price != nil) {
                HStack(spacing: MB.Space.s) {
                    if !counter.isEmpty { Text(counter).mbText(.micro).lineLimit(1).minimumScaleFactor(0.8) }
                    Spacer(minLength: 0)
                    stamp(closed: closed)
                }
                .padding(.top, MB.Space.xs)
            }
        }
        .padding(MB.Space.m)
    }

    @ViewBuilder private func stamp(closed: Bool) -> some View {
        if owned { MBStatusPill(text: "Owned", state: .ok) } else if !closed, let price { price }
    }

    private var topShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: radius, style: .continuous)
    }

    @ViewBuilder private func pictureArea(closed: Bool) -> some View {
        Group {
            if let scene {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: bandHeight)
                    .overlay(alignment: .top) {
                        switch sceneMode {
                        case .fillTop: MBArt(scene, contentMode: .fill)
                        case .fit: MBArt(scene, contentMode: .fit).padding(.vertical, MB.Space.xs)
                        }
                    }
                    .clipShape(topShape)
            } else {
                switch art {
                case .icon:
                    ZStack {
                        Ellipse()
                            .fill(RadialGradient(colors: [(rarity?.vivid ?? MB.brassHi).opacity(0.18), .clear], center: .center, startRadius: 0, endRadius: 60))
                            .frame(width: 120, height: 80)
                        picture().frame(width: 64, height: 64)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: bandHeight)
                case .cover(let aspect):
                    Color.clear
                        .aspectRatio(aspect, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .overlay { GeometryReader { box in picture().frame(width: box.size.width, height: box.size.height).clipped() } }
                        .clipShape(topShape)
                        .overlay(alignment: .topLeading) {
                            if let rarity, rarity > .common { RarityTag(rarity: rarity).padding(MB.Space.s) }
                        }
                }
            }
        }
        .saturation(closed ? 0.3 : 1)
        .overlay(alignment: .topTrailing) {
            if let back = soldOutBack { MBStatusPill(text: back, state: .closed, overPicture: true).padding(MB.Space.s) }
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
        if let rarity { parts.append(rarity.title) }
        if !fact.isEmpty { parts.append(fact) }
        if owned { parts.append("Owned") }
        if closed, let back = soldOutBack { parts.append("Sold out, " + back) } else if !counter.isEmpty { parts.append(counter) }
        return parts.joined(separator: ", ")
    }
}

struct StoreOfferCard<Inside: View, Actions: View>: View {
    var title: String
    var fact: String
    var art: String = ""
    var tag: String? = nil
    @ViewBuilder var inside: () -> Inside
    @ViewBuilder var actions: () -> Actions

    @State private var cardSize: CGSize = CGSize(width: MB.Space.xxl, height: MB.Space.xxl)

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let tag { MBStatusPill(text: tag, state: .live) }
            Text(title).mbText(.screenTitle, color: MB.inkBright).lineLimit(2)
            Text(fact).mbText(.caption, color: MB.brass).lineLimit(2)
            inside()
            actions()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .background(alignment: .topTrailing) { backdropArt }
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { cardSize = $0 }
        .mbFeatureCard()
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var backdropArt: some View {
        let side: CGFloat = min(cardSize.width * 0.42, cardSize.height)
        if let source = StoreArt.source(art) {
            ArtLoaded(source: source, size: CGSize(width: side, height: side)) { phase in
                if let picture = phase.image {
                    picture.resizable().scaledToFit().frame(width: side, height: side)
                        .mask(LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: UnitPoint(x: 0.35, y: 0.5)))
                }
            }
            .accessibilityHidden(true)
        }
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
                HStack(spacing: MB.Space.xxs) {
                    if let item = i.item {
                        RewardThumb(item: item, size: size, opensPreview: false)
                    } else {
                        MBSymbolView(i.symbol, size: size * 0.5, weight: .bold).foregroundStyle(MB.brass)
                            .frame(width: size, height: size)
                            .background(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous).fill(MB.brass.opacity(0.15)))
                    }
                    Text(i.amount).mbText(.smallFigure, color: MB.inkBright).monospacedDigit().lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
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
