import SwiftUI

struct ProfileSettingsCard: View {
    @Binding var privacy: PrivacyLevel
    let plan: String
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @State private var choosingPrivacy = false

    var body: some View {
        MBCardSection("Account") {
            MBRowStack {
                planRow
                groupsRow
                if online.isSignedIn, online.profile != nil { privacyRow }
                settingsRow
            }
        }
    }

    private var planRow: some View {
        MBRow(title: "Plan", leading: { MBIconWell(icon: .crown) }, trailing: { Text(plan).mbText(.rowFigure) })
            .accessibilityIdentifier("profile-plan")
    }

    private var groupsRow: some View {
        NavigationLink { PlayerGroupsScreen() } label: {
            MBRow(title: "Player groups", subtitle: "Find a group or start your own", chevron: true,
                  leading: { MBIconWell(icon: .team) }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("profile-player-groups")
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
        .mbSheet(isPresented: $choosingPrivacy, title: "Who can see my profile", detent: .page) {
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
