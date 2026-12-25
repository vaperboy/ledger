import SwiftUI
import Simulation

struct StoreLookGround: View {
    var strength: Double
    @ObservedObject private var season = SeasonModel.shared

    private static let pictureHeight: CGFloat = 380

    private static func ground(_ tone: LookTone) -> Color {
        let dark: LookRGB = tone.isDark ? tone.ground : tone.accent.over(LookRGB(0x0A1220), alpha: 0.22)
        return dark.color
    }

    var body: some View {
        let id: String = PlayerLook.equippedBackgroundID()
        let tone: LookTone = LookTone.of(id)
        let ground: Color = Self.ground(tone)
        let accent: Color = tone.isDark ? tone.accent.color : tone.bright.color
        ZStack(alignment: .top) {
            ground
            if let reward = SeasonRewards.item(id) {
                Color.clear
                    .frame(height: Self.pictureHeight)
                    .overlay { BackdropPicture(reward: reward, tall: true, moving: false, crop: reward.previewCrop) }
                    .clipped()
                    .overlay(LinearGradient(colors: [ground.opacity(0.35), ground.opacity(0.7), ground], startPoint: .top, endPoint: .bottom))
            }
            MBStoreRays(color: accent, size: 640, strength: strength)
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

enum StorePlayer {
    @MainActor static var gameName = ""

    @MainActor static var name: String { ProfileLocal.shared.shown(gameName.isEmpty ? "You" : gameName) }

    @MainActor static var cardID: String {
        MBSkinCatalog.skin(SeasonModel.shared.pass.equipped[SeasonReward.Kind.bankCard.rawValue]).id
    }

    static func places(_ items: [GoldCosmetic]) -> String {
        let used: Set<TryOnSurface> = Set(items.flatMap { (c: GoldCosmetic) -> [TryOnSurface] in TryOnSurface.list(c.item) })
        let named: [String] = TryOnSurface.allCases.filter { (s: TryOnSurface) -> Bool in s != .item && used.contains(s) }.map(\.rawValue)
        return named.isEmpty ? "" : "Changes " + named.formatted(.list(type: .and))
    }
}

struct StoreNameTag: View {
    var flair: SeasonReward? = nil

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            if let flair { FlairMark(reward: flair, size: 20, glows: false) }
            Text(StorePlayer.name).storeText(.note).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, MB.Space.m)
        .frame(minHeight: 30)
        .background(Capsule().fill(MBStoreTone.navy.opacity(0.78)))
        .accessibilityHidden(true)
    }
}

struct StoreSetStage: View {
    var items: [GoldCosmetic]
    @ObservedObject private var local = ProfileLocal.shared
    @ObservedObject private var season = SeasonModel.shared

    static let height: CGFloat = 232

    static func showsHomePanel(_ items: [GoldCosmetic]) -> Bool { items.contains { $0.item.kind == .screenBackground } }

    static func showsCard(_ items: [GoldCosmetic]) -> Bool { items.contains { $0.item.kind == .bankCard } }

    private func first(_ kind: SeasonReward.Kind) -> SeasonReward? {
        items.first { (c: GoldCosmetic) -> Bool in c.item.kind == kind }?.item
    }

    var body: some View {
        let groundID: String = first(.screenBackground)?.id ?? PlayerLook.equippedBackgroundID()
        let card: String = first(.bankCard)?.id ?? StorePlayer.cardID
        let backdrops: [SeasonReward] = items.filter { $0.item.kind == .backdrop }.map(\.item)
        GeometryReader { (g: GeometryProxy) in
            ZStack(alignment: .top) {
                if let ground = SeasonRewards.item(groundID) {
                    StorePrizeArt(reward: ground, width: g.size.width, height: g.size.height)
                }
                LinearGradient(colors: [MBStoreTone.navy.opacity(0.15), MBStoreTone.navy.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                HStack(alignment: .top, spacing: MB.Space.m) {
                    VStack(spacing: MB.Space.s) {
                        if Self.showsCard(items) {
                            BankCardFace(cardID: card, balance: "", digits: "", width: g.size.width * 0.5, holder: StorePlayer.name)
                        }
                        StoreNameTag(flair: first(.richListFlair))
                        if Self.showsHomePanel(items) {
                            LookMiniPanel(backgroundID: groundID, height: g.size.height * 0.36)
                        }
                    }
                    .frame(width: g.size.width * 0.52)
                    VStack(spacing: MB.Space.s) {
                        ForEach(Array(backdrops.prefix(2)), id: \.id) { (r: SeasonReward) in
                            CosmeticScene(reward: r)
                                .frame(width: g.size.width * 0.34, height: g.size.height * 0.4)
                                .clipShape(RoundedRectangle(cornerRadius: MBStoreTone.tileRadius, style: .continuous))
                        }
                    }
                }
                .padding(.top, MB.Space.m)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
        .frame(height: Self.height)
        .accessibilityHidden(true)
    }
}

struct StoreLimitedMark: View {
    var text: String

    var body: some View {
        HStack(spacing: MB.Space.xxs) {
            MBIconView(.hourglass, size: 12, color: MBStoreTone.goldInk)
            Text(text).storeText(.note, MBStoreTone.goldInk).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, MB.Space.s)
        .frame(minHeight: 24)
        .background(Capsule().fill(MBStoreTone.urgent))
    }
}

struct StoreSaveMark: View {
    var amount: Int

    var body: some View {
        if amount > 0 {
            Text("You save " + StoreText.gold(amount))
                .storeText(.note, MBStoreTone.gold)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
