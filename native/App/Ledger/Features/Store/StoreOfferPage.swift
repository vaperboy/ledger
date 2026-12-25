import SwiftUI
import Countries
import Simulation

enum StorePageOffer: Identifiable, Equatable {
    case itemSet(ItemBundle)
    case starter(StarterPack)
    case bundle(BundleSummary)

    var id: String {
        switch self {
        case .itemSet(let b): return "set." + b.id
        case .starter: return "starter"
        case .bundle(let s): return "bundle." + s.id
        }
    }

    var good: GoldGood {
        switch self {
        case .itemSet(let b): return .itemSet(b)
        case .starter(let s): return .starter(s)
        case .bundle(let s): return .boxBundle(s.bundle)
        }
    }

    var title: String {
        switch self {
        case .itemSet(let b): return b.title
        case .starter: return "Starter pack"
        case .bundle(let s): return s.title
        }
    }

    var saving: Int {
        switch self {
        case .itemSet(let b): return b.singlesPrice - b.price
        case .starter(let s): return s.singlesPrice - s.price
        case .bundle(let s): return s.bundle.singlesPrice - s.bundle.price
        }
    }

    var usual: Int { good.price + saving }
}

struct StoreOfferPage: View {
    var offer: StorePageOffer
    var close: () -> Void
    var buy: (GoldGood) -> Void

    var body: some View {
        ZStack(alignment: .top) {
            StoreLookGround(strength: 0.3)
            VStack(spacing: 0) {
                HStack {
                    MBRoundButton(icon: .back, label: "Back", size: 44) { MBHaptics.play(.close); close() }
                        .accessibilityIdentifier("popup-close")
                    Spacer(minLength: 0)
                    MBGoldPill(id: "store-offer", showsPlus: false)
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.s)
                ScrollView {
                    VStack(spacing: MB.Space.l) {
                        picture
                        Text(offer.title).storeText(.hero).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        contents
                    }
                    .padding(.horizontal, MBStoreTone.side)
                    .padding(.vertical, MB.Space.m)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                bar
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("store-offer-page")
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous) }

    @ViewBuilder private var picture: some View {
        switch offer {
        case .itemSet(let b):
            if b.isMatching {
                StoreSetStage(items: b.items).clipShape(shape)
            } else {
                StoreSetPicture(items: b.items)
            }
        case .starter(let s):
            boxes(s.boxes.flatMap { (b: (kind: BoxKind, count: Int)) -> [BoxKind] in Array(repeating: b.kind, count: b.count) }, art: nil)
        case .bundle(let s):
            boxes(Array(repeating: s.bundle.kind, count: min(3, s.bundle.count)), art: "offer.boxbundle." + s.bundle.id)
        }
    }

    @ViewBuilder private func boxes(_ kinds: [BoxKind], art: String?) -> some View {
        if let art, StoreArt.source(art) != nil {
            PurchasePagePicture(art: art)
        } else {
            StoreBoxStack(kinds: kinds, size: 150).frame(height: 200)
        }
    }

    @ViewBuilder private var contents: some View {
        switch offer {
        case .itemSet(let b):
            if !StorePlayer.places(b.items).isEmpty {
                Text(StorePlayer.places(b.items)).storeText(.body, MBStoreTone.soft).multilineTextAlignment(.center)
            }
            VStack(spacing: MB.Space.s) {
                ForEach(b.items) { (c: GoldCosmetic) in piece(c) }
            }
        case .starter(let s):
            VStack(spacing: MB.Space.s) {
                ForEach(Array(s.boxes.enumerated()), id: \.offset) { (_: Int, b: (kind: BoxKind, count: Int)) in box(b.kind, count: b.count) }
            }
            Text("One per player.").storeText(.note, MBStoreTone.soft)
        case .bundle(let s):
            box(s.bundle.kind, count: s.bundle.count)
            if !s.counter.isEmpty { Text(s.counter).storeText(.note, MBStoreTone.faint) }
        }
    }

    private func piece(_ c: GoldCosmetic) -> some View {
        HStack(spacing: MB.Space.m) {
            StoreTileArt(reward: c.item)
                .frame(width: 92, height: 92)
                .background(RadialGradient(colors: [MBRarity(c.rarity).vivid.opacity(0.55), MBStoreTone.shelf], center: .center, startRadius: 0, endRadius: 80))
                .clipShape(RoundedRectangle(cornerRadius: MBStoreTone.tileRadius, style: .continuous))
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(c.item.title).storeText(.name)
                Text(c.rarity.title + " \u{00B7} " + c.item.kindLabel).storeText(.note, MBStoreTone.soft)
                if let price = StoreRotation.price(c) {
                    Text("Alone " + StoreText.gold(price)).storeText(.note, MBStoreTone.faint)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(MB.Space.s)
        .storeTile()
        .accessibilityElement(children: .combine)
    }

    private func box(_ kind: BoxKind, count: Int) -> some View {
        HStack(spacing: MB.Space.m) {
            BoxPicture(kind: kind, size: 76)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("\(count) \u{00D7} " + kind.title).storeText(.name)
                Text(StoreOdds.line(kind)).storeText(.note, MBStoreTone.soft)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(MB.Space.s)
        .storeTile()
        .accessibilityElement(children: .combine)
    }

    private var bar: some View {
        VStack(spacing: MB.Space.xs) {
            if offer.saving > 0 {
                HStack(spacing: MB.Space.s) {
                    Text(offer.usual.formatted()).storeText(.name, MBStoreTone.faint).strikethrough().monospacedDigit()
                    StoreSaveMark(amount: offer.saving)
                }
                .accessibilityElement(children: .combine)
            }
            Button { MBHaptics.play(.tick); buy(offer.good) } label: { StoreCoinLabel(lead: "Buy for", amount: offer.good.price) }
                .buttonStyle(MBStoreGoldButtonStyle(wide: true))
                .accessibilityIdentifier("store-offer-buy")
        }
        .padding(.horizontal, MBStoreTone.side)
        .padding(.vertical, MB.Space.s)
    }
}
