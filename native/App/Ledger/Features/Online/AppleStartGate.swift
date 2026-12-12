import SwiftUI

struct AppleStartGate: View {
    @Environment(OnlineSession.self) private var online

    private var connected: Bool { online.isSignedIn || !online.service.createsAccountsItself }

    var body: some View {
        ZStack {
            MB.groundDeep.ignoresSafeArea()
            VStack(spacing: MB.Space.m) {
                Spacer()
                MBSVGShape(svg: MBGlyph.ledgerMark)
                    .stroke(MB.brassHi, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                Text("Sign in to play").mbText(.momentTitle, color: MB.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Ledger is played online. One Apple ID is one account, and your game is kept on it.")
                    .mbText(.body, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, MB.Space.xl)
                Spacer()
                bottom
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.xxl)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("apple-start-gate")
    }

    @ViewBuilder private var bottom: some View {
        VStack(spacing: MB.Space.s) {
            if connected {
                SignInButtons(appleOnly: true)
                if let problem = online.problem {
                    Text(problem).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
                }
            } else {
                Text(online.offline ? "No connection. Ledger needs the internet to play." : "Connecting")
                    .mbText(.caption, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("apple-start-connecting")
                Button("Try again") { online.resume() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("apple-start-retry")
            }
        }
    }
}
