import SwiftUI

struct NoConnectionScreen: View {
    @Environment(OnlineSession.self) private var online
    @State private var trying = false

    var body: some View {
        ZStack {
            MB.groundDeep.ignoresSafeArea()
            VStack(spacing: MB.Space.m) {
                Spacer()
                MBSVGShape(svg: MBGlyph.ledgerMark)
                    .stroke(MB.brassHi, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                Text("No connection").mbText(.momentTitle, color: MB.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Ledger is played online. Your game is safe on the server. Check your connection and try again.")
                    .mbText(.body, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, MB.Space.xl)
                Spacer()
                Button("Retry") {
                    trying = true
                    Task {
                        await OnlineLink.shared.retry()
                        online.resume()
                        trying = false
                    }
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .environment(\.mbButtonLoading, trying)
                .disabled(trying)
                .accessibilityIdentifier("no-connection-retry")
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.xxl)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("no-connection")
    }
}
