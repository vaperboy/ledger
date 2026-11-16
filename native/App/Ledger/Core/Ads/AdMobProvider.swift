#if canImport(GoogleMobileAds) && canImport(UserMessagingPlatform)
import Foundation
import UIKit
import AppTrackingTransparency
import GoogleMobileAds
import UserMessagingPlatform

@MainActor
final class AdMobProvider: NSObject, AdProvider, FullScreenContentDelegate {
    var isAvailable: Bool { AdUnits.isConfigured }
    private var nonPersonalised = true
    private var interstitial: InterstitialAd?
    private var rewarded: RewardedAd?
    private var finish: (() -> Void)?

    private var top: UIViewController? {
        let root = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        var v = root
        while let p = v?.presentedViewController { v = p }
        return v
    }

    /// UMP consent first (required in the EEA), then one ATT prompt. True when ads may be personalised.
    func gatherConsent() async -> Bool {
        let params = RequestParameters()
        do {
            try await ConsentInformation.shared.requestConsentInfoUpdate(with: params)
            if let vc = top { try await ConsentForm.loadAndPresentIfRequired(from: vc) }
        } catch { return false }
        let status = ConsentInformation.shared.consentStatus
        let consentOK: Bool = ConsentInformation.shared.canRequestAds && (status == .obtained || status == .notRequired)
        let tracking: Bool = await requestTracking()
        return consentOK && tracking
    }

    /// The ATT prompt only shows while the app is active, and iOS asks once; later calls just return the stored answer.
    private func requestTracking() async -> Bool {
        var waited = 0
        while UIApplication.shared.applicationState != .active && waited < 20 {
            try? await Task.sleep(nanoseconds: 500_000_000)
            waited += 1
        }
        let status: ATTrackingManager.AuthorizationStatus = await ATTrackingManager.requestTrackingAuthorization()
        return status == .authorized
    }

    func start(nonPersonalised: Bool) async {
        self.nonPersonalised = nonPersonalised
        guard isAvailable, ConsentInformation.shared.canRequestAds else { return }
        await MobileAds.shared.start()
        await load()
    }

    private func request() -> Request {
        let r = Request()
        if nonPersonalised { let e = Extras(); e.additionalParameters = ["npa": "1"]; r.register(e) }
        return r
    }

    private func load() async {
        guard isAvailable else { return }
        interstitial = try? await InterstitialAd.load(with: AdUnits.interstitial, request: request())
        interstitial?.fullScreenContentDelegate = self
        rewarded = try? await RewardedAd.load(with: AdUnits.rewarded, request: request())
        rewarded?.fullScreenContentDelegate = self
    }

    func showInterstitial() async -> Bool {
        guard isAvailable, let ad = interstitial, let vc = top else { await load(); return false }
        interstitial = nil
        ad.present(from: vc)
        Task { await load() }
        return true
    }

    /// True only when the SDK's reward callback fired, not merely when the ad closed.
    func showRewarded() async -> Bool {
        guard isAvailable, finish == nil else { return false }
        if rewarded == nil { await load() }
        guard finish == nil, let ad = rewarded, let vc = top else { return false }
        rewarded = nil
        var earned = false
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            finish = { done.resume() }
            ad.present(from: vc) { earned = true }
        }
        Task { await load() }
        return earned
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { finish?(); finish = nil }
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) { finish?(); finish = nil }
}
#endif
