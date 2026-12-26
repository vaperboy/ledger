import SwiftUI
import Simulation

struct PassPicture: View {
    let reward: SeasonReward
    let size: CGFloat

    nonisolated static func drawn(_ id: String) -> Bool { GoldCosmetics.isDrawn(id) && CharacterLibrary.isDrawn(id) }

    var body: some View {
        Group {
            if !Self.drawn(reward.id) {
                UndrawnSwatch(colors: reward.colors, size: size)
            } else if let skin = MBSkinCatalog.item(reward.id) {
                SkinFace(item: skin, width: size * 0.86)
            } else {
                RewardPicture(item: Unlockable(reward), size: size)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct PassFigure: View {
    let reward: SeasonReward
    let width: CGFloat
    let height: CGFloat
    @State private var look: AvatarLook = ProfileLocal.shared.avatar

    var body: some View {
        Group {
            if PassPicture.drawn(reward.id), reward.kind == .outfit, let dressed = Wearing.look(look, wearing: reward) {
                HalfBodyAvatar(look: dressed, width: width)
                    .frame(width: width, height: height, alignment: .top)
                    .clipped()
            } else {
                PassPicture(reward: reward, size: min(width, height) * 0.82)
                    .frame(width: width, height: height)
            }
        }
        .onAppear { look = ProfileLocal.shared.avatar }
        .accessibilityHidden(true)
    }
}

struct PassDrawingNote: View {
    var body: some View {
        Text("Its drawing is not ready yet. You can claim it once it is.")
            .mbText(.caption, color: MB.inkSoft)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}
