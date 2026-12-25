import Foundation

enum GameSite {
    static let base: String = "https://magnate.mdpartner.no"
    static let invitePage: String = base + "/invite"
    static let terms: URL = page("terms")
    static let privacy: URL = page("privacy")
    static let support: URL = page("support")
    static let deleteAccount: URL = page("delete-account")

    static func invite(_ name: String, _ value: String) -> URL? {
        guard var parts = URLComponents(string: invitePage) else { return nil }
        parts.queryItems = [URLQueryItem(name: name, value: value)]
        return parts.url
    }

    private static func page(_ path: String) -> URL { URL(string: base + "/" + path) ?? URL(fileURLWithPath: "/") }
}
