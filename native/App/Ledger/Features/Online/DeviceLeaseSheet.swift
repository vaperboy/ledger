import SwiftUI
import OnlineLogic

struct DeviceLeaseSheet: View {
    let issue: LeaseIssue
    @Environment(OnlineSession.self) private var online
    @Environment(GameStore.self) private var store
    @State private var pending: PendingAction?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            switch issue {
            case .otherDevice: lease
            case .saveConflict: chooser
            }
        }
        .mbConfirm($pending)
    }

    private var lease: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            Text(ConflictVoice.voice(serverKey: "other_device", amount: "", context: .none).text).textStyle(.body, tint: Theme.ink)
            Button("Use this phone") { Task { await online.claimDevice(takeover: true) } }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("lease-use-this-phone")
            Button("Not now") { online.leaseIssue = nil }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("lease-not-now")
        }
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            Text(ConflictVoice.voice(serverKey: "save_conflict", amount: "", context: .none).text).textStyle(.body, tint: Theme.ink)
            Button("Load the newer game") {
                pending = PendingAction(title: "Load the newer game?", message: "The game on this phone is replaced by the one saved on your account.", button: "Load it", destructive: true, alwaysAsk: true) {
                    Task { await online.loadNewerGame(into: store) }
                }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            .accessibilityIdentifier("save-load-newer")
            Button("Keep this phone's game") {
                pending = PendingAction(title: "Keep this phone's game?", message: "The game saved on your account is replaced by the one on this phone.", button: "Keep it", destructive: true, alwaysAsk: true) {
                    Task { await online.keepThisGame(from: store.engine) }
                }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            .accessibilityIdentifier("save-keep-mine")
        }
    }
}
