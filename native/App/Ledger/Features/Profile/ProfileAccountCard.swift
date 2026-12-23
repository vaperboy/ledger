import SwiftUI

struct ProfileAccountCard: View {
    @Environment(OnlineSession.self) private var online

    var body: some View {
        if online.canLink || !online.isSignedIn {
            VStack(spacing: MB.Space.s) {
                Text(guestNote).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if online.canLink { SignInButtons() }
                if let problem = online.problem { Text(problem).mbText(.caption, color: MB.loss).multilineTextAlignment(.center) }
            }
            .frame(maxWidth: .infinity)
            .mbCard()
        }
    }

    private var guestNote: String {
        if online.offline { return "Offline. Your game stays on this device and the online world returns by itself." }
        if online.service.createsAccountsItself { return online.pausedByPlayer ? "You are offline by choice. Go online from Settings." : "Setting up your online profile." }
        return "Link an account to get a friend code and use the online world. Your game stays on this device."
    }
}
