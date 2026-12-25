import SwiftUI
import Simulation

struct StorePrizeArt: View {
    var reward: SeasonReward
    var width: CGFloat
    var height: CGFloat
    @ObservedObject private var local = ProfileLocal.shared

    var body: some View {
        Group {
            if reward.isWearable {
                HalfBodyAvatar(look: Wearing.look(local.avatar, wearing: reward) ?? local.avatar, width: width)
                    .frame(width: width, height: height, alignment: .top)
                    .clipped()
            } else if reward.kind == .bankCard {
                BankCardFace(cardID: reward.id, balance: "", digits: "", width: width)
                    .frame(width: width, height: height)
            } else if reward.kind == .backdrop || reward.kind == .screenBackground {
                Color.clear
                    .frame(width: width, height: height)
                    .overlay { BackdropPicture(reward: reward, tall: reward.kind == .screenBackground && height > width, moving: false, crop: reward.previewCrop) }
                    .clipped()
            } else {
                CosmeticScene(reward: reward)
                    .frame(width: width, height: height)
            }
        }
        .accessibilityHidden(true)
    }
}
