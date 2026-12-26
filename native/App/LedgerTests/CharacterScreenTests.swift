import XCTest
import SwiftUI
import Simulation
import Businesses
@testable import Ledger

@MainActor
final class CharacterScreenTests: XCTestCase {
    private func game() throws -> GameStore {
        var engine: GameEngine = try GameEngine.showcase(wealthy: true, board: true)
        engine.update { s, _, _ in FeatureUnlocks.setAllOpen(&s, true) }
        let store = GameStore()
        store.engine = engine
        return store
    }

    func testClothesTilesAreNoWiderThanTheirPlaceAndShowTheWholePerson() throws {
        let width: CGFloat = 92
        let id = try XCTUnwrap(AvatarParts.outfits.map(\.itemID).first { LookKit.item($0) != nil })
        let item = WardrobeItem(id: id, title: "Coat", owned: true, worn: false, how: "", source: .other, rarity: nil, art: .outfit(id))
        let height: CGFloat = LookChoiceRow.artHeight(item, tileWidth: width)
        XCTAssertGreaterThanOrEqual(height, width * AvatarArt.aspect)
        let row = LookChoiceRow(items: [item], pickedID: nil, tileWidth: width, onPick: { _ in }).tile(item).frame(width: width)
        let size: CGSize = UIHostingController(rootView: row).sizeThatFits(in: CGSize(width: 393, height: 852))
        XCTAssertEqual(size.width, width, accuracy: 0.5)
    }

    private func shoot<V: View>(_ view: V, _ name: String) async throws {
        let store: GameStore = try game()
        let entitlements = Entitlements()
        let service = MockOnlineService(suiteName: "test.characters." + UUID().uuidString, key: "k", latencyMilliseconds: 0)
        let page = view
            .environment(store)
            .environment(store.events)
            .environment(entitlements)
            .environment(PurchaseManager(entitlements: entitlements))
            .environment(AdCoordinator(entitlements: entitlements))
            .environment(OnlineSession(service: service))
            .environment(PhoneTabSelection(.buy))
            .preferredColorScheme(.dark)
        let scene: UIWindowScene? = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window: UIWindow = scene.map { (s: UIWindowScene) -> UIWindow in UIWindow(windowScene: s) } ?? UIWindow()
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = UIHostingController(rootView: page)
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(8))
        window.layoutIfNeeded()
        let picture: UIImage = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: picture)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func other(_ id: String, _ name: String, _ look: String) -> PlayerProfile {
        PlayerProfile(id: id, code: "AAAA", displayName: name, avatarColour: 2, countryCode: "NO", level: 18, badges: [], privacy: .everyone,
                      companyCount: 2, companies: nil, gameWeek: 30, tradesCompleted: 4, relation: .friend, avatarLook: look)
    }

    private var friendLook: String {
        var look = AvatarLook()
        look.setFace(AvatarParts.faces[3].id)
        return look.code + "|wr=hat.cap,glasses.round,scarf.mustard"
    }

    func testExtrasWornShowOnMyLook() async throws {
        let held: AvatarLook = ProfileLocal.shared.avatar
        defer { ProfileLocal.shared.setAvatar(held) }
        var look: AvatarLook = held
        look.wear = HeadWear.clean(["glasses.square", "hat.beanie", "scarf.mustard"])
        ProfileLocal.shared.setAvatar(look)
        try await shoot(NavigationStack { WardrobeView() }, "ax-characters-screen-extras-worn.png")
    }

    func testAFriendShowsTheirOwnCharacter() async throws {
        let friend = other("friend-1", "Sam Friend", friendLook)
        try await shoot(NavigationStack { PlayerProfileView(playerID: friend.id, preset: friend) }, "ax-characters-screen-friend.png")
    }

    func testRankingRowsShowEachPlayersCharacter() async throws {
        let players: [PlayerProfile] = AvatarParts.faces.prefix(6).enumerated().map { (i: Int, face: FaceDef) -> PlayerProfile in
            var look = AvatarLook()
            look.setFace(face.id)
            return other("p\(i)", "Player \(i + 1)", look.code + (i % 2 == 0 ? "|wr=hat.cap" : "|wr=glasses.square"))
        }
        let rows = VStack(spacing: 0) {
            ForEach(Array(players.enumerated()), id: \.element.id) { (i: Int, p: PlayerProfile) in
                RankRow(line: RankRowLine(id: p.id, rank: i + 1, name: p.displayName, value: Double(9 - i) * 1_000, valueText: "\(9 - i),000", isYou: false,
                                          avatar: .directory(p), showsFigure: true), tradingResult: false)
            }
        }
        try await shoot(rows, "ax-characters-screen-rankings.png")
    }
}
