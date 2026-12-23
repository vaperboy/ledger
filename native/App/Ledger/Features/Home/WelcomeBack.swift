import SwiftUI
import Simulation
import OnlineLogic

struct WelcomeBackSummary: Equatable, Sendable {
    struct Line: Equatable, Sendable, Identifiable {
        let id: String
        var icon: MBIcon
        var text: String
        var amount: Double?
        var destination: AwayDestination?
    }

    static let lineLimit = 3

    var away: String
    var lines: [Line]
    var more: Int

    static func make(_ e: GameEngine, lastSeenDay: Int, awaySeconds: Double, online: [AwayEntry]) -> WelcomeBackSummary? {
        let notes: [String] = e.sinceYouLeft(lastSeenDay: lastSeenDay)?.happened ?? []
        let card = AwayMapping.card(online, notes: notes, limit: lineLimit)
        guard !card.lines.isEmpty else { return nil }
        let lines: [Line] = card.lines.map { (entry: AwayEntry) -> Line in
            let amount: Double? = entry.amount.map { (v: Double) -> Double in entry.currency.map { e.internalAmount(v, currency: $0) } ?? v }
            return Line(id: entry.id, icon: icon(entry), text: entry.text, amount: amount, destination: entry.destination)
        }
        return WelcomeBackSummary(away: AwayDuration.text(seconds: awaySeconds), lines: lines, more: card.more)
    }

    private static func icon(_ entry: AwayEntry) -> MBIcon {
        switch entry.kind {
        case .auction: return .gavel
        case .sale: return .coin
        case .offer: return .handshake
        case .decision: return .document
        case .gift: return .gift
        case .message: return entry.id.hasPrefix("note.") ? .newspaper : .inbox
        case .market: return .chartUp
        case .friend: return .personPlus
        }
    }
}

protocol AwaySource: Sendable {
    func items(since: Date) async throws -> [AwayEntry]
}

struct NoAwaySource: AwaySource {
    func items(since: Date) async throws -> [AwayEntry] { [] }
}

enum AwaySources {
    nonisolated(unsafe) static var current: AwaySource = NoAwaySource()
}

@MainActor
enum AwayLog {
    private static let limit = 200
    private(set) static var settlements: [OnlineSettlementRow] = []
    private(set) static var gifts: [GiftRecord] = []

    static func booked(_ rows: [OnlineSettlementRow]) { settlements = Array((settlements + rows).suffix(limit)) }
    static func received(_ gift: GiftRecord) { gifts = Array((gifts + [gift]).suffix(limit)) }
}

struct ServerAwaySource: AwaySource {
    let service: any OnlineService

    func items(since: Date) async throws -> [AwayEntry] {
        guard await service.currentAccount() != nil else { throw OnlineError.notSignedIn }
        async let pending: [OnlineSettlementRow] = service.pendingSettlements()
        async let market: MarketState = service.marketMine()
        async let friends: FriendsOverview = service.friends()
        async let waitingGifts: [GiftRecord] = service.receivedGifts()
        let board = service as? any VentureBoardService
        async let shares: [VentureOffer] = Self.offers(board)
        async let buybacks: VentureBuybacks = Self.backs(board)
        let (rows, state, people, gifts, offers, backs) = try await (pending, market, friends, waitingGifts, shares, buybacks)
        let log = await MainActor.run { (AwayLog.settlements, AwayLog.gifts) }
        return Self.map(rows: log.0 + rows, market: state, requests: people.incoming, gifts: log.1 + gifts,
                        offers: offers, buybacks: backs.incoming, since: since.timeIntervalSince1970)
    }

    private static func offers(_ board: (any VentureBoardService)?) async throws -> [VentureOffer] {
        guard let board else { return [] }
        return try await board.ventureOffers()
    }

    private static func backs(_ board: (any VentureBoardService)?) async throws -> VentureBuybacks {
        guard let board else { return .empty }
        return try await board.ventureBuybacks()
    }

    static func map(rows: [OnlineSettlementRow], market: MarketState, requests: [FriendRequest], gifts: [GiftRecord],
                    offers: [VentureOffer], buybacks: [VentureBuyback], since: Double) -> [AwayEntry] {
        var out: [AwayEntry] = rows.compactMap { (r: OnlineSettlementRow) -> AwayEntry? in
            AwayMapping.settlement(id: r.id, kind: r.kind, label: r.label, amount: r.amount, accountAmount: r.accountAmount,
                                   currency: r.currency, createdAt: r.createdAt?.timeIntervalSince1970)
        }
        out += (market.incoming + market.outgoing).compactMap { (d: MarketDeal) -> AwayEntry? in
            AwayMapping.deal(id: d.id, role: d.role, status: d.status, otherName: d.otherName, title: d.title, createdAt: d.createdAt, answeredAt: d.answeredAt)
        }
        out += requests.map { (r: FriendRequest) -> AwayEntry in
            AwayMapping.friendRequest(id: r.id, name: r.player.displayName, sentAt: r.sentAt.timeIntervalSince1970)
        }
        out += gifts.map { (g: GiftRecord) -> AwayEntry in
            AwayMapping.gift(id: g.id, from: g.fromName, item: ArtifactCatalog.def(g.defID)?.name ?? "a piece")
        }
        out += offers.compactMap { (o: VentureOffer) -> AwayEntry? in
            AwayMapping.shareOffer(id: o.id, from: o.chairName, company: o.companyName, sentAt: o.sentAt?.timeIntervalSince1970)
        }
        out += buybacks.compactMap { (b: VentureBuyback) -> AwayEntry? in
            AwayMapping.buyback(id: b.id, company: b.companyName, sentAt: b.sentAt?.timeIntervalSince1970)
        }
        return AwayMapping.fresh(out, since: since)
    }
}

struct SampleAwaySource: AwaySource {
    func items(since: Date) async throws -> [AwayEntry] {
        let at: Date = since.addingTimeInterval(60)
        let sale = OnlineSettlementRow(id: "sample", amount: 3_250, currency: "NOK", kind: "market_sale", label: "Your car lift was sold", createdAt: at)
        let offer = MarketDeal(id: "sample", listingID: "sample", role: "seller", kind: "offer", price: 900, status: "pending", title: "your van",
                               itemKind: "item", currency: "NOK", listingPrice: 1_000, listingStatus: "active", otherID: "sample", otherName: "Ola",
                               otherOnline: false, createdAt: at.timeIntervalSince1970)
        return ServerAwaySource.map(rows: [sale], market: MarketState(listings: [], incoming: [offer], outgoing: []), requests: [], gifts: [],
                                    offers: [], buybacks: [], since: since.timeIntervalSince1970)
    }
}

extension GameStore {
    func prepareWelcomeBack() {
        guard welcomeTask == nil, LaunchState.shared.menuOpen, let e = engine else { return }
        let sample: Bool = TestHooks.shared.awaySample
        let now: Double = Date().timeIntervalSince1970
        let left: Double = sample ? now - 9 * 3_600 : coldLeftAt
        guard WelcomeBackRule.shouldShow(leftAt: left, now: now) else { return }
        let seen: Int = e.lastSeenDay ?? e.gameDayNumber
        let source: AwaySource = sample ? SampleAwaySource() : AwaySources.current
        welcomeTask = Task { @MainActor [weak self] in
            let since = Date(timeIntervalSince1970: left)
            let fetched: [AwayEntry]? = try? await withThrowingTaskGroup(of: [AwayEntry].self) { (group: inout ThrowingTaskGroup<[AwayEntry], Error>) in
                group.addTask { try await source.items(since: since) }
                group.addTask {
                    try await Task.sleep(for: .seconds(8))
                    throw CancellationError()
                }
                let first: [AwayEntry] = try await group.next() ?? []
                group.cancelAll()
                return first
            }
            guard let online = fetched, !Task.isCancelled, LaunchState.shared.menuOpen, let self, let engine = self.engine else { return }
            self.awayReport = WelcomeBackSummary.make(engine, lastSeenDay: seen, awaySeconds: now - left, online: online)
        }
    }

    func open(_ destination: AwayDestination) {
        switch destination {
        case .bank: openBank()
        case .marketplace: openApp(.marketplace, tab: .buy)
        case .auctions: openApp(.marketplace, tab: .auctions)
        case .shares: openVentures()
        case .friends: openFriends()
        case .inbox: openApp(.inbox, tab: .inbox)
        }
    }

    func finishWelcomeBack() {
        welcomeTask?.cancel()
        UserDefaults.standard.removeObject(forKey: GameStore.leftAtKey)
        awayReport = nil
        guard var e = engine else { return }
        e.markSeen()
        engine = e
    }
}
