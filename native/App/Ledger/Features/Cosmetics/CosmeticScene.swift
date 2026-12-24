import SwiftUI
import Simulation

struct CosmeticScene: View {
    var reward: SeasonReward
    var rarity: MBRarity
    @ObservedObject private var local = ProfileLocal.shared

    init(reward: SeasonReward, rarity: MBRarity? = nil) {
        self.reward = reward
        self.rarity = rarity ?? MBRarity(reward.rarity ?? .common)
    }

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            content(g.size)
                .frame(width: g.size.width, height: g.size.height)
                .clipped()
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func content(_ size: CGSize) -> some View {
        switch reward.kind {
        case .backdrop:
            ZStack(alignment: .bottomLeading) {
                BackdropPicture(reward: reward)
                LinearGradient(colors: [.clear, MB.shadowInk.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                if reward.fitsPlayerCard { cardChip(size) }
            }
        case .screenBackground:
            ZStack {
                BackdropPicture(reward: reward, tall: size.height > size.width)
                LinearGradient(colors: [MB.shadowInk.opacity(0.1), MB.shadowInk.opacity(0.45)], startPoint: .top, endPoint: .bottom)
                screenGhost(size)
            }
        case .richListFlair:
            ZStack {
                spotlight
                VStack(spacing: size.height * 0.06) {
                    FlairMark(reward: reward, size: min(size.width, size.height) * 0.5)
                    if size.width >= 96 { nameChip(size) }
                }
            }
        case .outfit, .hair, .face, .skin:
            ZStack(alignment: .bottom) {
                spotlight
                if let dressed = Wearing.look(local.avatar, wearing: reward) {
                    if reward.kind == .outfit {
                        HalfBodyAvatar(look: dressed, width: min(size.width * 0.92, size.height * 0.95))
                    } else {
                        HalfBodyAvatar(look: dressed, width: size.width * 1.25).offset(y: size.height * 0.28)
                    }
                } else {
                    RewardPicture(item: .reward(reward, reward.rarity), size: min(size.width, size.height) * 0.7).frame(maxHeight: .infinity)
                }
            }
        case .bankCard:
            ZStack {
                spotlight
                if let item = MBSkinCatalog.item(reward.id) { SkinFace(item: item, width: size.width * 0.86) }
            }
        default:
            ZStack {
                spotlight
                RewardPicture(item: .reward(reward, reward.rarity), size: min(size.width, size.height) * 0.78)
            }
        }
    }

    private var spotlight: some View {
        ZStack {
            LinearGradient(colors: [MB.swatch(EmblemCatalog.mix(tint, 0x000000, 0.55)), MB.swatch(EmblemCatalog.mix(deep, 0x000000, 0.7))], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [rarity.vivid.opacity(0.4), .clear], center: UnitPoint(x: 0.5, y: 0.45), startRadius: 0, endRadius: 120)
        }
    }

    private var tint: UInt32 { reward.colors.first ?? 0x8A7A5C }
    private var deep: UInt32 { reward.colors.count > 1 ? reward.colors[1] : tint }

    private func cardChip(_ size: CGSize) -> some View {
        let head: CGFloat = max(22, min(size.width, size.height) * 0.28)
        return HStack(spacing: MB.Space.xs) {
            AvatarHead(look: local.avatar, size: head).clipShape(Circle()).overlay(Circle().strokeBorder(MB.brassHi.opacity(0.7), lineWidth: 1))
            if size.width > 150 {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Capsule().fill(MB.ink.opacity(0.85)).frame(width: size.width * 0.28, height: 6)
                    Capsule().fill(MB.ink.opacity(0.45)).frame(width: size.width * 0.18, height: 4)
                }
            }
        }
        .padding(MB.Space.s)
    }

    private func screenGhost(_ size: CGSize) -> some View {
        let w: CGFloat = size.width * 0.72
        return VStack(spacing: size.height * 0.05) {
            Capsule().fill(MB.ink.opacity(0.55)).frame(width: w * 0.5, height: max(3, size.height * 0.035))
            RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).fill(MB.ink.opacity(0.2))
                .overlay(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).strokeBorder(MB.ink.opacity(0.35), lineWidth: 0.75))
                .frame(width: w, height: size.height * 0.22)
            RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).fill(MB.ink.opacity(0.12))
                .frame(width: w, height: size.height * 0.14)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.top, size.height * 0.14)
    }

    private func nameChip(_ size: CGSize) -> some View {
        HStack(spacing: MB.Space.xs) {
            FlairMark(reward: reward, size: 16, glows: false)
            Text(local.shown("You")).mbText(.micro, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, MB.Space.s)
        .frame(height: 24)
        .background(Capsule().fill(MB.shadowInk.opacity(0.55)))
        .overlay(Capsule().strokeBorder(rarity.vivid.opacity(0.6), lineWidth: 0.75))
        .frame(maxWidth: size.width * 0.92)
    }
}
