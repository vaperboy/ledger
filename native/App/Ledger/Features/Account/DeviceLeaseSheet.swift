import SwiftUI
import OnlineLogic

struct DeviceLeaseSheet: View {
    let issue: LeaseIssue
    @Environment(OnlineSession.self) private var online
    @Environment(GameStore.self) private var store
    @State private var pending: PendingAction?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            switch issue {
            case .otherDevice: lease
            case .saveConflict: chooser
            }
        }
        .mbConfirm($pending)
    }

    private var lease: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text(ConflictVoice.voice(serverKey: "other_device", amount: "", context: .none).text).mbText(.body, color: MB.ink)
            Button("Use this device") { Task { await online.claimDevice(takeover: true) } }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("lease-use-this-device")
            Button("Not now") { online.leaseIssue = nil }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("lease-not-now")
        }
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text(ConflictVoice.voice(serverKey: "save_conflict", amount: "", context: .none).text).mbText(.body, color: MB.ink)
            Button("Load the newer game") {
                pending = PendingAction(title: "Load the newer game?", message: "The game on this device is replaced by the one saved on your account.", button: "Load it", destructive: true, alwaysAsk: true) {
                    Task { await online.loadNewerGame(into: store) }
                }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            .accessibilityIdentifier("save-load-newer")
            Button("Keep this device's game") {
                pending = PendingAction(title: "Keep this device's game?", message: "The game saved on your account is replaced by the one on this device.", button: "Keep it", destructive: true, alwaysAsk: true) {
                    Task { await online.keepThisGame(from: store.engine) }
                }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            .accessibilityIdentifier("save-keep-mine")
        }
    }
}
