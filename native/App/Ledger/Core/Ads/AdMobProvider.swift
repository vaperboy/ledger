#if canImport(GoogleMobileAds) && canImport(UserMessagingPlatform)
import Foundation
import UIKit
import GoogleMobileAds
import UserMessagingPlatform

@MainActor
final class AdMobProvider: NSObject, AdProvider, FullScreenContentDelegate {
    var isAvailable: Bool { AdUnits.isConfigured }
    private var nonPersonalised = true
    private var interstitial: InterstitialAd?
    private var rewarded: RewardedAd?
    private var finish: (() -> Void)?
    private var failedToShow = false

    private var top: UIViewController? {
        let root = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        var v = root
        while let p = v?.presentedViewController { v = p }
        return v
    }

    func gatherConsent() async -> Bool {
        do {
            try await ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters())
            if let vc = top { try await ConsentForm.loadAndPresentIfRequired(from: vc) }
        } catch { return false }
        let status = ConsentInformation.shared.consentStatus
        return ConsentInformation.shared.canRequestAds && (status == .obtained || status == .notRequired)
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

    func showRewarded(verification: AdVerification?) async -> AdResult {
        guard isAvailable, finish == nil else { return .notLoaded }
        if rewarded == nil { await load() }
        guard finish == nil, let ad = rewarded, let vc = top else { return .notLoaded }
        rewarded = nil
        if let verification {
            let options = ServerSideVerificationOptions()
            options.userIdentifier = verification.userID
            options.customRewardText = verification.claim
            ad.serverSideVerificationOptions = options
        }
        var earned = false
        failedToShow = false
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            finish = { done.resume() }
            ad.present(from: vc) { earned = true }
        }
        Task { await load() }
        if earned { return .earned }
        return failedToShow ? .notLoaded : .closedEarly
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { finish?(); finish = nil }
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) { failedToShow = true; finish?(); finish = nil }
}
#endif
