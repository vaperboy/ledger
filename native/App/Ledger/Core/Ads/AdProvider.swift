import Foundation
import SwiftUI
import UIKit

struct AdVerification: Equatable, Sendable {
    var userID: String
    var claim: String
}

enum AdResult: Equatable, Sendable {
    case earned, closedEarly, notLoaded
}

@MainActor
protocol AdProvider: AnyObject {
    var isAvailable: Bool { get }
    func gatherConsent() async -> Bool
    func start(nonPersonalised: Bool) async
    func showInterstitial() async -> Bool
    func showRewarded(verification: AdVerification?) async -> AdResult
}

@MainActor
enum AdProviders {
    static func make() -> AdProvider {
        #if canImport(GoogleMobileAds) && canImport(UserMessagingPlatform)
        if AdUnits.isConfigured { return AdMobProvider() }
        #endif
        return PlaceholderAdProvider()
    }
}

@MainActor
final class PlaceholderAdProvider: AdProvider {
    var isAvailable: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }
    func gatherConsent() async -> Bool { false }
    func start(nonPersonalised: Bool) async {}
    func showInterstitial() async -> Bool { false }
    func showRewarded(verification: AdVerification?) async -> AdResult {
        #if DEBUG
        return await TestAdScreen.present() ? .earned : .notLoaded
        #else
        return .notLoaded
        #endif
    }
}

#if DEBUG
private struct TestAdScreen: View {
    var done: () -> Void
    @State private var left = 3

    var body: some View {
        VStack(spacing: MB.Space.l) {
            Text("TEST AD").mbText(.momentTitle, color: MB.ink)
            Text("Debug build only. A real ad network is not connected.").mbText(.body, color: MB.ink).multilineTextAlignment(.center)
            Text(left > 0 ? "Closes in \(left)" : "Done").mbText(.rowFigure, color: MB.ink)
        }
        .padding(MB.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MB.ground.ignoresSafeArea())
        .accessibilityIdentifier("test-ad")
        .task {
            while left > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                left -= 1
            }
            done()
        }
    }

    static func present() async -> Bool {
        let root: UIViewController? = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        var top: UIViewController? = root
        while let p = top?.presentedViewController { top = p }
        guard let host = top else { return false }
        return await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            var shown: UIViewController?
            let screen = TestAdScreen { shown?.dismiss(animated: true) { cont.resume(returning: true) } }
            let vc = UIHostingController(rootView: screen)
            vc.modalPresentationStyle = .fullScreen
            shown = vc
            host.present(vc, animated: true)
        }
    }
}
#endif
