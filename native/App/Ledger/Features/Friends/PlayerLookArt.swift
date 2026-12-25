import SwiftUI
import Simulation

enum PlayerLookArt {
    static func backdrop(_ look: String?) -> SeasonReward? {
        guard let worn = ProfileLookCode.decode(look)?.worn, let id = worn["backdrop"] else { return nil }
        return LookKit.item(id)
    }

    static func flair(_ look: String?) -> SeasonReward? {
        guard let worn = ProfileLookCode.decode(look)?.worn, let id = worn[SeasonReward.Kind.richListFlair.rawValue] else { return nil }
        return LookKit.item(id)
    }

    @MainActor static var ownFlair: SeasonReward? {
        LookKit.item(SeasonModel.shared.pass.equipped[SeasonReward.Kind.richListFlair.rawValue] ?? "")
    }
}
