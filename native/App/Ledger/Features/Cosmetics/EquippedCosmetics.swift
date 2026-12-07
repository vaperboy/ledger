import SwiftUI
import Simulation

@MainActor
enum EquippedCosmetics {
    static func item(_ kind: SeasonReward.Kind) -> SeasonReward? {
        LookKit.item(SeasonModel.shared.pass.equipped[kind.rawValue] ?? "")
    }

    static var backdrop: SeasonReward? { item(.backdrop) }
    static var flair: SeasonReward? { item(.richListFlair) }
    static var screenBackground: MBSkinItem { MBSkinCatalog.background(SeasonModel.shared.pass.equipped[SeasonReward.Kind.screenBackground.rawValue]) }
    static var bankCardSkin: MBBankCardSkin { MBSkinCatalog.skin(SeasonModel.shared.pass.equipped[SeasonReward.Kind.bankCard.rawValue]) }
}

struct EquippedBackground: View {
    var accent: MBAccent? = nil
    var trial: SeasonReward? = nil
    @ObservedObject private var season = SeasonModel.shared

    private var hero: SeasonReward? {
        if let trial, trial.kind == .backdrop { return trial }
        return LookKit.item(season.pass.equipped[SeasonReward.Kind.backdrop.rawValue] ?? "")
    }

    private var screen: MBSkinItem {
        if let trial, trial.kind == .screenBackground { return MBSkinCatalog.background(trial.id) }
        return MBSkinCatalog.background(season.pass.equipped[SeasonReward.Kind.screenBackground.rawValue])
    }

    var body: some View {
        MBGround(accent: accent, background: screen, hero: hero)
    }
}
