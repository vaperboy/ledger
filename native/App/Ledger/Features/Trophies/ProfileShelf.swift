import SwiftUI
import GameCore
import Simulation
import Businesses

enum ShelfPicks {
    static func defIDs(_ cabinet: Cabinet, pinned: [String]) -> [String] {
        var out: [String] = []
        func add(_ id: String) { if !out.contains(id) { out.append(id) } }
        for id in pinned {
            if let item = cabinet.items.first(where: { (i: ArtifactItem) -> Bool in i.id == id }) { add(item.defID) }
        }
        for item in cabinet.sorted { add(item.defID) }
        return Array(out.prefix(ProfileLookCode.shelfSlots))
    }

    static func entry(defID: String) -> (picture: NicheCell.Picture, name: String, rarity: MBRarity?)? {
        if let card = CardCatalog.def(defID) { return (.card(card), card.name, MBRarity(card.rarity)) }
        if let def = ArtifactCatalog.def(defID) { return (.outline(def), def.name, MBRarity(def.rarity)) }
        return nil
    }
}

struct ProfileShelfSection: View {
    var trophyCount: Int
    var trophyTotal: Int

    private let session = StoreSession.shared
    @Environment(GameStore.self) private var store
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    @State private var summary: ShelfSummary?
    @State private var detail: ArtifactItem?
    @State private var showCollections = false
    @State private var expanded = false

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter, alignment: .top), count: 3)
    private let collapsed = 6

    private var collectionsDone: Int { summary?.collections.filter { (c: ShelfSummary.CollectionSummary) -> Bool in c.done }.count ?? 0 }

    private var ordered: [ShelfSummary.PieceNiche] {
        guard let summary else { return [] }
        let pinned: [ShelfSummary.PieceNiche] = local.showcase.compactMap { (id: String) -> ShelfSummary.PieceNiche? in summary.pieces.first { (p: ShelfSummary.PieceNiche) -> Bool in p.id == id } }
        return pinned + summary.pieces.filter { (p: ShelfSummary.PieceNiche) -> Bool in !local.showcase.contains(p.id) }
    }

    var body: some View {
        let cabinet: Cabinet = session.state.cabinet
        let pieces: [ShelfSummary.PieceNiche] = ordered
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Trophy shelf").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                HStack(spacing: MB.Space.xxs) {
                    MBCountText(value: Double(cabinet.items.count))
                    Text("pieces")
                }
                .mbText(.caption, color: MB.inkSoft)
            }
            if pieces.isEmpty {
                Text("Pieces from boxes, the Season Pass and auctions stand here for other players to see.").mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("empty-shelf")
            } else {
                LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                    ForEach(expanded ? pieces : Array(pieces.prefix(collapsed))) { (p: ShelfSummary.PieceNiche) in
                        Button { MBHaptics.play(.tick); detail = p.item } label: {
                            NicheCell(picture: p.card.map { NicheCell.Picture.card($0) } ?? .piece(p.item), name: p.name, plate: p.plate,
                                      rarity: p.rarity, isNew: p.isNew, locked: false)
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("artifact-" + p.item.id)
                    }
                }
                .accessibilityIdentifier("artifact-storage")
                if pieces.count > collapsed {
                    Button(expanded ? "Show fewer" : "Show all \(pieces.count)") { MBHaptics.play(.tick); withAnimation(MBMotion.enter) { expanded.toggle() } }
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        .accessibilityIdentifier("shelf-toggle")
                }
            }
            MBRowStack {
                Button { MBHaptics.play(.tick); store.push(.trophies) } label: {
                    MBRow(title: "Trophies", chevron: true, leading: { MBIconView(.trophy, size: 24, color: MB.brass) }, trailing: {
                        HStack(spacing: MB.Space.xxs) {
                            MBCountText(value: Double(trophyCount))
                            Text("of \(trophyTotal)")
                        }
                        .mbText(.rowFigure, color: MB.ink)
                    })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("profile-trophies-all")
                if let summary, !summary.collections.isEmpty {
                    Button { MBHaptics.play(.tick); showCollections = true } label: {
                        MBRow(title: "Collections", chevron: true, leading: { MBIconView(.diamond, size: 24, color: MB.brass) }, trailing: {
                            HStack(spacing: MB.Space.xxs) {
                                MBCountText(value: Double(collectionsDone))
                                Text("of \(summary.collections.count)")
                            }
                            .mbText(.rowFigure, color: MB.ink)
                        })
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("profile-collections")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile-shelf")
        .task { await session.load() }
        .task(id: cabinet.items.count) { summary = ShelfSummary.make(session.state.cabinet, claimed: season.pass.owned) }
        .onDisappear { ShelfSeen.markSeen(summary?.pieces.map { $0.id } ?? []) }
        .mbSheet(item: $detail, title: { _ in "" }, detent: .fit) { (item: ArtifactItem) in ArtifactDetailCard(item: item, onDone: { detail = nil }) }
        .mbSheet(isPresented: $showCollections, title: "Collections", detent: .full) {
            ScrollView {
                LazyVStack(spacing: MB.Space.gutter) {
                    ForEach(summary?.collections ?? []) { (c: ShelfSummary.CollectionSummary) in CollectionCard(summary: c) }
                }
                .padding(MB.Space.page)
            }
        }
    }
}

struct ProfileShelfStrip: View {
    var defIDs: [String]
    var trophies: Int

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter, alignment: .top), count: 3)

    var body: some View {
        if !defIDs.isEmpty || trophies > 0 {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Trophy shelf").mbText(.cardTitle, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    if trophies > 0 { Text(trophies == 1 ? "1 trophy" : "\(trophies) trophies").mbText(.caption, color: MB.inkSoft).monospacedDigit() }
                }
                LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                    ForEach(defIDs, id: \.self) { (id: String) in
                        if let e = ShelfPicks.entry(defID: id) {
                            NicheCell(picture: e.picture, name: e.name, plate: "", rarity: e.rarity)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityIdentifier("player-shelf")
        }
    }
}

struct ProfileCollectionRow: View {
    var itemIDs: [String]

    var body: some View {
        if !itemIDs.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Collection").mbText(.cardTitle, color: MB.ink)
                HStack(spacing: MB.Space.s) {
                    ForEach(itemIDs, id: \.self) { (id: String) in
                        LuxuryPicture(source: ArtLibrary.luxurySource(itemID: id), fit: true)
                            .padding(MB.Space.xxs)
                            .frame(width: 56, height: 56)
                            .mbWell(radius: MB.Radius.well)
                            .accessibilityLabel(Luxury.item(id)?.name ?? "Luxury item")
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MB.Space.l)
            .mbCard()
            .accessibilityIdentifier("profile-collection")
        }
    }
}
