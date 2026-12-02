import Foundation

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

    static var isConfigured: Bool { !appID.isEmpty && !rewarded.isEmpty && !interstitial.isEmpty }
}
