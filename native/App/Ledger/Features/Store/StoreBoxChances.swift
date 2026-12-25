import SwiftUI
import Simulation

enum BoxChances {
    struct Line: Identifiable, Equatable {
        var title: String
        var shares: [BoxRarity: Double]
        var id: String { title }
        var total: Double { shares.values.reduce(0, +) }
    }

    static func sizes(_ kind: BoxKind) -> [BoxKind] {
        if kind == .free { return [.free, .cabinet] }
        return StoreOdds.family(kind).filter { (k: BoxKind) -> Bool in !k.isEvent || EventBoxes.box(k) != nil }
    }

    static func title(_ prize: BoxPrizeClass, cash: ((Int) -> String)?) -> String {
        switch prize {
        case .cosmetic: return "A look"
        case .artifact: return "A piece"
        case .gold(let amount): return StoreText.gold(amount)
        case .money(let amount): return cash?(amount) ?? "Game money"
        case .profileCard: return "Profile card"
        case .companyCard: return "Company card"
        }
    }

    static func lines(_ kind: BoxKind, cash: ((Int) -> String)? = nil) -> [Line] {
        var out: [Line] = []
        for row in BoxOdds.rows(kind) where row.weight > 0 {
            let name: String = title(row.prize, cash: cash)
            if let at = out.firstIndex(where: { (l: Line) -> Bool in l.title == name }) {
                out[at].shares[row.rarity, default: 0] += row.percent
            } else {
                out.append(Line(title: name, shares: [row.rarity: row.percent]))
            }
        }
        return out.enumerated().sorted { (a: EnumeratedSequence<[Line]>.Element, b: EnumeratedSequence<[Line]>.Element) -> Bool in
            a.element.total != b.element.total ? a.element.total > b.element.total : a.offset < b.offset
        }.map { (x: EnumeratedSequence<[Line]>.Element) -> Line in x.element }
    }

    static func only(_ kind: BoxKind) -> [GoldCosmetic] {
        (EventBoxes.box(kind)?.items ?? []).compactMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) }
            .sorted { (a: GoldCosmetic, b: GoldCosmetic) -> Bool in a.rarity.rank != b.rarity.rank ? a.rarity.rank > b.rarity.rank : a.item.title < b.item.title }
    }

    static func headline(_ kind: BoxKind) -> String {
        if kind == .free { return "Free from the Season Pass" }
        let count: Int = only(kind).count
        return count == 0 ? StoreChances.headline(kind) : count == 1 ? "1 prize only won here" : "\(count) prizes only won here"
    }

    static func run(_ sinceRare: Int) -> String {
        sinceRare == 1 ? "1 box in a row with nothing rare" : "\(sinceRare) boxes in a row with nothing rare"
    }
}

struct StorePrizeTile: View {
    var prize: GoldCosmetic
    var identifier: String
    var action: () -> Void

    var body: some View {
        let tone: MBRarity = MBRarity(prize.rarity)
        Button { MBHaptics.play(.tick); action() } label: {
            VStack(spacing: MB.Space.xxs) {
                GeometryReader { (g: GeometryProxy) in
                    StorePrizeArt(reward: prize.item, width: g.size.width, height: g.size.height)
                        .frame(width: g.size.width, height: g.size.height)
                        .clipped()
                }
                .aspectRatio(1, contentMode: .fit)
                .storeTile(edge: tone.vivid.opacity(0.7), radius: MBStoreTone.tileRadius)
                Text(prize.item.title).storeText(.note).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(prize.item.title + ", " + tone.title)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }
}

struct StorePrizeGrid: View {
    var title: String
    var prizes: [GoldCosmetic]
    var prefix: String
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var open = false

    static let few = 4

    var body: some View {
        VStack(alignment: .leading, spacing: MBStoreTone.gap) {
            HStack {
                Text(title).storeText(.name).accessibilityAddTraits(.isHeader)
                Spacer(minLength: MB.Space.s)
                if prizes.count > Self.few {
                    Button(open ? "See fewer" : "See all \(prizes.count)") { MBHaptics.play(.tick); open.toggle() }
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        .accessibilityIdentifier(prefix + "all-prizes")
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: type.isAccessibilitySize ? 2 : 4), spacing: MB.Space.s) {
                ForEach(open ? prizes : Array(prizes.prefix(Self.few))) { (c: GoldCosmetic) in
                    StorePrizeTile(prize: c, identifier: prefix + "prize-" + c.id) { store.push(.storeLook(c.id), hereWhenLocked: true) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StoreBoxChancesPage: View {
    var kind: BoxKind
    @State private var picked: BoxKind?
    private let session = StoreSession.shared

    private var current: BoxKind { picked ?? kind }

    var body: some View {
        let sizes: [BoxKind] = BoxChances.sizes(kind)
        let only: [GoldCosmetic] = BoxChances.only(current)
        StorePageFrame(title: "Chances and rules") {
            BoxPicture(kind: current, size: 96)
                .frame(maxWidth: .infinity)
            if sizes.count > 1 {
                StoreTierPicker(kinds: sizes, selected: current, pick: { (k: BoxKind) in picked = k }, identifier: "chances-tier-")
            }
            VStack(spacing: MB.Space.xs) {
                Text(EventBoxes.box(current)?.fullTitle ?? current.title).storeText(.name, MBStoreTone.gold)
                StoreHeadline(title: BoxChances.headline(current), line: "The same for everyone, however much you spend.")
            }
            .frame(maxWidth: .infinity)
            BoxChanceTable(kind: current)
            if !only.isEmpty { StorePrizeGrid(title: "Only in this box", prizes: only, prefix: "chances-").id(current) }
            worth
            if current.isPaid { BoxGuarantee(sinceRare: session.state.pity.sinceRare, text: session.state.pity.text) }
        }
        .accessibilityIdentifier("store-box-chances")
    }

    private var worth: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("What a box is worth").storeText(.name).accessibilityAddTraits(.isHeader)
            BoxWorthText(kind: current)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("chances-worth")
    }
}

struct BoxChanceTable: View {
    var kind: BoxKind

    var body: some View {
        let shares: [(rarity: BoxRarity, percent: Double)] = StoreOdds.shares(kind)
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: MB.Space.xs) {
                Text("Prize").storeText(.note, MBStoreTone.faint).frame(maxWidth: .infinity, alignment: .leading)
                ForEach(shares, id: \.rarity) { (share: (rarity: BoxRarity, percent: Double)) in head(share.rarity, share.percent) }
            }
            .padding(.bottom, MB.Space.xs)
            ForEach(BoxChances.lines(kind, cash: StoreSession.shared.cashText)) { (line: BoxChances.Line) in
                Rectangle().fill(MBStoreTone.ink.opacity(0.15)).frame(height: 1)
                row(line, rarities: shares.map { (share: (rarity: BoxRarity, percent: Double)) -> BoxRarity in share.rarity })
            }
        }
        .padding(MB.Space.s)
        .storeTile(radius: MBStoreTone.tileRadius)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chances-table")
    }

    private func head(_ rarity: BoxRarity, _ percent: Double) -> some View {
        VStack(spacing: MB.Space.xxs) {
            Text(StoreOdds.percentText(percent)).storeText(.name).monospacedDigit()
            Text(rarity.title).storeText(.note, MBStoreTone.soft)
            Capsule().fill(MBRarity(rarity).vivid).frame(height: 4)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .frame(width: 54)
        .accessibilityElement(children: .combine)
    }

    private func row(_ line: BoxChances.Line, rarities: [BoxRarity]) -> some View {
        HStack(spacing: MB.Space.xs) {
            Text(line.title).storeText(.note).lineLimit(2).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(rarities, id: \.self) { (rarity: BoxRarity) in
                Text(line.shares[rarity].map { (percent: Double) -> String in StoreOdds.percentText(percent) } ?? "-")
                    .storeText(.note, line.shares[rarity] == nil ? MBStoreTone.faint : MBStoreTone.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(width: 54)
            }
        }
        .frame(minHeight: MB.Space.touch)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.title + ", " + rarities.compactMap { (rarity: BoxRarity) -> String? in
            line.shares[rarity].map { (percent: Double) -> String in rarity.title + " " + StoreOdds.percentText(percent) }
        }.joined(separator: ", "))
    }
}

struct BoxGuarantee: View {
    var sinceRare: Int
    var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(BoxChances.run(sinceRare)).storeText(.name).monospacedDigit().accessibilityAddTraits(.isHeader)
            HStack(spacing: MB.Space.xs) {
                ForEach(1...BoxPity.threshold, id: \.self) { (step: Int) in bar(step) }
            }
            .accessibilityHidden(true)
            Text(text + " All boxes and card packs you pay for share this count.").storeText(.note, MBStoreTone.soft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .storeTile()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chances-guarantee")
    }

    @ViewBuilder private func bar(_ step: Int) -> some View {
        if step == BoxPity.threshold {
            Capsule().strokeBorder(MBStoreTone.gold, lineWidth: 2).frame(height: 8)
        } else {
            Capsule().fill(step <= sinceRare ? MBStoreTone.ink : MBStoreTone.ink.opacity(0.2)).frame(height: 8)
        }
    }
}
