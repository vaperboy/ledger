import SwiftUI

struct MBLevelAvatar: View {
    let look: AvatarLook
    let level: Int
    let progress: Double
    var size: CGFloat = 44

    var body: some View {
        let shown = min(max(progress.isFinite ? progress : 0, 0), 1)
        AvatarHead(look: look, size: size)
            .overlay {
                Circle().inset(by: -MB.Stroke.rim).stroke(MBInk(MB.brass).opacity(0.16), lineWidth: MB.Stroke.rim)
                Circle().inset(by: -MB.Stroke.rim)
                    .trim(from: 0, to: shown)
                    .stroke(MBInk(MB.brass), style: StrokeStyle(lineWidth: MB.Stroke.rim, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .overlay(alignment: .bottomTrailing) {
                Text("\(level)")
                    .mbText(.micro, color: MB.brassInk)
                    .fontWeight(.heavy)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .padding(.horizontal, 5)
                    .frame(minWidth: 22, minHeight: 17)
                    .background(Capsule().fill(MB.thumb))
                    .padding(2)
                    .background(Capsule().fill(MBInk(MB.ground)))
                    .offset(x: 6, y: 4)
            }
            .accessibilityHidden(true)
    }
}
