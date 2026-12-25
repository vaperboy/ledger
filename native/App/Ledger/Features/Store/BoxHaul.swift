import SwiftUI
import Businesses
import Simulation

enum PieceFate: Equatable {
    case sold(Int)
    case listed
}

@MainActor @Observable
final class PieceDesk {
    private(set) var fates: [String: PieceFate] = [:]
    private(set) var busy = false
    private(set) var refusal: String?
    @ObservationIgnored private let session = StoreSession.shared

    func open(_ items: [ArtifactItem]) -> [ArtifactItem] {
        items.filter { fates[$0.id] == nil && session.state.cabinet.contains($0.id) }
    }

    func sell(_ items: [ArtifactItem]) async {
        let todo: [ArtifactItem] = open(items)
        guard !busy else { return }
        guard !todo.isEmpty else { refusal = "This piece is no longer in your collection."; return }
        busy = true
        refusal = nil
        let prices: [String: Int] = Dictionary(uniqueKeysWithValues: todo.map { ($0.id, session.quickPrice($0)) })
        if await session.quickSell(todo) != nil {
            for item in todo where !session.state.cabinet.contains(item.id) { fates[item.id] = .sold(prices[item.id] ?? 0) }
        }
        if todo.contains(where: { (i: ArtifactItem) -> Bool in fates[i.id] == nil }) { refusal = session.problem ?? "Not sold. Try again." }
        busy = false
    }

    func markListed(_ item: ArtifactItem) { fates[item.id] = .listed }
}

struct PieceActions: View {
    var item: ArtifactItem
    var desk: PieceDesk
    @Environment(GameStore.self) var store
    private let session = StoreSession.shared
    @State private var listing: ArtifactItem?

    var body: some View {
        if let fate = desk.fates[item.id] {
            switch fate {
            case .sold(let price):
                VStack(spacing: MB.Space.xs) {
                    HStack(spacing: MB.Space.s) {
                        MBPill(text: "Sold", direction: .flat)
                        MBRollingFigure(value: Double(price), format: { (v: Double) -> String in session.money(Int(v)) }, start: .zero, feedback: true)
                            .mbText(.cardFigure)
                    }
                    Text("The cash is in your account.").mbText(.caption, color: MB.inkSoft)
                }
            case .listed:
                VStack(spacing: MB.Space.xs) {
                    MBPill(text: "At auction", direction: .flat)
                    Text("Follow it in the Auctions app.").mbText(.caption, color: MB.inkSoft)
                }
            }
        } else if item.isBound {
            LockNote(text: "Bound to your account: it cannot be sold or traded.")
        } else if session.canSellForCash && StoreGate.access(countryCode: nil) != .hidden {
            VStack(spacing: MB.Space.xs) {
                HStack(spacing: MB.Space.s) {
                    sell
                    auction
                }
                if let why = desk.refusal {
                    Text(why).mbText(.caption, color: MB.loss).multilineTextAlignment(.center)
                        .accessibilityIdentifier("piece-refusal")
                }
            }
            .mbSheet(item: $listing, title: { _ in "Put it up for auction" }, detent: .page) { (piece: ArtifactItem) in
                ListingCard(item: piece) { (listed: Bool) in
                    listing = nil
                    if listed { desk.markListed(piece) }
                }
            }
        } else {
            Text("Open a game to sell it for game money.").mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
        }
    }

    @ViewBuilder private var sell: some View {
        let label = Text("Sell for \(session.money(session.quickPrice(item)))").lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
        if CardCatalog.def(forItem: item.id) != nil {
            Button { Task { await desk.sell([item]) } } label: { label }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .disabled(desk.busy)
                .accessibilityIdentifier("piece-sell")
        } else {
            Button { Task { await desk.sell([item]) } } label: { label }
                .buttonStyle(MBPrimaryButtonStyle(size: .small))
                .disabled(desk.busy)
                .accessibilityIdentifier("piece-sell")
        }
    }

    @ViewBuilder private var auction: some View {
        if !session.auctionsOpen {
            off("Auctions closed")
        } else if !store.levelOpen(.auctions) {
            off("Auction at level \(FeatureUnlocks.unlockLevel(.auctions))")
        } else {
            Button { MBHaptics.play(.tick); listing = item } label: { Text("Auction").frame(maxWidth: .infinity) }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .disabled(desk.busy)
                .accessibilityIdentifier("piece-auction")
        }
    }

    private func off(_ text: String) -> some View {
        Button {} label: { Text(text).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity) }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .disabled(true)
            .accessibilityHint(text)
            .accessibilityIdentifier("piece-auction-off")
    }
}

struct HaulEntry: Identifiable {
    enum Kind { case cosmetic, artifact, gold, cash }
    var id: String
    var kind: Kind
    var title: String
    var rarity: BoxRarity
    var count = 1
    var detail = ""
    var goldTotal = 0
    var cosmetic: GoldCosmetic?
    var artifact: ArtifactDef?
    var item: ArtifactItem?

    static func group(_ results: [BoxResult]) -> [HaulEntry] {
        var order: [String] = []
        var map: [String: HaulEntry] = [:]
        for r in results {
            var entry: HaulEntry
            switch r.content {
            case .cosmetic(let id):
                let c: GoldCosmetic? = GoldCosmetics.cosmetic(id)
                entry = HaulEntry(id: "c|" + id, kind: .cosmetic, title: c?.item.title ?? "Cosmetic", rarity: r.rarity, detail: c?.kindLabel ?? "Cosmetic", cosmetic: c)
            case .artifact(let item):
                let def: ArtifactDef? = ArtifactCatalog.def(item.defID)
                entry = HaulEntry(id: "a|" + item.id, kind: .artifact, title: def?.name ?? "Artifact", rarity: r.rarity, detail: ArtifactCatalog.label(item), artifact: def, item: item)
            case .gold(let g, _):
                entry = HaulEntry(id: "g|" + r.rarity.rawValue, kind: .gold, title: "Gold", rarity: r.rarity, goldTotal: g)
            case .money:
                entry = HaulEntry(id: "m|" + r.rarity.rawValue, kind: .cash, title: "Cash prize", rarity: r.rarity, detail: "To your account")
            }
            if var old = map[entry.id] {
                old.count += 1
                old.goldTotal += entry.goldTotal
                map[entry.id] = old
            } else {
                order.append(entry.id)
                map[entry.id] = entry
            }
        }
        return order.compactMap { map[$0] }.sorted { (a: HaulEntry, b: HaulEntry) -> Bool in
            if a.rarity.rank != b.rarity.rank { return a.rarity.rank > b.rarity.rank }
            return a.title != b.title ? a.title < b.title : a.id < b.id
        }
    }

    var unlockable: Unlockable {
        switch kind {
        case .cosmetic:
            return cosmetic.map { (c: GoldCosmetic) -> Unlockable in Unlockable(c) } ?? .other(title)
        case .artifact:
            if let item { return .piece(item) }
            return artifact.map { (d: ArtifactDef) -> Unlockable in .pieceDef(d) } ?? .other(title)
        case .gold: return .gold(goldTotal)
        case .cash: return .cash("Cash prize")
        }
    }

    var line: String {
        if kind == .gold { return rarity.title + ", +" + goldTotal.formatted() }
        if count == 1 && !detail.isEmpty { return rarity.title + ", " + detail }
        return rarity.title
    }
}
