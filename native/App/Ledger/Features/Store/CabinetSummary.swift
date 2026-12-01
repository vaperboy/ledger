import Simulation

struct CabinetSummary: ScreenSummary {
    struct PieceNiche: Equatable, Sendable, Identifiable {
        var item: ArtifactItem
        var card: CardDef?
        var name: String
        var plate: String
        var rarity: MBRarity?
        var isNew: Bool
        var id: String { item.id }
    }

    struct MemberNiche: Equatable, Sendable, Identifiable {
        var defID: String
        var def: ArtifactDef?
        var item: ArtifactItem?
        var owned: Bool
        var id: String { defID }
    }

    struct CollectionSummary: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var blurb: String
        var picture: String
        var members: [MemberNiche]
        var have: Int
        var total: Int
        var rewardID: String
        var rewardTitle: String?
        var claimed: Bool
        var done: Bool
    }

    var pieces: [PieceNiche]
    var collections: [CollectionSummary]

    @MainActor static func make(_ cabinet: Cabinet, claimed: Set<String>) -> CabinetSummary {
        let pieces: [PieceNiche] = cabinet.sorted.map { (item: ArtifactItem) -> PieceNiche in
            let def: ArtifactDef? = ArtifactCatalog.def(item.defID)
            let card: CardDef? = CardCatalog.def(forItem: item.id)
            let rarity: BoxRarity? = def?.rarity ?? card?.rarity
            return PieceNiche(item: item, card: card, name: card?.name ?? def?.name ?? "Artifact", plate: ArtifactCatalog.label(item),
                              rarity: rarity.map { MBRarity($0) }, isNew: CabinetSeen.isNew(item.id))
        }
        let collections: [CollectionSummary] = ArtifactCatalog.collections.map { (col: ArtifactCollection) -> CollectionSummary in
            let p: (have: Int, total: Int) = cabinet.progress(col)
            let members: [MemberNiche] = col.members.map { (id: String) -> MemberNiche in
                MemberNiche(defID: id, def: ArtifactCatalog.def(id), item: cabinet.items.first { $0.defID == id }, owned: cabinet.owns(id))
            }
            return CollectionSummary(id: col.id, name: col.name, blurb: col.blurb, picture: "collection." + col.id, members: members, have: p.have, total: p.total,
                                     rewardID: col.rewardID, rewardTitle: GoldCosmetics.cosmetic(col.rewardID)?.item.title,
                                     claimed: claimed.contains(col.rewardID), done: cabinet.isComplete(col))
        }
        return CabinetSummary(pieces: pieces, collections: collections)
    }
}
