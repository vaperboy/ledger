import SwiftUI

struct FullScreenNotice: View {
    var title: String
    var message: String
    var button: String
    var identifier: String
    var loading: Bool = false
    var action: () -> Void

    var body: some View {
        ZStack {
            MB.groundDeep.ignoresSafeArea()
            VStack(spacing: MB.Space.m) {
                Spacer()
                MBSVGShape(svg: MBGlyph.ledgerMark)
                    .stroke(MB.brassHi, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                Text(title).mbText(.momentTitle, color: MB.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .mbText(.body, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, MB.Space.xl)
                Spacer()
                Button(button, action: action)
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .environment(\.mbButtonLoading, loading)
                    .disabled(loading)
                    .accessibilityIdentifier(identifier + "-action")
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.xxl)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}

struct NoConnectionScreen: View {
    @Environment(OnlineSession.self) private var online
    @State private var trying = false

    var body: some View {
        FullScreenNotice(
            title: "No connection",
            message: "Magnate is played online. Your game is safe on the server. Check your connection and try again.",
            button: "Retry", identifier: "no-connection", loading: trying) {
            trying = true
            Task {
                await OnlineLink.shared.retry()
                online.resume()
                trying = false
            }
        }
    }
}

struct LaunchBlockScreen: View {
    @Environment(OnlineSession.self) private var online
    @Environment(\.openURL) private var openURL
    @State private var trying = false
    let blocker: LaunchBlocker

    var body: some View {
        switch blocker {
        case .updateRequired(let url):
            FullScreenNotice(
                title: "Update required",
                message: "This version of Magnate is too old to play online. Update to carry on where you left off.",
                button: "Open the App Store", identifier: "update-required") {
                openURL(url)
            }
        case .maintenance(let message):
            FullScreenNotice(
                title: "Back soon",
                message: message.isEmpty ? "Magnate is being looked after. Your game is safe. We will let you back in as soon as we can." : message,
                button: "Try again", identifier: "maintenance", loading: trying) {
                Task { await retry() }
            }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(30))
                    await LaunchGuard.shared.check(service: online.service)
                }
            }
        }
    }

    private func retry() async {
        trying = true
        await LaunchGuard.shared.check(service: online.service)
        trying = false
    }
}
