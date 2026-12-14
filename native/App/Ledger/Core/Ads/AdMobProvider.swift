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

    private var trackingStatus: TrackingStatus {
        switch ATTrackingManager.trackingAuthorizationStatus {
        case .notDetermined: return .notDetermined
        case .restricted: return .restricted
        case .denied: return .denied
        case .authorized: return .authorized
        @unknown default: return .denied
        }
    }

    func askTracking() async -> Bool {
        guard isAvailable else { return false }
        var asked = 0
        while trackingStatus == .notDetermined && asked < 3 && !Task.isCancelled {
            await untilActive()
            try? await Task.sleep(for: .seconds(1))
            guard TrackingPolicy.shouldAsk(status: trackingStatus, appActive: UIApplication.shared.applicationState == .active, consentStepDone: true) else { continue }
            _ = await ATTrackingManager.requestTrackingAuthorization()
            asked += 1
        }
        return trackingStatus == .authorized
    }

    private func untilActive() async {
        while UIApplication.shared.applicationState != .active && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(300))
        }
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

    func showRewarded(verification: AdVerification?) async -> Bool {
        guard isAvailable, finish == nil else { return false }
        if rewarded == nil { await load() }
        guard finish == nil, let ad = rewarded, let vc = top else { return false }
        rewarded = nil
        if let verification {
            let options = ServerSideVerificationOptions()
            options.userIdentifier = verification.userID
            options.customRewardText = verification.claim
            ad.serverSideVerificationOptions = options
        }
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
