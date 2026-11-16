import SwiftUI
import Simulation

/// A player's chosen profile backdrop, read from the look text their profile shares.
enum PlayerLookArt {
    static func backdrop(_ look: String?) -> SeasonReward? {
        guard let worn = ProfileLookCode.decode(look)?.worn, let id = worn["backdrop"] else { return nil }
        return LookKit.item(id)
    }
}

/// A player's head portrait framed by their chosen backdrop (the avatar draws the frame itself); plain head when they wear none.
struct PlayerBackdropTile: View {
    var name: String
    var colour: Int
    var look: String?
    var size: CGFloat = 44

    var body: some View {
        PlayerAvatar(initials: ArtLibrary.initials(name), colour: colour, icon: nil, isYou: false, size: size, seed: name, look: look)
    }
}

/// Supplier owners' shared profiles by profile code: their chosen backdrop and whether they are already a friend.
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
