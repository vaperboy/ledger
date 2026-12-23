import SwiftUI

struct ProfileHeader: View {
    @Binding var tab: ProfileTab
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(spacing: MB.Space.s) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.s) {
                    MBAppBack()
                    title
                    Spacer(minLength: MB.Space.s)
                    editLook
                    MBAppTools(place: "Profile")
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: MB.Space.s) {
                        MBAppBack()
                        Spacer(minLength: MB.Space.s)
                        MBAppTools(place: "Profile")
                    }
                    HStack(spacing: MB.Space.s) {
                        title
                        Spacer(minLength: MB.Space.s)
                        editLook
                    }
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.s) {
                    tabs
                    Spacer(minLength: MB.Space.s)
                    MBGoldPill(id: "profile")
                }
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    tabs
                    MBGoldPill(id: "profile")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.top, MB.Space.snug)
        .padding(.bottom, MB.Space.s)
    }

    private var title: some View {
        Text("Profile")
            .mbText(.momentTitle)
            .fixedSize()
            .accessibilityAddTraits(.isHeader)
    }

    private var editLook: some View {
        Button {
            MBHaptics.play(.tick)
            store.push(.customise)
        } label: {
            ProfilePill(title: "Edit look", isOn: true)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("Edit look, wardrobe")
        .accessibilityIdentifier("profile-customise")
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
