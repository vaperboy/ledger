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

struct PlayerBackdropTile: View {
    var name: String
    var colour: Int
    var look: String?
    var size: CGFloat = 44

    var body: some View {
        PlayerAvatar(colour: colour, size: size, seed: name, look: look)
    }
}

@MainActor
final class SupplierOwners: ObservableObject {
    static let shared = SupplierOwners()
    @Published private(set) var profiles: [String: PlayerProfile] = [:]
    private var asked: Set<String> = []

    func load(code: String, online: OnlineSession) async {
        guard !code.isEmpty, online.isSignedIn, !asked.contains(code) else { return }
        asked.insert(code)
        if let p = try? await online.service.profile(code: code) { profiles[code] = p } else { asked.remove(code) }
    }

    func update(_ p: PlayerProfile) { profiles[p.code] = p }
}
