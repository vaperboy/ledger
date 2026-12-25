import Foundation
import CryptoKit
import GameCore

enum SignInRequest: Equatable, Sendable {
    case apple(idToken: String, nonce: String)
    case google

    var provider: SignInProvider {
        switch self {
        case .apple: return .apple
        case .google: return .google
        }
    }
}

struct AccountShop: Codable, Equatable, Sendable {
    static let shown = 3

    var name: String
    var trade: String?
}

struct AccountGameInfo: Codable, Equatable, Sendable {
    var updatedAt: Date
    var week: Int?
    var title: String?
    var day: Int?
    var netWorth: Double?
    var countryCode: String?
    var company: String?
    var player: String?
    var shops: [AccountShop]?
    var shopCount: Int?
}

struct AccountSwitchOffer: Equatable, Sendable {
    var provider: SignInProvider
    var playerID: String
    var name: String?
    var savedGame: AccountGameInfo?
}

struct DeletionPreview: Decodable, Equatable, Sendable {
    var items: [String]
}

protocol AccountService: Sendable {
    func holdsAccount() async -> Bool
    func holdsSession() async -> Bool
    func signIn(with provider: SignInProvider) async throws -> OnlineAccount
    func link(_ request: SignInRequest) async throws -> OnlineAccount
    func signInOptions() async -> [SignInProvider]
    func prepareSwitch(_ request: SignInRequest) async throws -> AccountSwitchOffer
    func completeSwitch() async throws -> OnlineAccount
    func cancelSwitch() async
    func accountGame() async throws -> String?
    func saveAccountGame(_ text: String) async throws
    func deletionPreview() async throws -> DeletionPreview
}

extension AccountService {
    func holdsAccount() async -> Bool { true }
    func holdsSession() async -> Bool { true }
    func link(_ request: SignInRequest) async throws -> OnlineAccount { try await signIn(with: request.provider) }
    func signInOptions() async -> [SignInProvider] { SignInProvider.allCases }
    func prepareSwitch(_ request: SignInRequest) async throws -> AccountSwitchOffer { throw OnlineError.rejected("Switching accounts needs the server.") }
    func completeSwitch() async throws -> OnlineAccount { throw OnlineError.notSignedIn }
    func cancelSwitch() async {}
    func accountGame() async throws -> String? { nil }
    func saveAccountGame(_ text: String) async throws {}
    func deletionPreview() async throws -> DeletionPreview { DeletionPreview(items: []) }
}

enum AppleNonce {
    static func make() -> String { PKCE.base64URL(Data((0..<32).map { _ in UInt8.random(in: .min ... .max) })) }

    static func hash(_ raw: String) -> String {
        SHA256.hash(data: Data(raw.utf8)).map { (b: UInt8) -> String in String(format: "%02x", b) }.joined()
    }
}

enum AccountGameCodec {
    static let header = "ledger-save-1"

    static func pack(stateJSON: Data, info: AccountGameInfo) -> String? {
        guard let infoData = try? encoder().encode(info), let infoLine = String(data: infoData, encoding: .utf8),
              let packed = try? (stateJSON as NSData).compressed(using: .zlib) else { return nil }
        return header + "\n" + infoLine + "\n" + (packed as Data).base64EncodedString()
    }

    static func info(of text: String) -> AccountGameInfo? {
        let lines: [Substring] = text.split(separator: "\n", maxSplits: 2, omittingEmptySubsequences: false)
        guard lines.count == 3, lines[0] == header else { return nil }
        return try? decoder().decode(AccountGameInfo.self, from: Data(lines[1].utf8))
    }

    static func described(_ text: String) -> AccountGameInfo {
        var info: AccountGameInfo = Self.info(of: text) ?? AccountGameInfo(updatedAt: Date())
        guard info.netWorth == nil || info.day == nil || info.shops == nil, let json = unpack(text), let state = try? decoder().decode(StateHead.self, from: Data(json.utf8)) else { return info }
        info.week = info.week ?? state.week
        info.day = info.day ?? state.day
        info.netWorth = info.netWorth ?? state.hist?.nw?.last
        info.countryCode = info.countryCode ?? state.country
        let live: [StateHead.Shop] = (state.cos ?? []).filter { (c: StateHead.Shop) -> Bool in !StateHead.gone.contains(c.status ?? "") }
        info.shops = info.shops ?? live.prefix(AccountShop.shown).map { (c: StateHead.Shop) -> AccountShop in AccountShop(name: c.name ?? "", trade: c.type) }
        info.shopCount = info.shopCount ?? live.count
        info.company = info.company ?? live.first?.name
        info.player = info.player ?? state.player?.name
        return info
    }

    private struct StateHead: Decodable {
        static let gone: Set<String> = [CompanyStatus.sold.rawValue, CompanyStatus.bust.rawValue]
        struct Named: Decodable { var name: String? }
        struct Shop: Decodable {
            var name: String?
            var type: String?
            var status: String?
        }
        struct History: Decodable { var nw: [Double]? }
        var week: Int?
        var day: Int?
        var country: String?
        var player: Named?
        var cos: [Shop]?
        var hist: History?
    }

    static func unpack(_ text: String) -> String? {
        let lines: [Substring] = text.split(separator: "\n", maxSplits: 2, omittingEmptySubsequences: false)
        guard lines.count == 3, lines[0] == header, let packed = Data(base64Encoded: String(lines[2])),
              let raw = try? (packed as NSData).decompressed(using: .zlib) else { return nil }
        return String(data: raw as Data, encoding: .utf8)
    }

    private static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }

    private static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}

final class AppleAuthCode: @unchecked Sendable {
    private static let lock = NSLock()
    private static var code: String?

    static func hold(_ value: String?) { lock.lock(); code = value; lock.unlock() }

    static func take() -> String? {
        lock.lock(); defer { lock.unlock() }
        let value: String? = code
        code = nil
        return value
    }
}
