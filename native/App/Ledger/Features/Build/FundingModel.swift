import Foundation
import Observation
import Countries
import Property
import Simulation
import OnlineLogic

enum FundingWords {
    static func refusal(_ error: Error) -> String {
        guard case OnlineError.rejected(let why) = error else { return OnlineWords.friendly(error) }
        switch why {
        case _ where why.contains("insufficient_funds"): return "You do not have enough money for this."
        case _ where why.contains("over_target"): return "That is more than is still needed."
        case _ where why.contains("pledge_too_small"): return "That is less than the smallest pledge."
        case _ where why.contains("closed"): return "This project is no longer collecting."
        case _ where why.contains("binding"): return "The work has started, so the money stays in."
        case _ where why.contains("own_listing"): return "You cannot fund this project yourself."
        case _ where why.contains("friends_only"): return "Only friends can be invited."
        case _ where why.contains("already_invited"): return "You have already invited this friend."
        case _ where why.contains("in_grace"): return GraceWords.blocked
        case _ where why.contains("too_small"): return "This build is too small to collect money for."
        case _ where why.contains("venture_open"): return "This place already has a plan."
        case _ where why.contains("unsuitable_place"): return "Only an empty plot you own can be funded."
        case _ where why.contains("builder_not_signed"): return "The builder has not signed yet."
        case _ where why.contains("not_found"): return "This project is not open to you."
        case _ where why.contains("account_flagged"): return "This account cannot pledge right now."
        case _ where why.contains(" "): return why
        default: return "The city did not accept this."
        }
    }

    static func tier(_ tier: CityFunderBadge.Tier) -> String {
        switch tier {
        case .bronze: return "Bronze"
        case .silver: return "Silver"
        case .gold: return "Gold"
        }
    }

    static func funderTitle(_ tier: CityFunderBadge.Tier) -> String { "\(self.tier(tier)) funder" }

    static func isOld(_ kind: String) -> Bool { ["theatre", "station", "mill"].contains(kind) }

    private static let towns: CountryBook? = try? CountryBook.bundled()

    static func city(_ id: String?) -> String {
        guard let id else { return "" }
        return towns?.city(id)?.city.name ?? id.capitalized
    }

    static func line(_ f: CityFunding) -> String {
        guard f.owned else { return f.address.map { "On state land at \($0)." } ?? "On state land." }
        let owner: String = f.mine ? "You build" : "\(f.owner ?? "A player") builds"
        let at: String = f.address.map { " at \($0)" } ?? ""
        let invited: String = f.invitedBy == nil ? "" : " and invited you"
        return "\(owner)\(at)\(invited). \(f.audience == .friends ? "Friends only." : "Open to everyone.")"
    }

    static func daysLeft(_ until: Double?, now: Double) -> Int? {
        until.map { max(0, Int((($0 - now) / 86_400).rounded(.up))) }
    }

    static func percent(_ mille: Int) -> String {
        Figures.percentPoints(Double(mille) / 10, decimals: mille % 10 == 0 ? 0 : 1)
    }

    static func picture(kind: String) -> String {
        switch kind {
        case "stadium": return "club.stadium"
        case "theatre": return "premises.hotel-large.1"
        case "station", "airport": return "premises.warehouse-large.1"
        case "mill": return "premises.industrial-large.1"
        case "bridge": return "premises.yard-large.1"
        case "centre": return "premises.shop-large.1"
        default: return "premises.office-large.1"
        }
    }
}

struct FundingChoice: Identifiable, Equatable {
    var kind: BuildingKind
    var refusal: String?
    var id: String { kind.rawValue }
}

struct FundingPlan: Equatable {
    static let kinds: [BuildingKind] = [.house, .apartments, .mansion, .shop, .restaurant, .office, .hotel, .casino, .factory, .warehouse, .farm, .parking, .dataCentre]
    static let topFloor = 40
    static let centreMinM2 = 1200

    var place: CityPlace?
    var country: String
    var city: String

    var choices: [FundingChoice] {
        let all: [FundingChoice] = Self.kinds.map { (kind: BuildingKind) -> FundingChoice in FundingChoice(kind: kind, refusal: refusal(kind)) }
        return all.filter { $0.refusal == nil } + all.filter { $0.refusal != nil }
    }

    func kind(wanted: BuildingKind?) -> BuildingKind? {
        let open: [BuildingKind] = choices.filter { $0.refusal == nil }.map(\.kind)
        if let wanted, open.contains(wanted) { return wanted }
        return open.first
    }

    var limit: Int? {
        place.flatMap { CityZones.maxFloors($0.area, block: $0.block, lot: $0.lot, country: country, city: city) }
    }

    func floorRange(_ kind: BuildingKind) -> ClosedRange<Int> {
        var least = 1
        if let place, Self.isHome(kind) { least = max(1, CityZones.zone(place.area).flatsFrom) }
        return least...max(least, min(Self.topFloor, limit ?? Self.topFloor))
    }

    func floors(wanted: Int, kind: BuildingKind) -> Int {
        let range: ClosedRange<Int> = floorRange(kind)
        return min(range.upperBound, max(range.lowerBound, wanted))
    }

    func floorNotes(_ kind: BuildingKind) -> [String] {
        var notes: [String] = []
        if let limit { notes.append("At most \(limit) floors here.") }
        if let place, let why = CityZones.flatsRefusal(kind, floors: 1, area: place.area, country: country, city: city) { notes.append(why) }
        return notes
    }

    func title(_ kind: BuildingKind, floors: Int) -> String {
        switch kind {
        case .house: return "House"
        case .apartments: return "Flats"
        case .mansion: return "Mansion"
        case .shop: return (place?.landM2 ?? 0) * 6 / 10 * floors >= Self.centreMinM2 ? "Shopping centre" : "Shops"
        case .restaurant: return "Restaurant"
        case .office: return "Offices"
        case .hotel: return "Hotel"
        case .casino: return "Casino"
        case .factory: return "Factory"
        case .warehouse: return "Warehouse"
        case .farm: return "Farm"
        case .parking: return "Parking house"
        case .dataCentre: return "Data centre"
        }
    }

    private static func isHome(_ kind: BuildingKind) -> Bool {
        let category: String? = CityZones.category(kind)
        return category == "house" || category == "flats"
    }

    private func refusal(_ kind: BuildingKind) -> String? {
        guard let place, let category = CityZones.category(kind) else { return nil }
        return CityZones.refusal(category, at: place, country: country, city: city)
    }
}

enum FundingQuoteState: Equatable {
    case asking
    case quoted(CityVentureQuote)
    case refused(String)

    var quote: CityVentureQuote? {
        if case .quoted(let quote) = self { return quote }
        return nil
    }

    var canStart: Bool { quote != nil }
}

enum FundingLink {
    static func ref(_ url: URL) -> String? {
        if url.scheme == "ledger", url.host == "fund" { return checked(url.lastPathComponent) }
        guard url.scheme == "https", url.absoluteString.hasPrefix(InviteLink.page + "?") else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "f" })?.value.flatMap(checked)
    }

    static func url(_ ref: String) -> URL? {
        guard var parts = URLComponents(string: InviteLink.page) else { return nil }
        parts.queryItems = [URLQueryItem(name: "f", value: ref)]
        return parts.url
    }

    static func checked(_ raw: String) -> String? {
        let allowed: Bool = !raw.isEmpty && raw.count <= 80 && raw.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == ".") }
        return allowed ? raw : nil
    }
}

struct FundingFriend: Identifiable, Equatable {
    var player: PlayerProfile
    var invited: Bool
    var gave: Int
    var town: String? = nil
    var id: String { player.id }
}

@MainActor @Observable final class FundingModel {
    enum Phase: Equatable { case loading, ready, unavailable(String) }

    private(set) var phase: Phase = .loading
    private(set) var funding: CityFunding?
    private(set) var badge: CityFunderBadge?
    private(set) var friends: [FundingFriend]?
    private(set) var friendsFailure: String?
    private(set) var busy = false
    let ref: String
    private var service: any CityService { CityShared.shared.service }

    init(ref: String) { self.ref = ref }

    func load() async {
        do {
            funding = try await service.fundingProject(ref: ref)
            phase = .ready
        } catch {
            if funding == nil { phase = .unavailable(FundingWords.refusal(error)) }
        }
        if let found = try? await service.fundingBadge(player: nil) {
            badge = found
            FunderShared.shared.keep(found)
        }
    }

    func loadFriends(online: OnlineSession) async {
        let list: [PlayerProfile]
        let states: [CityFriendState]
        do {
            list = try await online.service.friends().friends
            states = try await service.fundingFriendStates(ref: ref)
            friendsFailure = nil
        } catch {
            friendsFailure = FundingWords.refusal(error)
            return
        }
        let towns: [String: String] = (try? await service.fundingFriendTowns()) ?? [:]
        friends = list.map { (p: PlayerProfile) -> FundingFriend in
            let state: CityFriendState? = states.first { (s: CityFriendState) -> Bool in s.playerID == p.id }
            return FundingFriend(player: p, invited: state?.invited ?? false, gave: state?.gave ?? 0, town: towns[p.id.lowercased()] ?? towns[p.id])
        }
    }

    func invite(_ friend: FundingFriend, online: OnlineSession, store: GameStore) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await service.fundingTell(ref: ref, friend: friend.id)
            MBHaptics.play(.outcomeGood)
        } catch {
            store.show(FundingWords.refusal(error), tone: "warn")
        }
        await loadFriends(online: online)
    }

    func pledge(_ amount: Int, online: OnlineSession?, store: GameStore) async -> Bool {
        guard let f = funding, f.accepts(amount) else { return false }
        var args: [String: JSONScalar] = ["amount": .number(Double(amount))]
        if f.owned, let id = f.fundingID {
            args["funding"] = .string(id)
        } else {
            args["country"] = .string(f.countryCode ?? "")
            args["city"] = .string(f.cityID ?? "")
            args["kind"] = .string(f.kind)
        }
        let done: Bool = await money("funding_pledge", args, online: online, store: store)
        if done { store.show("\(store.amount(Double(amount))) is pledged.", tone: "good") }
        return done
    }

    func withdraw(online: OnlineSession?, store: GameStore) async {
        guard let id = funding?.fundingID else { return }
        if await money("funding_withdraw", ["funding": .string(id)], online: online, store: store) { store.show("Your pledge is back.", tone: "good") }
    }

    func cancel(store: GameStore) async {
        guard !busy, let venture = funding?.ventureID else { return }
        busy = true
        defer { busy = false }
        do {
            try await service.fundingCancel(venture: venture)
            store.show("The project is cancelled and every pledge is paid back.", tone: "good")
        } catch {
            store.show(FundingWords.refusal(error), tone: "warn")
        }
        await load()
    }

    private func money(_ op: String, _ args: [String: JSONScalar], online: OnlineSession?, store: GameStore) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        do {
            _ = try await OnlineBackend.shared.runOnce(key: RequestKey.make(), op: op, args: args, device: DeviceIdentity.current)
        } catch {
            store.show(FundingWords.refusal(error), tone: "warn")
            await load()
            return false
        }
        MBHaptics.play(.outcomeGood)
        await online?.syncMarketMoney(store: store)
        await load()
        return true
    }
}

@MainActor @Observable final class FunderShared {
    static let shared = FunderShared()
    private(set) var mine: CityFunderBadge?

    func keep(_ badge: CityFunderBadge) {
        if mine != badge { mine = badge }
    }

    func load() async {
        if let found = try? await CityShared.shared.service.fundingBadge(player: nil) { keep(found) }
    }
}
