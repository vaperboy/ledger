import Foundation
import GameCore
import Businesses
import Events

// Franchise offers between players through the server: brands other players list, applications sent and received, and the franchisor's answers.
// Terms and answers are all the server holds; fees and royalties are booked in each player's own game. While no signed-in player has been read
// (and when playing offline) the device market answers instead. Whole companies sold between players go through the server too: the seller's snapshot and asking price, the offers, and the
// answer; the money and the company itself travel as settlements that each game books.
final class SupabasePlayerDealsService: PlayerDealsService, @unchecked Sendable {
    var onChange: (() -> Void)?

    private let online: SupabaseOnlineService
    private let device: MockPlayerDealsService
    private let lock = NSLock()

    private struct Sent { var listing: PlayerDeals.FranchiseListing; var at: Date }
    private struct SentCompany { var value: Double; var ask: Double; var days: Int; var at: Date }
    private struct PendingAnswer: Codable, Equatable { var key: String; var code: String; var accept: Bool }

    private var isLive = false
    // False until the first read has finished, so the device's sample offers never show to a player who is about to see real ones.
    private var attempted = false
    private var save = ""
    private var others: [PlayerDeals.FranchiseListing] = []
    private var linkKey = ""
    private var held: Set<String> = []
    private var sent: [String: Sent] = [:]
    private var events: [PlayerDealsEvent] = []
    private var handed: Set<String> = []
    private var done: Set<String> = []
    private var answers: [PendingAnswer] = []
    private var ackIncoming: Set<String> = []
    private var ackAnswers: Set<String> = []
    private var reportedCash: Double = 0
    private var cashAt: Date = .distantPast
    private var companyRows: [CompanyRow] = []
    private var sentCompanies: [String: SentCompany] = [:]
    private var heldCompanies: Set<String> = []
    private var offered: Set<String> = []
    private var ackOffers: Set<String> = []
    private var ackEnded: Set<String> = []
    private var ackSold: Set<String> = []
    private var running = false
    private var flushing = false
    private var lastRead: Date = .distantPast

    private static let answersKey = "deals.answers.v1"
    private static let republish: TimeInterval = 12 * 3600

    init(online: SupabaseOnlineService, device: MockPlayerDealsService = MockPlayerDealsService()) {
        self.online = online
        self.device = device
        device.onChange = { [weak self] in self?.onChange?() }
        if let data = UserDefaults.standard.data(forKey: Self.answersKey), let saved = try? JSONDecoder().decode([PendingAnswer].self, from: data) { answers = saved }
    }

    private var live: Bool { lock.withLock { isLive } }

    var buyerLinkKeys: Set<String> {
        lock.withLock { () -> Set<String> in isLive ? (linkKey.isEmpty ? ["me"] : ["me", linkKey]) : device.buyerLinkKeys }
    }

    var offersAnsweredLater: Bool { live }

    var offeredListings: Set<String> { lock.withLock { offered } }

    func useSave(_ id: String) {
        lock.withLock {
            guard save != id else { return }
            save = id
            handed = []
            events = []
            sent = [:]
        }
    }

    // The company's name on the server: one saved game's company never answers to another's.
    private func serverKey(_ listingID: String) -> String { lock.withLock { save + "." + listingID } }

    // MARK: Reading

    func franchiseOffers(today: Int) -> [PlayerDeals.FranchiseListing] {
        let list: [PlayerDeals.FranchiseListing]? = lock.withLock { isLive ? others : (attempted ? nil : []) }
        return list ?? device.franchiseOffers(today: today)
    }

    func companyOffers(today: Int) -> [PlayerDeals.CompanyListing] {
        let rows: [CompanyRow]? = lock.withLock { isLive ? companyRows : (attempted ? nil : []) }
        guard let rows else { return device.companyOffers(today: today) }
        return rows.map { (r: CompanyRow) -> PlayerDeals.CompanyListing in
            var l: PlayerDeals.CompanyListing = PlayerDeals.listing(fromSnapshot: r.snapshot, id: r.id, ownerID: r.ownerID, ownerName: r.ownerName, profileCode: r.profileCode,
                                                                   linkKey: r.linkKey, isFriend: r.isFriend, askPrice: r.ask, expiresDay: today + Int(r.daysLeft) - 1, currencyCode: r.currency)
            l.reportedValue = r.value
            return l
        }
    }

    func makeOffer(listingID: String, price: Double, round: Int, today: Int) -> PlayerDeals.Reply {
        live ? .refuse : device.makeOffer(listingID: listingID, price: price, round: round, today: today)
    }

    func soldToPlayer(listingID: String) { if !live { device.soldToPlayer(listingID: listingID) } }

    func advance(today: Int) -> [PlayerDealsEvent] {
        guard live else {
            let tried: Bool = lock.withLock { attempted }
            return tried ? device.advance(today: today) : []
        }
        return lock.withLock { () -> [PlayerDealsEvent] in
            let out: [PlayerDealsEvent] = events
            events = []
            return out
        }
    }

    // MARK: Writing

    func publish(franchise l: PlayerDeals.FranchiseListing) {
        guard live else { device.publish(franchise: l); return }
        let key: String = serverKey(l.id)
        let due: Bool = lock.withLock { () -> Bool in
            if let s = sent[key], s.listing == l, Date().timeIntervalSince(s.at) < Self.republish { return false }
            sent[key] = Sent(listing: l, at: Date())
            return true
        }
        guard due else { return }
        let args: [String: Any] = [
            "p_company_key": key, "p_brand": String(l.brandName.prefix(40)), "p_trade": String(l.tradeID.prefix(40)),
            "p_country": l.countryCode.count == 2 ? l.countryCode.uppercased() : "",
            "p_fee": min(1_000_000_000, max(0, l.baseFee)), "p_royalty": min(0.3, max(0, l.royalty)), "p_marketing": min(0.3, max(0, l.marketingFund)),
            "p_support": min(2, max(0, l.support)), "p_term": min(30, max(1, l.termYears)), "p_units": min(5000, max(1, l.units)),
            "p_strength": min(100, max(0, l.strength)), "p_standard": min(100, max(0, l.standard)), "p_open": l.applicationsOpen,
        ]
        Task { [self] in
            do {
                _ = try await online.rpcData("publish_franchise_listing", args)
                lock.withLock { _ = held.insert(key) }
            } catch {
                // Tried again on the next round.
                lock.withLock { sent[key] = nil }
            }
        }
    }

    func withdrawFranchise(companyID: Int) {
        guard live else { device.withdrawFranchise(companyID: companyID); return }
        let key: String = serverKey("F\(companyID)")
        let listed: Bool = lock.withLock { () -> Bool in
            let was: Bool = sent[key] != nil || held.contains(key)
            sent[key] = nil
            return was
        }
        guard listed else { return }
        Task { [self] in
            do {
                _ = try await online.rpcData("withdraw_franchise_listing", ["p_company_key": key])
                lock.withLock { _ = held.remove(key) }
            } catch {
                // Still on the server; the next round sees it there and takes it down again.
            }
        }
    }

    func publish(company l: PlayerDeals.CompanyListing) { if !live { device.publish(company: l) } }

    // The server holds the company in the seller's currency, so its figures go out divided by the rate; the asking price is kept near the value the seller reports.
    func publish(company l: PlayerDeals.CompanyListing, currency: String, rate: Double, today: Int) {
        guard live else { device.publish(company: l); return }
        let cur: PlayerDeals.CompanyListing = PlayerDeals.scaled(l, by: 1 / max(0.0001, rate))
        let value: Double = (PlayerDeals.value(cur) * 100).rounded() / 100
        guard value > 0, currency.count == 3 else { return }
        let ask: Double = (min(value * 1.2, max(value * 0.85, cur.askPrice)) * 100).rounded() / 100
        let days: Int = min(30, max(1, l.expiresDay - today + 1))
        let key: String = serverKey(l.id)
        let due: Bool = lock.withLock { () -> Bool in
            if let s = sentCompanies[key], s.days == days, abs(s.value - value) <= s.value * 0.05, abs(s.ask - ask) <= s.ask * 0.05, Date().timeIntervalSince(s.at) < Self.republish { return false }
            sentCompanies[key] = SentCompany(value: value, ask: ask, days: days, at: Date())
            return true
        }
        guard due else { return }
        let snapshot: Any = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(PlayerDeals.snapshot(cur)))) ?? [String: Any]()
        let args: [String: Any] = [
            "p_company_key": key, "p_name": String(l.companyName.prefix(60)), "p_trade": String(l.tradeID.prefix(40)),
            "p_country": l.countryCode.count == 2 ? l.countryCode.uppercased() : "", "p_currency": currency, "p_value": value, "p_ask": ask, "p_days": days,
            "p_snapshot": snapshot,
        ]
        Task { [self] in
            do {
                _ = try await online.rpcData("publish_company_listing", args)
                lock.withLock { _ = heldCompanies.insert(key) }
            } catch {
                // Tried again on the next round.
                lock.withLock { sentCompanies[key] = nil }
            }
        }
    }

    func withdrawCompany(companyID: Int) {
        guard live else { device.withdrawCompany(companyID: companyID); return }
        let key: String = serverKey("C\(companyID)")
        let listed: Bool = lock.withLock { () -> Bool in
            let was: Bool = sentCompanies[key] != nil || heldCompanies.contains(key)
            sentCompanies[key] = nil
            return was
        }
        guard listed else { return }
        Task { [self] in
            do {
                _ = try await online.rpcData("withdraw_company_listing", ["p_company_key": key])
                lock.withLock { _ = heldCompanies.remove(key) }
            } catch {
                // Still on the server; the next round sees it there and takes it down again.
            }
        }
    }

    func sendOffer(listingID: String, price: Double, cash: Double) async throws {
        guard live else { return }
        _ = try await online.rpcData("make_company_offer", ["p_listing": listingID, "p_price": (price * 100).rounded() / 100, "p_cash": (max(0, cash) * 100).rounded() / 100])
        lock.withLock { _ = offered.insert(listingID) }
        onChange?()
    }

    private struct Verdict: Decodable { var status: String }

    func answer(offerID: String, accepted: Bool) async throws -> String {
        guard live else { return "" }
        let data: Data = try await online.rpcData("answer_company_offer", ["p_offer": offerID, "p_accept": accepted])
        return (try? await online.decode(Verdict.self, data))?.status ?? ""
    }

    // The cash is sent only while an offer is waiting, and again only when it has moved by a tenth or a few minutes have passed.
    func reportCash(_ cash: Double, rate: Double) {
        let amount: Double = (max(0, cash) / max(0.0001, rate) * 100).rounded() / 100
        let go: Bool = lock.withLock { () -> Bool in
            guard isLive, !offered.isEmpty else { return false }
            if abs(amount - reportedCash) <= reportedCash * 0.1, Date().timeIntervalSince(cashAt) < 600 { return false }
            reportedCash = amount
            cashAt = Date()
            return true
        }
        guard go else { return }
        Task { [self] in
            if (try? await online.rpcData("report_company_cash", ["p_cash": amount])) == nil { lock.withLock { cashAt = .distantPast } }
        }
    }

    func reverse(offerID: String) async throws {
        guard live else { throw OnlineError.offline }
        _ = try await online.rpcData("reverse_company_purchase", ["p_offer": offerID])
    }

    func apply(franchise l: PlayerDeals.FranchiseListing, applicant a: PlayerDeals.PlayerApplicant) async throws {
        guard l.fromServer, live else { return }
        let args: [String: Any] = ["p_listing": l.id, "p_city": String(a.cityID.prefix(64)), "p_capital": a.capital, "p_skill": a.skill,
                                   "p_experience": a.experience, "p_age": a.age]
        let spec = WriteSpec(op: "apply_to_franchise", args: args, label: "Apply for a franchise", scope: "franchise:\(l.id)",
                             needsLiveLink: true, expiresAt: nil)
        let result: WriteResult = await OnlineActions.shared.perform(spec) { (key: String) -> Bool in
            try await online.runOnce(key: key, op: "apply_to_franchise", args: args, device: DeviceIdentity.current)
        }
        if case .rolledBack(let why) = result { throw OnlineError.rejected(why) }
    }

    func answer(applicant profileCode: String, companyID: Int, accepted: Bool) {
        guard !profileCode.isEmpty else { return }
        let item = PendingAnswer(key: serverKey("F\(companyID)"), code: profileCode, accept: accepted)
        let saved: [PendingAnswer] = lock.withLock { () -> [PendingAnswer] in
            if !answers.contains(item) { answers.append(item) }
            return answers
        }
        UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: Self.answersKey)
        Task { [self] in await flush() }
    }

    func taken(_ token: String) {
        lock.withLock {
            handed.remove(token)
            done.insert(token)
            if token.hasPrefix("i:") { ackIncoming.insert(String(token.dropFirst(2))) } else if token.hasPrefix("a:") { ackAnswers.insert(String(token.dropFirst(2))) }
            else if token.hasPrefix("o:") { ackOffers.insert(String(token.dropFirst(2))) } else if token.hasPrefix("d:") { ackEnded.insert(String(token.dropFirst(2))) }
            else if token.hasPrefix("s:") { ackSold.insert(String(token.dropFirst(2))) }
        }
        Task { [self] in await flush() }
    }

    // MARK: Server

    private struct ListingRow: Decodable {
        var id: String
        var ownerID: String
        var ownerName: String
        var profileCode: String
        var linkKey: String
        var isFriend: Bool
        var brandName: String
        var tradeID: String
        var countryCode: String
        var baseFee: Double
        var royalty: Double
        var marketingFund: Double
        var support: Int
        var termYears: Int
        var units: Int
        var strength: Double
        var standard: Double
        var applicationsOpen: Bool
    }

    private struct IncomingRow: Decodable {
        var id: String
        var companyKey: String
        var name: String
        var profileCode: String
        var city: String
        var capital: Double
        var skill: Double
        var experience: Int
        var age: Int
    }

    private struct AnswerRow: Decodable {
        var id: String
        var listingID: String
        var status: String
    }

    private struct CompanyRow: Decodable {
        var id: String
        var ownerID: String
        var ownerName: String
        var profileCode: String
        var linkKey: String
        var isFriend: Bool
        var currency: String
        var value: Double
        var ask: Double
        var daysLeft: Double
        var snapshot: JSONValue
    }

    private struct OfferRow: Decodable {
        var id: String
        var companyKey: String
        var name: String
        var profileCode: String
        var price: Double
        var currency: String
    }

    private struct EndedRow: Decodable {
        var id: String
        var name: String
    }

    private struct CompanyMarketRow: Decodable {
        var listings: [CompanyRow]
        var incoming: [OfferRow]
        var answers: [EndedRow]
        var sold: [String]
        var mine: [String]
        var offered: [String]
    }

    private struct MarketRow: Decodable {
        var myLinkKey: String
        var listings: [ListingRow]
        var incoming: [IncomingRow]
        var answers: [AnswerRow]
        var mine: [String]
    }

    func refresh() {
        let go: Bool = lock.withLock { () -> Bool in
            guard !running, Date().timeIntervalSince(lastRead) > 20 else { return false }
            running = true
            lastRead = Date()
            return true
        }
        guard go else { return }
        Task { [self] in
            await read()
            lock.withLock { running = false }
        }
    }

    private func listing(_ r: ListingRow) -> PlayerDeals.FranchiseListing {
        PlayerDeals.FranchiseListing(id: r.id, ownerID: r.ownerID, ownerName: r.ownerName, profileCode: r.profileCode, linkKey: r.linkKey, isFriend: r.isFriend,
                                     brandName: r.brandName, tradeID: r.tradeID, countryCode: r.countryCode, baseFee: r.baseFee, royalty: r.royalty,
                                     marketingFund: r.marketingFund, support: r.support, termYears: r.termYears, units: r.units, strength: r.strength,
                                     standard: r.standard, applicationsOpen: r.applicationsOpen, fromServer: true)
    }

    private func read() async {
        defer { lock.withLock { attempted = true } }
        guard await online.signedInUserID() != nil else {
            lock.withLock { isLive = false }
            onChange?()
            return
        }
        do {
            let data: Data = try await online.rpcData("franchise_market")
            let m: MarketRow = try await online.decode(MarketRow.self, data)
            lock.withLock {
                others = m.listings.map { (r: ListingRow) -> PlayerDeals.FranchiseListing in listing(r) }
                linkKey = m.myLinkKey
                held = Set(m.mine)
                isLive = true
                let prefix: String = save + ".F"
                for r in m.incoming where r.companyKey.hasPrefix(prefix) {
                    let token: String = "i:" + r.id
                    guard let companyID = Int(r.companyKey.dropFirst(prefix.count)), !handed.contains(token), !done.contains(token) else { continue }
                    handed.insert(token)
                    let who = PlayerDeals.PlayerApplicant(name: r.name, profileCode: r.profileCode, cityID: "", capital: r.capital, skill: r.skill, experience: r.experience, age: r.age)
                    events.append(.serverApplicant(token: token, companyID: companyID, who))
                }
                for r in m.answers {
                    let token: String = "a:" + r.id
                    guard let answer = PlayerDeals.FranchiseAnswer(rawValue: r.status), !handed.contains(token), !done.contains(token) else { continue }
                    handed.insert(token)
                    events.append(.franchiseAnswer(token: token, brandID: "P:" + r.listingID, answer: answer))
                }
            }
            await readCompanies()
            onChange?()
            await flush()
        } catch {
            if (error as? OnlineError) == .notSignedIn {
                lock.withLock { isLive = false }
                onChange?()
            }
        }
    }

    // Companies other players sell, offers on this player's own companies, and what became of their offers and sales. A failure here leaves the franchise market as read.
    private func readCompanies() async {
        guard let data: Data = try? await online.rpcData("company_market"), let m: CompanyMarketRow = try? await online.decode(CompanyMarketRow.self, data) else { return }
        lock.withLock {
            companyRows = m.listings
            heldCompanies = Set(m.mine)
            offered = Set(m.offered)
            let prefix: String = save + ".C"
            for r in m.incoming where r.companyKey.hasPrefix(prefix) {
                let token: String = "o:" + r.id
                guard let companyID = Int(r.companyKey.dropFirst(prefix.count)), !handed.contains(token), !done.contains(token) else { continue }
                handed.insert(token)
                events.append(.serverOffer(token: token, companyID: companyID, buyer: CompanySale.PlayerBuyer(name: r.name, profileCode: r.profileCode, offerID: r.id), price: r.price, currency: r.currency))
            }
            for r in m.answers {
                let token: String = "d:" + r.id
                guard !handed.contains(token), !done.contains(token) else { continue }
                handed.insert(token)
                events.append(.companyOfferEnded(token: token, company: r.name))
            }
            for key in m.sold where key.hasPrefix(prefix) {
                let token: String = "s:" + key
                guard let companyID = Int(key.dropFirst(prefix.count)), !handed.contains(token), !done.contains(token) else { continue }
                handed.insert(token)
                events.append(.companySold(token: token, companyID: companyID))
            }
        }
    }

    // Sends answers and confirmations that are waiting; what the server cannot take now stays for the next round.
    private func flush() async {
        let go: Bool = lock.withLock { () -> Bool in
            guard !flushing, isLive else { return false }
            flushing = true
            return true
        }
        guard go else { return }
        defer { lock.withLock { flushing = false } }
        let queued: [PendingAnswer] = lock.withLock { answers }
        for item in queued {
            do {
                _ = try await online.rpcData("answer_franchise_applicant", ["p_company_key": item.key, "p_code": item.code, "p_accept": item.accept])
            } catch {
                let known: OnlineError? = error as? OnlineError
                if known == .offline || known == .notSignedIn { break }
            }
            let rest: [PendingAnswer] = lock.withLock { () -> [PendingAnswer] in
                answers.removeAll { (a: PendingAnswer) -> Bool in a == item }
                return answers
            }
            UserDefaults.standard.set(try? JSONEncoder().encode(rest), forKey: Self.answersKey)
        }
        let deals: (offers: [String], ended: [String], sold: [String]) = lock.withLock { (Array(ackOffers), Array(ackEnded), Array(ackSold)) }
        if !deals.offers.isEmpty || !deals.ended.isEmpty || !deals.sold.isEmpty,
           (try? await online.rpcData("ack_company_deals", ["p_incoming": deals.offers, "p_answers": deals.ended, "p_sold": deals.sold])) != nil {
            lock.withLock {
                ackOffers.subtract(deals.offers)
                ackEnded.subtract(deals.ended)
                ackSold.subtract(deals.sold)
            }
        }
        let acks: (incoming: [String], answers: [String]) = lock.withLock { (Array(ackIncoming), Array(ackAnswers)) }
        guard !acks.incoming.isEmpty || !acks.answers.isEmpty else { return }
        if (try? await online.rpcData("ack_franchise", ["p_incoming": acks.incoming, "p_answers": acks.answers])) != nil {
            lock.withLock {
                ackIncoming.subtract(acks.incoming)
                ackAnswers.subtract(acks.answers)
            }
        }
    }
}
