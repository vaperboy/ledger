import Foundation

/// AdMob IDs, read from Info.plist (filled from build settings in project.yml). Release builds without real IDs run no ads.
enum AdUnits {
    private static let googleTestPublisher = "ca-app-pub-3940256099942544"

    private static func value(_ key: String) -> String {
        let raw: String = (Bundle.main.object(forInfoDictionaryKey: key) as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if raw.isEmpty || raw.hasPrefix("$(") { return "" }
        #if DEBUG
        return raw
        #else
        return raw.contains(googleTestPublisher) ? "" : raw
        #endif
    }

    static var appID: String { value("GADApplicationIdentifier") }
    static var rewarded: String { value("LedgerRewardedUnitID") }
    static var interstitial: String { value("LedgerInterstitialUnitID") }

    /// True only when the app ID and both unit IDs are set; otherwise no ad network is started.
    static var isConfigured: Bool { !appID.isEmpty && !rewarded.isEmpty && !interstitial.isEmpty }
}
