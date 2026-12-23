import SwiftUI

struct ProfileHeader: View {
    @Binding var tab: ProfileTab
    var card: PlayerCardData?

    var body: some View {
        VStack(spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                MBAppBack()
                MBGoldPill(id: "profile")
                Spacer(minLength: MB.Space.s)
                if let card { PlayerCardShareButton(data: card, label: "Share your card") }
                MBAppTools(place: "Profile")
            }
            tabs
        }
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.top, MB.Space.snug)
        .padding(.bottom, MB.Space.s)
    }

    private var tabs: some View {
        HStack(spacing: MB.Space.s) {
            ForEach(ProfileTab.allCases, id: \.self) { (t: ProfileTab) in tabButton(t) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Profile sections")
    }

    private func tabButton(_ t: ProfileTab) -> some View {
        Button {
            guard tab != t else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            withAnimation(MBMotion.pill) { tab = t }
        } label: {
            ProfilePill(title: t.rawValue, isOn: tab == t)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("profile-tab-" + t.rawValue)
        .accessibilityAddTraits(tab == t ? .isSelected : [])
    }
}

private struct ProfilePill: View {
    let title: String
    let isOn: Bool
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Text(title)
            .mbText(.button, color: isOn ? MB.brassInk : MB.ink)
            .fixedSize()
            .padding(.horizontal, MB.Space.l + MB.Space.xxs)
            .frame(minHeight: MB.Space.touch)
            .background {
                if isOn {
                    Capsule().fill(MBInk(MB.ink))
                } else {
                    Capsule().fill(palette.surface)
                }
            }
            .contentShape(Capsule())
    }
}
