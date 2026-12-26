import SwiftUI
import Simulation

@MainActor
final class ProfileLocal: ObservableObject {
    static let shared = ProfileLocal()
    private static let nameKey = "ledger.profile.name"

    private static let showcaseKey = "ledger.profile.showcase"
    static let showcaseSlots = 3
    private static let avatarKey = "ledger.profile.avatar"
    private static let wearKey = "ledger.profile.wear"
    private static let hairFixKey = "ledger.profile.hairColourFixed"

    @Published private(set) var name: String
    @Published private(set) var showcase: [String]
    @Published private(set) var avatar: AvatarLook
    @Published private(set) var hasAvatar: Bool
    @Published var nameTaken = false

    private init() {
        let storedName: String = UserDefaults.standard.string(forKey: Self.nameKey) ?? ""
        name = storedName
        showcase = UserDefaults.standard.stringArray(forKey: Self.showcaseKey) ?? []
        var saved: AvatarLook? = UserDefaults.standard.string(forKey: Self.avatarKey).flatMap { (c: String) -> AvatarLook? in AvatarLook(code: c) }
        if var look = saved, !UserDefaults.standard.bool(forKey: Self.hairFixKey) {
            if !AvatarParts.naturalHairColours.contains(look.hairColour) {
                look.hairColour = AvatarParts.naturalHairColour(face: look.face)
                UserDefaults.standard.set(look.code, forKey: Self.avatarKey)
                saved = look
            }
            UserDefaults.standard.set(true, forKey: Self.hairFixKey)
        }
        saved?.wear = HeadWear.clean(UserDefaults.standard.stringArray(forKey: Self.wearKey) ?? [])
        hasAvatar = saved != nil
        avatar = saved ?? AvatarLook.generated(for: storedName)
    }

    func shown(_ engineName: String) -> String { name.isEmpty ? engineName : name }

    func setAvatar(_ look: AvatarLook) {
        avatar = look
        hasAvatar = true
        UserDefaults.standard.set(look.code, forKey: Self.avatarKey)
        UserDefaults.standard.set(look.wear, forKey: Self.wearKey)
    }

    var trophyCount = 0

    var collectionIDs: [String] = []

    func shareCode(worn: [String: String]) -> String {
        ProfileLookCode.encode(avatar: avatar, worn: worn, badges: [], shelf: ShelfPicks.defIDs(StoreSession.shared.state.cabinet, pinned: showcase), trophies: trophyCount, collection: collectionIDs)
    }

    func setShowcase(_ ids: [String]) {
        showcase = Array(ids.prefix(Self.showcaseSlots))
        UserDefaults.standard.set(showcase, forKey: Self.showcaseKey)
    }

    func setName(_ value: String) {
        nameTaken = false
        name = value
        UserDefaults.standard.set(value, forKey: Self.nameKey)
    }
}
