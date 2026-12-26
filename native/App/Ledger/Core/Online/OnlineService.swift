import Foundation
import GameCore

enum SignInProvider: String, Codable, CaseIterable, Sendable {
    case apple, google
    var title: String { self == .apple ? "Apple" : "Google" }
}

enum PrivacyLevel: String, Codable, CaseIterable, Sendable {
    case everyone, friends, onlyMe
    var title: String {
        switch self {
        case .everyone: return "Public"
        case .friends: return "Friends"
        case .onlyMe: return "Private"
        }
    }
    var note: String {
        switch self {
        case .everyone: return "Anyone sees your name, level, badges and how many companies you run. Only friends see the companies."
        case .friends: return "Everyone sees your name, level and badges. Only friends see your companies and how many you run."
        case .onlyMe: return "Everyone sees your name only."
        }
    }
}

struct OnlineCompany: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var trade: String
    var city: String
    var countryCode: String
    var health: BusinessHealth
    var priceLevel: Int? = nil
    var staff: Int? = nil
}

enum FriendRelation: String, Codable, Sendable {
    case none, you, friend, requestSent, requestReceived, blocked
}

struct PlayerProfile: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var code: String
    var displayName: String
    var avatarColour: Int
    var countryCode: String
    var level: Int?
    var badges: [String]
    var privacy: PrivacyLevel
    var companyCount: Int?
    var companies: [OnlineCompany]?
    var gameWeek: Int?
    var tradesCompleted: Int?
    var relation: FriendRelation
    var avatarIcon: String? = nil
    var lastSeen: Double? = nil
    var avatarLook: String? = nil
    var placesHeld: Int? = nil
    var about: String? = nil

    static let avatarColourCount = 8
    var initials: String {
        let parts: [Substring] = displayName.split(separator: " ")
        let letters: [Character] = parts.prefix(2).compactMap { $0.first }
        return String(letters).uppercased()
    }
}

struct ProfileUpdate: Codable, Sendable {
    var avatarColour: Int?
    var countryCode: String?
    var privacy: PrivacyLevel?
    var companies: [OnlineCompany]?
    var level: Int?
    var badges: [String]?
    var gameWeek: Int?
    var avatarIcon: String?
    var avatarLook: String?
    init(avatarColour: Int? = nil, countryCode: String? = nil, privacy: PrivacyLevel? = nil,
         companies: [OnlineCompany]? = nil, level: Int? = nil, badges: [String]? = nil, gameWeek: Int? = nil, avatarIcon: String? = nil, avatarLook: String? = nil) {
        self.avatarColour = avatarColour; self.countryCode = countryCode; self.privacy = privacy
        self.companies = companies; self.level = level; self.badges = badges; self.gameWeek = gameWeek
        self.avatarIcon = avatarIcon; self.avatarLook = avatarLook
    }
}

enum UsernameResult: String, Codable, Equatable, Sendable {
    case ok, taken, invalid
}

struct OnlineAccount: Codable, Hashable, Sendable {
    var playerID: String
    var provider: SignInProvider?
    var createdAt: Date
}

struct FriendRequest: Codable, Hashable, Identifiable, Sendable {
    var id: String { player.id }
    var player: PlayerProfile
    var sentAt: Date
}

struct FriendsOverview: Codable, Equatable, Sendable {
    var friends: [PlayerProfile]
    var incoming: [FriendRequest]
    var outgoing: [FriendRequest]
}

struct ContentAuthor: Equatable, Sendable {
    enum Kind: String, Sendable { case player, place, centre, unit, popup, funding, home, warehouse, venture, group, loan }
    var kind: Kind
    var ref: String
    var name: String
    var about: String = ""

    var isPlayer: Bool { kind == .player }

    static func player(_ id: String, _ name: String, about: String = "") -> ContentAuthor { ContentAuthor(kind: .player, ref: id, name: name, about: about) }
}

enum ReportReason: String, Codable, CaseIterable, Sendable {
    case offensiveName, impersonation, harassment, cheating, spam, other
    var title: String {
        switch self {
        case .offensiveName: return "Offensive name"
        case .impersonation: return "Pretending to be someone"
        case .harassment: return "Harassment"
        case .cheating: return "Cheating"
        case .spam: return "Spam"
        case .other: return "Something else"
        }
    }
}

enum OnlineError: Error, Equatable, LocalizedError, Sendable {
    case notSignedIn, notFound, blocked, alreadyFriends, requestPending, cannotTargetYourself, nameRejected(String), offline, timedOut, busy
    case adultRequired
    case notAdmin
    case linkAccount
    case appleRequired
    case deviceNotVerified
    case notAvailable
    case cancelled
    case rejected(String)
    case identityTaken(SignInProvider)
    static let notAvailableLine = "Not available yet. This switches on with the next server update."

    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "Sign in to use this."
        case .notFound: return "No player found."
        case .blocked: return "This player is blocked."
        case .alreadyFriends: return "You are already friends."
        case .requestPending: return "A request is already waiting."
        case .cannotTargetYourself: return "That is you."
        case .nameRejected(let why): return why
        case .offline: return "Could not reach the server. Check your connection and try again."
        case .timedOut: return "The server took too long. Check your connection and try again."
        case .busy: return "The server is busy. Try again in a moment."
        case .adultRequired: return "A profile needs the 18+ confirmation."
        case .notAdmin: return "This account is not an administrator."
        case .linkAccount: return "Guest accounts cannot collect gold or send gifts. Link Sign in with Apple or Google in Profile to unlock them."
        case .appleRequired: return "Sign in with Apple to use the market, rankings, friends and shared companies. Your own game works without it."
        case .deviceNotVerified: return "This iPhone could not be verified, so online play is not available on it right now."
        case .notAvailable: return OnlineError.notAvailableLine
        case .cancelled: return nil
        case .rejected(let why): return why
        case .identityTaken(let p): return "That \(p.title) account already has a Magnate account."
        }
    }
}

struct AccountStatus: Codable, Equatable, Sendable {
    var hasProfile: Bool
    var adultConfirmed: Bool
    var isAdmin: Bool
    var linkRewardGold: Int
    var linkRewardClaimed: Bool
    var isBetaTester: Bool? = nil
}

struct OnlineAccess: Decodable, Equatable, Sendable {
    var appleLinked: Bool
    var appleRequired: Bool
    var attested: Bool
    var attestRequired: Bool

    static let open = OnlineAccess(appleLinked: true, appleRequired: false, attested: true, attestRequired: false)
}

struct LinkRewardResult: Codable, Equatable, Sendable {
    var granted: Bool
    var gold: Int
    var reason: String
}

struct WorldPulse: Decodable, Equatable, Sendable {
    var online: Int
    var players: Int
    var now: Double?
    var activeByCountry: [String: Int]? = nil
}

struct FriendActivityItem: Decodable, Equatable, Identifiable, Sendable {
    var id: String
    var playerID: String
    var playerName: String
    var kind: String
    var count: Int?
    var label: String?
    var at: Double

    var sentence: String {
        switch kind {
        case "joined": return "\(playerName) joined Magnate."
        case "levelUp": return count.map { "\(playerName) reached level \($0)." } ?? "\(playerName) moved up a level."
        case "exchangeListed": return "\(playerName) listed a company on the stock exchange."
        case "auctionSold": return label.map { "\(playerName) sold \($0) at auction." } ?? "\(playerName) sold a piece at auction."
        case "officeOpened": return "\(playerName) opened an accountant office."
        case "tradeMilestone": return count.map { "\(playerName) completed \($0) trades." } ?? "\(playerName) reached a trading milestone."
        default: return "\(playerName) was active."
        }
    }
}

struct FriendPresence: Decodable, Equatable, Sendable {
    var playerID: String
    var lastSeen: Double?
    var online: Bool
}

struct FriendActivity: Decodable, Equatable, Sendable {
    var activity: [FriendActivityItem]
    var presence: [FriendPresence]
    static let empty = FriendActivity(activity: [], presence: [])
}

struct OnlineSettlementRow: Decodable, Equatable, Sendable {
    var id: String
    var amount: Double
    var currency: String
    var kind: String
    var label: String
    var companyKey: String?
    var units: Int?
    var unitPrice: Double?
    var meta: JSONValue
    var accountAmount: Double
    var createdAt: Date?

    private enum Keys: String, CodingKey { case id, amount, currency, kind, label, meta, accountAmount, createdAt }

    init(id: String, amount: Double, currency: String, kind: String, label: String, meta: JSONValue = .null, accountAmount: Double = 0, createdAt: Date? = nil) {
        self.accountAmount = accountAmount; self.createdAt = createdAt
        self.id = id; self.amount = amount; self.currency = currency; self.kind = kind; self.label = label; self.meta = meta
        companyKey = meta["companyKey"].string.isEmpty ? nil : meta["companyKey"].string
        units = meta["units"] == .null ? nil : Int(meta["units"].double)
        unitPrice = meta["unitPrice"] == .null ? nil : meta["unitPrice"].double
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let raw: JSONValue = (try? c.decodeIfPresent(JSONValue.self, forKey: .meta)) ?? .null
        self.init(id: try c.decode(String.self, forKey: .id), amount: try c.decode(Double.self, forKey: .amount),
                  currency: try c.decode(String.self, forKey: .currency), kind: try c.decode(String.self, forKey: .kind),
                  label: (try? c.decode(String.self, forKey: .label)) ?? "", meta: raw,
                  accountAmount: (try? c.decode(Double.self, forKey: .accountAmount)) ?? 0, createdAt: try? c.decode(Date.self, forKey: .createdAt))
    }
}

protocol OnlineWorldService: Sendable {
    func heartbeat() async throws -> WorldPulse
    func registerDevice(_ device: String) async throws
    func friendActivity() async throws -> FriendActivity
    func pendingSettlements() async throws -> [OnlineSettlementRow]
    func acknowledgeSettlements(_ ids: [String]) async throws
}

protocol OnlineService: AdminService, FeedbackService, OnlineWorldService, OnlineWriteService, FriendPlayService, HomesOnlineService, PushService, MarketplaceService, AccountService, AccountSyncService, CityService, CityNeighbourService, LateGameService, SharedBuildService, Sendable {
    var createsAccountsItself: Bool { get }
    func currentAccount() async -> OnlineAccount?
    func startSession(createIfMissing: Bool) async throws -> OnlineAccount
    func signIn(with provider: SignInProvider) async throws -> OnlineAccount
    func accountStatus() async throws -> AccountStatus
    func onlineAccess() async throws -> OnlineAccess
    func launchStatus(build: Int) async throws -> LaunchStatus
    func reportCrash(_ report: CrashReport) async throws
    func trackEvents(_ events: [AnalyticsEvent]) async throws
    func verifyDevice() async
    func createProfile(adultConfirmed: Bool) async throws -> PlayerProfile
    func claimLinkReward() async throws -> LinkRewardResult
    func signOut() async
    func deleteAccount() async throws
    func exportMyData() async throws -> Data

    func myProfile() async throws -> PlayerProfile
    func updateMyProfile(_ update: ProfileUpdate) async throws -> PlayerProfile
    func usernameAvailable(_ name: String) async throws -> UsernameResult
    func claimUsername(_ name: String) async throws -> UsernameResult
    func profile(id: String) async throws -> PlayerProfile
    func profile(code: String) async throws -> PlayerProfile
    func searchPlayers(query: String) async throws -> [PlayerProfile]

    func friends() async throws -> FriendsOverview
    func sendFriendRequest(to playerID: String) async throws
    func acceptFriendRequest(from playerID: String) async throws
    func declineFriendRequest(from playerID: String) async throws
    func cancelFriendRequest(to playerID: String) async throws
    func removeFriend(_ playerID: String) async throws
    func blockPlayer(_ playerID: String) async throws
    func unblockPlayer(_ playerID: String) async throws
    func report(_ playerID: String, reason: ReportReason, note: String) async throws
    func reportAuthor(_ author: ContentAuthor, reason: ReportReason, note: String) async throws
    func blockAuthor(_ author: ContentAuthor) async throws

    func marketCompetitors(trade: String, city: String, countryCode: String) async throws -> [PlayerCompetitor]
}

extension OnlineService {
    func reportAuthor(_ author: ContentAuthor, reason: ReportReason, note: String) async throws {
        guard author.isPlayer else { throw OnlineError.offline }
        try await report(author.ref, reason: reason, note: note)
    }
    func blockAuthor(_ author: ContentAuthor) async throws {
        guard author.isPlayer else { throw OnlineError.offline }
        try await blockPlayer(author.ref)
    }
    func onlineAccess() async throws -> OnlineAccess { .open }
    func launchStatus(build: Int) async throws -> LaunchStatus { .open }
    func reportCrash(_ report: CrashReport) async throws {}
    func trackEvents(_ events: [AnalyticsEvent]) async throws {}
    func verifyDevice() async {}

    var createsAccountsItself: Bool { false }

    func marketCompetitors(trade: String, city: String, countryCode: String) async throws -> [PlayerCompetitor] { throw OnlineError.offline }

    func startSession(createIfMissing: Bool) async throws -> OnlineAccount {
        guard let account = await currentAccount() else { throw OnlineError.notSignedIn }
        return account
    }
}
