import SwiftUI
import Simulation

/// Store colours, drawn from the game's rarity and brass tokens.
enum StoreColors {
    static let purple = MBRarity.epic.vivid
    static let violet = MBRarity.epic.vivid
    static let blue = MBRarity.rare.vivid
    static let cyan = MB.info
    static let green = MB.gain
    static let orange = MBRarity.legendary.vivid
    static let red = MB.loss
    static let pink = MBRarity.epic.color
    static let yellow = MB.brassHi
    static let priceInk = MB.brassInk
    static let night = MB.groundDeep
    static let corner: CGFloat = MB.Radius.card

    static func gradient(_ c: Color) -> LinearGradient {
        LinearGradient(colors: [c, c.opacity(0.78)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension BoxRarity {
    /// The bright card colour of a rarity on the Store shelf.
    var storeTint: Color {
        MBRarity(self).vivid
    }
}

/// A yellow price button: a gold price, or any label such as an App Store price. Tiles use the lower one.
struct StorePriceLabel: View {
    var text: String
    var gold: Bool = false
    var minHeight: CGFloat = 48

    var body: some View {
        let small: Bool = minHeight < 44
        HStack(spacing: small ? 4 : 6) {
            if gold { MBCoin(size: small ? 15 : 20) }
            Text(text).mbText(small ? .buttonS : .button, color: MB.brassInk).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, small ? Theme.Space.s : Theme.Space.m)
        .frame(maxWidth: .infinity, minHeight: minHeight)
        .background(Capsule().fill(MB.litBrass))
    }
}

/// The time left on a real deadline, as "Ends in 5h 12m".
struct StoreTimer: View {
    var ends: Date
    /// Plain text for a section title; the dark chip is for a timer that sits on a picture.
    var bare: Bool = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { tl in
            let s: Double = ends.timeIntervalSince(tl.date)
            HStack(spacing: 4) {
                Image(systemName: "timer").font(.caption.weight(.bold))
                Text("Ends in " + StoreTimer.text(s)).mbText(.pill).monospacedDigit()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, bare ? 0 : 8).padding(.vertical, 4)
            .background(Capsule().fill(Color.black.opacity(bare ? 0 : 0.45)))
        }
    }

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

/// The angled colour cut across a tile.
struct StoreCut: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.30))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.58))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// The backing of every Store tile: its colour lit from above with a darker angled cut, so no tile is a flat block.
struct StoreTileBack: View {
    var tint: Color

    var body: some View {
        ZStack {
            LinearGradient(colors: [tint, tint.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color.white.opacity(0.4), Color.white.opacity(0)], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 2, endRadius: 120)
            StoreCut().fill(LinearGradient(colors: [StoreColors.night.opacity(0.35), StoreColors.night.opacity(0.8)], startPoint: .top, endPoint: .bottom))
        }
    }
}

/// The dark fade that carries a tile's overlaid name.
struct StoreScrim: View {
    var body: some View {
        LinearGradient(stops: [Gradient.Stop(color: Color.black.opacity(0), location: 0),
                               Gradient.Stop(color: Color.black.opacity(0.55), location: 0.55),
                               Gradient.Stop(color: Color.black.opacity(0.85), location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
    }
}

/// A scene picture cropped to fill the space it is given.
struct StoreFill: View {
    var source: ArtSource

    var body: some View {
        GeometryReader { geo in
            ArtLoaded(source: source, size: geo.size) { phase in
                switch phase {
                case .image(let picture): Color.clear.overlay { picture.resizable().scaledToFill() }
                case .loading: Color.clear.overlay { ArtPlaceholder(shape: .rounded(0.22)) }
                case .missing: EmptyView()
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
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
        HStack(spacing: Theme.Space.s) {
            ForEach(items) { (i: StoreInside) in
                HStack(spacing: 3) {
                    if let item = i.item {
                        RewardThumb(item: item, size: size, opensPreview: false)
                    } else {
                        Image(systemName: i.symbol).font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white)
                            .frame(width: size, height: size)
                            .background(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous).fill(Color.black.opacity(0.35)))
                    }
                    Text(i.amount).font(.caption.weight(.heavy)).monospacedDigit().foregroundStyle(.white).lineLimit(1)
                        .shadow(color: .black.opacity(0.6), radius: 2)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The bar along the bottom of a tile: what is left on the dark side, the price on the yellow side.
struct StoreTileBar<Price: View>: View {
    var left: String = ""
    var height: CGFloat = 36
    @ViewBuilder var price: () -> Price

    var body: some View {
        HStack(spacing: 0) {
            if !left.isEmpty {
                Text(left).mbText(.micro, color: .white).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, Theme.Space.s)
                    .frame(maxHeight: .infinity)
                    .background(StoreColors.night)
            }
            price().frame(maxWidth: .infinity)
        }
        .frame(height: height)
        .background(StoreColors.night)
    }
}

/// A picture-first tile: the art fills it with the name, one key fact and what is inside over it,
/// and a bar along the bottom with what is left and the price.
struct StoreTile<Art: View, Price: View>: View {
    var title: String
    var fact: String = ""
    var inside: [StoreInside] = []
    /// The dark side of the bottom bar, such as "REMAINING 2/3".
    var left: String = ""
    var tag: String? = nil
    var tagTint: Color = StoreColors.yellow
    var tint: Color
    var height: CGFloat = 172
    /// A scene picture covers the whole tile; an item picture stands in its upper part.
    var fills: Bool = false
    var ring: Bool = false
    /// A full-width tile prints its name larger.
    var wide: Bool = false
    var barHeight: CGFloat = 36
    @ViewBuilder var art: () -> Art
    @ViewBuilder var price: () -> Price

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: StoreColors.corner, style: .continuous)
        let face: CGFloat = height - barHeight
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                StoreTileBack(tint: tint)
                art()
                    .frame(maxWidth: .infinity)
                    .frame(height: fills ? face : face * 0.78)
                    .frame(maxHeight: .infinity, alignment: .top)
                StoreScrim().frame(height: face * 0.6).frame(maxHeight: .infinity, alignment: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).mbText(.cardTitle, color: .white)
                        .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                        .shadow(color: Color.black.opacity(0.7), radius: 2, y: 1)
                    if !fact.isEmpty {
                        Text(fact).mbText(.smallFigure, color: MB.brassHi).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    if !inside.isEmpty { StoreInsideRow(items: inside, size: wide ? 30 : 22) }
                }
                .padding(.horizontal, 7).padding(.bottom, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: face)
            .clipped()
            StoreTileBar(left: left, height: barHeight, price: price)
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topLeading) {
            if let tag {
                Text(tag).mbText(.pill, color: MB.brassInk)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(MB.litBrass))
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(ring ? StoreColors.yellow : Color.white.opacity(0.18), lineWidth: ring ? 2 : 1))
        .contentShape(Rectangle())
    }
}

/// A full-width offer: its picture across the top, the name, one key fact and what is inside on the fade over it,
/// the buttons below. The longer description stays behind the info button.
struct StoreHero<Actions: View>: View {
    var title: String
    var fact: String = ""
    var inside: [StoreInside] = []
    var tint: Color
    var tag: String? = nil
    var ends: Date? = nil
    var art: String = ""
    /// An item picture for an offer that has no scene picture of its own.
    var item: String = ""
    /// Height kept clear for the picture above the name.
    var top: CGFloat = 96
    var infoID: String = ""
    var info: (() -> Void)? = nil
    @ViewBuilder var actions: () -> Actions

    @ViewBuilder private func artLayer(_ source: ArtSource?, piece: Bool) -> some View {
        ArtLoaded(source: source, size: CGSize(width: 430, height: 430)) { phase in
            switch phase {
            case .image(let img):
                if piece {
                    img.resizable().scaledToFit().frame(height: top + 44)
                        .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, Theme.Space.m).padding(.top, Theme.Space.xs)
                } else {
                    Color.clear.aspectRatio(2, contentMode: .fit).overlay { img.resizable().scaledToFill() }.clipped()
                }
            case .loading:
                if piece {
                    Color.clear.frame(height: top + 44)
                } else {
                    Color.clear.aspectRatio(2, contentMode: .fit).overlay { ArtPlaceholder(shape: .rounded(0.22)) }.clipped()
                }
            case .missing: EmptyView()
            }
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: StoreColors.corner, style: .continuous)
        let source: ArtSource? = StoreArt.source(art) ?? StoreArt.source(item)
        let isPiece = StoreArt.source(art) == nil
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Color.clear.frame(height: source == nil ? min(top, 34) : top)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).mbText(.momentTitle, color: .white)
                    .lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
                    .shadow(color: Color.black.opacity(0.7), radius: 3, y: 1)
                if !fact.isEmpty {
                    Text(fact).mbText(.smallFigure, color: MB.brassHi).lineLimit(1).minimumScaleFactor(0.7)
                }
                if !inside.isEmpty { StoreInsideRow(items: inside, size: 30).padding(.top, 2) }
            }
            actions()
        }
        .padding(Theme.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                StoreTileBack(tint: tint)
                artLayer(source, piece: isPiece)
                StoreScrim()
            }
            .accessibilityHidden(true)
        }
        .overlay(alignment: .topLeading) {
            HStack(spacing: 0) {
                if let tag {
                    Text(tag).mbText(.pill, color: MB.brassInk)
                        .padding(.horizontal, 8).padding(.vertical, 4).background(Capsule().fill(MB.litBrass))
                }
                if let ends { StoreTimer(ends: ends) }
            }
        }
        .overlay(alignment: .topTrailing) {
            if let info {
                Button { MBHaptics.play(.tick); info() } label: {
                    Image(systemName: "info.circle.fill").font(.title3).symbolRenderingMode(.palette).foregroundStyle(.white, Color.black.opacity(0.45))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("About " + title)
                .accessibilityIdentifier(infoID)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .padding(.horizontal, Theme.Space.m)
    }
}

/// An item picture standing in a tile, or a white symbol while the picture is missing.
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
                Image(systemName: symbol).font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white)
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
        HStack(spacing: 3) {
            Image(systemName: "heart.fill").font(.caption2.weight(.bold))
            Text(SupporterBadge.name).font(.caption2.weight(.heavy))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(Capsule().fill(StoreColors.pink))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SupporterBadge.name)
        .accessibilityIdentifier("supporter-mark")
    }
}
