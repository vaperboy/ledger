import SwiftUI
import Businesses

private struct AccountCard<Content: View>: View {
    var icon: MBIcon = .person
    var tint: Color = MB.brass
    var title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                MBIconView(icon, size: MB.Icon.s, color: tint)
                Text(title).mbText(.cardTitle)
            }
            .accessibilityElement(children: .combine)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }
}

struct AccountSettingsGroup: View {
    @Environment(OnlineSession.self) private var online
    @State private var pending: PendingAction?
    @State private var exportURL: URL?
    @State private var working = false

    var body: some View {
        AccountCard(title: "Account") {
            if online.isLinked { linked } else { unlinked }
        }
        .mbConfirm($pending)
        .mbSheet(item: Binding(get: { online.leaseIssue }, set: { online.leaseIssue = $0 }), title: { (issue: LeaseIssue) -> String in issue == .otherDevice ? "Open on another device" : "A newer saved game" }, detent: .page) { (issue: LeaseIssue) in
            DeviceLeaseSheet(issue: issue)
        }
    }

    @ViewBuilder private var unlinked: some View {
        statusLine
        if online.canLink { SignInButtons(appleOnly: online.isGuest) }
        if let note = online.notice {
            Text(note).mbText(.caption, color: MB.inkSoft)
        }
        if let problem = online.problem {
            Text(problem).mbText(.caption, color: MB.loss)
        }
        if !footer.isEmpty { Text(footer).mbText(.caption) }
    }

    @ViewBuilder private var statusLine: some View {
        if online.isSignedIn {
            if online.offline { statusRow(.closed, "Offline", "Playing without the server. It reconnects by itself.", "online-offline") }
        } else if online.pausedByPlayer {
            statusRow(.closed, "Paused", "You are offline by choice", "online-paused")
            Button("Go online") { MBHaptics.play(.tick); online.resume() }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("settings-go-online")
        } else if online.isGuest {
            statusRow(.closed, "Guest", "Your game is kept on this phone only.", "online-guest")
        } else if online.service.createsAccountsItself {
            if online.offline {
                statusRow(.closed, "Offline", "Playing without the server. It reconnects by itself.", "online-offline")
            } else {
                statusRow(.live, "Connecting", "Setting up your online profile.", "online-connecting")
            }
        }
    }

    private func statusRow(_ state: MBStatusPill.State, _ title: String, _ note: String, _ id: String) -> some View {
        HStack(spacing: MB.Space.s) {
            MBStatusPill(text: title, state: state)
            Text(note).mbText(.caption)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    private var footer: String {
        let reward: String = online.linkRewardGold > 0 ? "\(online.linkRewardGold) gold" : "gold"
        guard online.canLink else { return "" }
        return "Sign in to save your profile and game, and get them back on a new phone. The first sign-in pays a one-time reward of \(reward). It is not used to find friends."
    }

    @ViewBuilder private var linked: some View {
        MBStatusPill(text: "Signed in with " + (online.provider?.title ?? ""), state: .ok)
        if let name = online.profile?.displayName, !name.isEmpty { Text(name).mbText(.name) }
        Text("Your game is saved to this account as you play, so you can load it on a new phone.").mbText(.caption)
        if let note = online.notice {
            Text(note).mbText(.caption, color: MB.inkSoft)
        }
        exportRow
        if let problem = online.problem {
            Text(problem).mbText(.caption, color: MB.loss)
        }
    }

    @ViewBuilder private var exportRow: some View {
        if let url = exportURL {
            ShareLink(item: url) { Text("Share my data file") }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
        } else {
            Button("Export my data") {
                pending = PendingAction.online(title: "Export your data?",
                                               effect: "a file with everything the server holds about you is prepared here. Nothing is sent anywhere until you choose to share it.",
                                               button: "Prepare file", tone: .info, icon: "square.and.arrow.up") {
                    working = true
                    Task { exportURL = await online.exportData(); working = false }
                }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .environment(\.mbButtonLoading, working)
            .disabled(working)
            .accessibilityIdentifier("settings-export-data")
        }
    }
}

struct DeleteAccountGroup: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @State private var pending: PendingAction?
    @State private var checking = false

    var body: some View {
        if online.isSignedIn {
            AccountCard(icon: .warning, tint: MB.loss, title: "Delete account") {
                Text("Removes your profile, friends and online data; open deals are settled first. This device's game stays. Cancel Magnate Plus in App Store settings.").mbText(.caption)
                Button("Delete account") { askToDelete() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .environment(\.mbButtonLoading, checking)
                    .disabled(checking)
                    .accessibilityIdentifier("settings-delete-account")
                if let problem = online.problem {
                    Text(problem).mbText(.caption, color: MB.loss)
                }
            }
            .mbConfirm($pending)
        }
    }

    private func askToDelete() {
        checking = true
        Task {
            let preview: DeletionPreview? = await online.deletionPreview()
            checking = false
            guard let preview else {
                MBHaptics.play(.refuse)
                MBSound.play(.refuse)
                store.tell("", "Could not reach the server. Try again.", tone: "bad")
                return
            }
            let settled: String = preview.items.isEmpty ? "" : "\n\nSettled first:\n" + preview.items.map { (line: String) -> String in "• " + line }.joined(separator: "\n")
            pending = PendingAction(title: "Delete your account?",
                                    message: "Your profile, friends, saved game and everything else online are removed for good. Your game on this device is kept.\n\nIf you subscribe, cancel it in your App Store account settings: deleting the account does not stop billing." + settled,
                                    button: "Delete account", destructive: true, alwaysAsk: true, risk: "This cannot be undone.") {
                Task {
                    await online.deleteAccount()
                }
            }
        }
    }
}
