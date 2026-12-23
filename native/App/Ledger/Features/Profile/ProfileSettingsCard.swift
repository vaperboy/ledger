import SwiftUI

struct ProfileSettingsCard: View {
    @Binding var privacy: PrivacyLevel
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var local = ProfileLocal.shared
    @State private var choosingPrivacy = false

    var body: some View {
        MBCardSection("Look and privacy") {
            MBRowStack {
                wardrobeRow
                if online.isSignedIn, online.profile != nil { privacyRow }
                settingsRow
            }
        }
    }

    private var wardrobeRow: some View {
        Button { MBHaptics.play(.tick); store.push(.customise) } label: {
            MBRow(title: "Wardrobe", subtitle: "Look, businesses, sounds", chevron: true) {
                AvatarHead(look: local.avatar, size: 36)
            } trailing: { EmptyView() }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("profile-customise")
    }

    private var settingsRow: some View {
        Button { MBHaptics.play(.tick); store.openApp(.settings) } label: {
            MBRow(title: "Settings", subtitle: "Account, security, sound and alerts", chevron: true,
                  leading: { MBIconWell(icon: .settings) }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("profile-settings")
    }

    private var privacyRow: some View {
        Button { MBHaptics.play(.tick); choosingPrivacy = true } label: {
            MBRow(title: "Who can see my profile", chevron: true, leading: { MBIconWell(icon: .eye) }, trailing: {
                Text(privacy.title).mbText(.rowFigure, color: MB.ink)
            })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("profile-privacy")
        .mbSheet(isPresented: $choosingPrivacy, title: "Who can see my profile", detent: .fit) {
            MBSegmented(selection: Binding(get: { privacy }, set: { (level: PrivacyLevel) in setPrivacy(level); choosingPrivacy = false }),
                        items: PrivacyLevel.allCases, title: { (l: PrivacyLevel) -> String in l.title }, style: .tabs, label: "Who can see my profile")
        }
    }

    private func setPrivacy(_ level: PrivacyLevel) {
        let before: PrivacyLevel = privacy
        privacy = level
        Task {
            if await online.update(ProfileUpdate(privacy: level)) == nil {
                store.show("Profile is now \(level.title).", tone: "good")
            } else {
                privacy = before
            }
        }
    }
}
