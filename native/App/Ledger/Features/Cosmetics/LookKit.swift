import SwiftUI
import GameCore
import Simulation

enum LookKit {
    static func reward(_ look: [String: String], _ kind: SeasonReward.Kind) -> SeasonReward? {
        look[kind.rawValue].flatMap { SeasonRewards.item($0) }
    }

    static func tint(_ r: SeasonReward) -> UInt32 { r.colors.first ?? 0xD6B889 }

    static func deep(_ r: SeasonReward) -> UInt32 { r.colors.count > 1 ? r.colors[1] : EmblemCatalog.mix(tint(r), 0x000000, 0.7) }

    static func accent(_ look: [String: String]) -> Color? {
        reward(look, .theme).map { MB.swatch(tint($0)) }
    }

    static func plate(_ r: SeasonReward) -> LinearGradient {
        LinearGradient(colors: [MB.swatch(EmblemCatalog.mix(deep(r), tint(r), 0.22)), MB.swatch(deep(r))], startPoint: .top, endPoint: .bottom)
    }

    static func ink(_ r: SeasonReward) -> Color { MB.swatch(tint(r)) }

    static func card(_ look: [String: String], cabinet: Cabinet) -> CardDef? {
        guard let id = look[SeasonPass.profileCardKey], cabinet.contains(id), let d = CardCatalog.def(forItem: id), d.kind == .profile else { return nil }
        return d
    }

    @MainActor static func company(_ store: GameStore) -> String {
        store.engine?.state.companies.first { $0.status.isLive }?.name ?? ""
    }
}

extension LookKit {
    static func item(_ id: String) -> SeasonReward? {
        id.isEmpty ? nil : SeasonRewards.item(id)
    }

    static func companyBackdrop(_ e: GameEngine, _ companyID: Int) -> SeasonReward? {
        item(e.companyBackdrop(companyID: companyID))
    }

    @MainActor static func ownedLooks(level: Int) -> Set<String> {
        SeasonModel.shared.pass.owned.union(LevelRewards.skins(upTo: max(level, AvatarModel.shared.bestLevel)))
    }

    static func fitsCompanyGround(_ r: SeasonReward) -> Bool {
        (r.fitsCompany || r.kind == .screenBackground) && r.id != MBSkinCatalog.defaultBackground.id
    }

    @MainActor static func companyGround(_ e: GameEngine, _ companyID: Int) -> SeasonReward? {
        guard let r = companyBackdrop(e, companyID), fitsCompanyGround(r), ownedLooks(level: e.playerLevel.level).contains(r.id) else { return nil }
        return r
    }
}
