import SwiftUI

struct ProfileHeader: View {
    @Binding var tab: ProfileTab

    var body: some View {
        VStack(spacing: MB.Space.xxs) {
            ViewThatFits(in: .horizontal) {
                bar(spacing: MB.Space.s)
                bar(spacing: 0)
            }
            .mbHeaderRow()
            tabs.padding(.horizontal, MB.Space.page)
        }
        .padding(.bottom, MB.Space.xs)
    }

    private func bar(spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            MBAppBack()
            MBGoldPill(id: "profile")
            Spacer(minLength: spacing)
            MBAppTools(place: "Profile")
        }
    }

    private var tabs: some View {
        HStack(spacing: MB.Space.s) {
            ForEach(ProfileTab.allCases, id: \.self) { (t: ProfileTab) in tabButton(t).mbTabMarked(t) }
        }
        .mbTabHighlight(pages: ProfileTab.allCases, selected: tab, progress: MBPageProgress.channel(ProfileTab.self)) {
            Capsule().fill(MBInk(MB.ink)).padding(.vertical, (MB.Space.touch - 30) / 2)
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
            ProfilePill(title: t.rawValue, isOn: tab == t, filled: false)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("profile-tab-" + t.rawValue)
        .accessibilityAddTraits(tab == t ? .isSelected : [])
    }
}

struct ProfilePill: View {
    let title: String
    let isOn: Bool
    var filled = true
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Text(title)
            .mbText(.buttonS, color: isOn ? MB.brassInk : MB.ink)
            .fixedSize()
            .padding(.horizontal, MB.Space.l)
            .padding(.vertical, MB.Space.xxs)
            .frame(minHeight: 30)
            .background {
                if isOn && filled {
                    Capsule().fill(MBInk(MB.ink))
                } else if !isOn {
                    Capsule().fill(palette.surface)
                }
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
    }
}
