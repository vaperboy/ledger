import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct ReviewLine: Identifiable, Equatable {
    public var id: Int
    public var who: String
    public var stars: Int
    public var text: String
    public var age: Int
    public var weeksAgo: Int
    public var flag: String = ""
}

public struct ReviewSummary: Equatable {
    public var rating: Double
    public var count: Int
    public var histogram: [Int]
    public var lines: [ReviewLine]
    public var word: String
    public var enough: Bool
}

public struct ReviewRow: Identifiable, Equatable {
    public var id: String
    public var name: String
    public var companyID: Int?
    public var rivalID: Int?
    public var rating: Double
    public var count: Int
    public var mine: Bool
    public var rank: Int?
    public var of: Int?
}

public struct ReviewGroup: Identifiable, Equatable {
    public var id: String
    public var title: String
    public var rows: [ReviewRow]
}

public struct RivalRow: Identifiable, Equatable {
    public var id: Int
    public var rival: Rivals.Rival
    public var priceGap: Double
    public var sizeWord: String
    public var feel: String
    public var mood: String
    public var share: MarketMap.Estimate?
}

public struct Fact: Identifiable, Equatable {
    public var id: String { label }
    public var label: String
    public var value: String
    public var tone: String = ""
}

public struct RivalDetail: Equatable {
    public var rival: Rivals.Rival
    public var facts: [Fact]
    public var analyst: String?
    public var group: RivalGroups.Group?
    public var temperament: String
    public var moodWord: String
    public var nextMove: String
    public var price: Double
    public var reviewRating: Double
    public var reviewCount: Int
    public var reviews: [ReviewLine]
}

public struct PriceMovesInfo: Equatable {
    public var yourTicket: Double
    public var rivalsAverage: Double?
    public var margin: Double?
    public var againstMarket: Double
    public var discountPercent: Int?
    public var discountWeeksLeft: Int
    public var discountOptions: [Int]
    public var raisedWeeksAgo: Int
    public var war: (rivalID: Int, weeksLeft: Int, loss: Double)?
    public var recentCut: Double
    public static func == (a: PriceMovesInfo, b: PriceMovesInfo) -> Bool {
        a.yourTicket == b.yourTicket && a.rivalsAverage == b.rivalsAverage && a.discountPercent == b.discountPercent && a.againstMarket == b.againstMarket && a.war?.rivalID == b.war?.rivalID && a.war?.weeksLeft == b.war?.weeksLeft
    }
}

public struct MarketRow: Identifiable, Equatable {
    public var id: String
    public var label: String
    public var shareText: String
    public var level: MarketMap.Knowledge.Level
    public var companyNames: [String]
}

public struct MarketPlayerRow: Identifiable, Equatable {
    public var id: String
    public var name: String
    public var text: String
    public var detail: String
    public var rivalID: Int?
    public var companyID: Int
}

public struct MarketDetail: Equatable {
    public var key: String
    public var title: String
    public var subtitle: String
    public var level: MarketMap.Knowledge.Level
    public var analystName: String
    public var shareText: String
    public var sizeText: String?
    public var yourSales: Double
    public var history: [Double]
    public var players: [MarketPlayerRow]
    public var report: [String]
    public var firstCompanyID: Int
}

public struct CyberInfo: Equatable {
    public var status: Cyber.Status
    public var yearOdds: Double
    public var levelCosts: [Double]
    public var backupsCost: Double
    public var trainingCost: Double
    public var insured: Bool
    public var monthlyNow: Double
    public var heads: Int
}

public extension GameEngine {

    func reviewSummary(_ co: Company, limit: Int = 12) -> ReviewSummary {
        let country = data.countries.resolve(co.countryCode, orHome: state.homeCountryCode)
        let r = Reviews.rating(co), n = Reviews.count(co)
        return ReviewSummary(rating: r, count: n, histogram: Reviews.histogram(co),
                             lines: Reviews.latest(co, limit: limit).map { ReviewLine(id: $0.id, who: Reviews.reviewerName($0, country: $0.isTourist ? data.countries.resolve($0.origin, orHome: co.countryCode) : country), stars: $0.stars, text: $0.text, age: $0.age, weeksAgo: max(0, state.week - $0.week), flag: $0.isTourist ? data.countries[$0.origin]?.flag ?? "" : "") },
                             word: n < 1 ? "No rating yet" : Reviews.word(r), enough: n >= 1)
    }

    func customerMix(_ co: Company) -> (kind: CustomerMix.Kind, consumerShare: Double, weeks: [CustomerMix.Week])? {
        guard let bd = data.catalog[co.type] else { return nil }
        return (CustomerMix.kind(bd), CustomerMix.consumerShare(bd), CustomerMix.weeks(co))
    }

    func keyAccountInfo(_ co: Company) -> (allowed: Bool, limit: Int, accounts: [KeyAccounts.Account]) {
        guard let bd = data.catalog[co.type] else { return (false, 0, []) }
        return (KeyAccounts.allowed(co, bd), KeyAccounts.maximum(co), KeyAccounts.accounts(co, bills: state.bills))
    }

    mutating func meetAccount(companyID: Int, accountID: Int) -> KeyAccounts.MeetResult {
        var r = KeyAccounts.MeetResult.missing
        update { s, d, _ in r = KeyAccounts.meet(&s, companyID: companyID, accountID: accountID, data: d) }
        return r
    }
    @discardableResult
    mutating func dropAccount(companyID: Int, accountID: Int) -> Bool { var ok = false; update { s, _, _ in ok = KeyAccounts.drop(&s, companyID: companyID, accountID: accountID) }; return ok }
    mutating func setAccountDiscount(companyID: Int, accountID: Int, percent: Int) { update { s, _, _ in KeyAccounts.setDiscount(&s, companyID: companyID, accountID: accountID, percent: percent) } }

    func rivalRows(_ co: Company) -> [RivalRow] {
        let w = World(state: state, data: data)
        guard let bd = w.trade(co) else { return [] }
        let t = MarketMap.markets(state, data: data).first { $0.companyIDs.contains(co.id) }
        let truth = t.map { MarketMap.truth(state, $0, data: data) }
        let know = t.map { MarketMap.knowledge(state, $0) }
        let mine = Pricing.ticket(co, bd, w)
        return Rivals.rivals(state, for: co).map { r in
            let gap = mine > 0 ? Rivals.price(co, r, w) / mine - 1 : 0
            let marginValue = Rivals.margin(bd, r, seed: state.seed)
            let feel = marginValue > 0.14 ? "Seems to be doing well" : marginValue > 0.05 ? "Getting by" : marginValue > 0 ? "Looks like thin margins" : "Looks like they are losing money"
            let sizeWord = r.size >= 1.15 ? "Large" : r.size >= 0.7 ? "Medium" : "Small"
            var est: MarketMap.Estimate?
            if let truth = truth, let know = know, let p = truth.players.first(where: { $0.rivalID == r.id }) { est = MarketMap.estimate(p.share, key: "rv" + p.id, know, seed: state.seed, week: state.week) }
            return RivalRow(id: r.id, rival: r, priceGap: gap, sizeWord: sizeWord, feel: feel, mood: Rivals.mood(r).word, share: est)
        }
    }

    func warEstimate(companyID: Int, rivalID: Int, weeks: Int) -> Rivals.WarEstimate? {
        guard let co = state.company(companyID), let r = Rivals.rivals(state, for: co).first(where: { $0.id == rivalID }) else { return nil }
        return Rivals.warEstimate(state, co, rival: r, weeks: weeks, data: data)
    }

    mutating func startPriceWar(companyID: Int, rivalID: Int, weeks: Int) -> ActionResult {
        var msg: String?
        update { s, d, _ in msg = Rivals.startPriceWar(&s, companyID: companyID, rivalID: rivalID, weeks: weeks, data: d) }
        return msg.map { .refused($0) } ?? .done
    }
    mutating func endPriceWar(companyID: Int) { update { s, _, _ in Rivals.endPriceWar(&s, companyID: companyID) } }

    func rivalGroupsAround() -> [RivalGroups.Group] {
        Set(state.companies.filter { $0.status.isLive }.map { $0.countryCode } + [state.homeCountryCode]).sorted().flatMap { cc in
            RivalGroups.groups(state, country: cc).filter { g in !RivalGroups.members(state, groupID: g.id).isEmpty || !g.moves.isEmpty }
        }
    }

    func rivalsOfGroup(_ id: String) -> [(company: Company, rival: Rivals.Rival)] {
        RivalGroups.members(state, groupID: id).compactMap { m in
            let co = state.companies[m.companyIndex]
            guard let r = Rivals.rivals(state, for: co).first(where: { $0.id == m.rivalID }) else { return nil }
            return (co, r)
        }
    }

    @discardableResult
    mutating func changePrice(companyID: Int, byShare d: Double) -> Double? {
        var r: Double?
        update { s, data, _ in r = PriceMoves.changePrice(&s, companyID: companyID, byShare: d, data: data) }
        return r
    }

    func cyberInfo(_ co: Company) -> CyberInfo {
        let cur = currency(for: co)
        let st = Cyber.status(co)
        return CyberInfo(status: st, yearOdds: Cyber.yearOdds(state, co, week: state.week, trade: data.catalog[co.type]),
                         levelCosts: Cyber.levels.indices.map { Cyber.monthly(state, co, level: $0, backups: false, cur: cur) },
                         backupsCost: Cyber.monthly(state, co, level: 0, backups: true, cur: cur), trainingCost: Cyber.trainingCost(state, co, cur: cur), insured: co.value(CompanyKey.insurance)["cyber"].bool,
                         monthlyNow: Cyber.monthly(state, co, level: st.level, backups: st.backups, cur: cur), heads: Cyber.heads(state, co))
    }
    @discardableResult
    mutating func setCyberLevel(companyID: Int, level: Int) -> SettingResult {
        applySetting(refuse: { $0.company(companyID) == nil ? "That company no longer exists." : nil }, probe: { $0.company(companyID)?.value("cy56") ?? .null }) { s, _, _ in Cyber.setLevel(&s, companyID: companyID, level: level) }
    }
    @discardableResult
    mutating func toggleBackups(companyID: Int) -> SettingResult {
        applySetting(refuse: { $0.company(companyID) == nil ? "That company no longer exists." : nil }, probe: { $0.company(companyID)?.value("cy56") ?? .null }) { s, _, _ in Cyber.toggleBackups(&s, companyID: companyID) }
    }
    mutating func trainStaff(companyID: Int) -> ActionResult {
        var msg: String?
        update { s, d, _ in msg = Cyber.train(&s, companyID: companyID, data: d) }
        return msg.map { .refused($0) } ?? .done
    }
}

public extension GameEngine {
    func marketAnalystVerdict(companyID: Int) -> MarketMap.HireVerdict { MarketMap.analystHireVerdict(state, companyID: companyID, data: data) }
    var hasDataAnalyst: Bool { MarketMap.hasDataAnalyst(state) }
    mutating func dataAnalystCandidates() -> [Person] {
        var r: [Person] = []
        update { s, d, _ in r = MarketMap.dataAnalystCandidates(&s, data: d) }
        return r
    }
    mutating func hireDataAnalyst(personID: Int, monthlyWage: Double) -> MarketMap.HQHire {
        var r = MarketMap.HQHire.refused
        update { s, d, _ in r = MarketMap.hireDataAnalyst(&s, personID: personID, monthlyWage: monthlyWage, data: d) }
        return r
    }
    @discardableResult
    mutating func fireDataAnalyst() -> Bool { var ok = false; update { s, _, _ in ok = MarketMap.fireDataAnalyst(&s) }; return ok }
    func economyWeight() -> MarketMap.Weight { MarketMap.weight(state, data: data) }
    mutating func orderMarketReport(marketKey: String) -> ActionResult {
        var msg: String?
        update { s, d, _ in msg = MarketMap.orderMarketReport(&s, marketKey: marketKey, data: d) }
        return msg.map { .refused($0) } ?? .done
    }
    mutating func orderAnalystReport(companyID: Int?) -> ActionResult {
        var msg: String?
        update { s, d, _ in msg = MarketMap.dataAnalystReport(&s, companyID: companyID, data: d) }
        return msg.map { .refused($0) } ?? .done
    }

    func priceForecast(companyID: Int, byShare d: Double, campaignPercent cp: Int = 0) -> (forecast: PriceMoves.Forecast, text: PriceMoves.ForecastText)? {
        guard let f = PriceMoves.forecast(state, companyID: companyID, byShare: d, campaignPercent: cp, data: data) else { return nil }
        return (f, PriceMoves.forecastText(f, state, key: "p\(companyID):\(Int(saturating: jsRound(d * 100))):\(cp)", campaign: cp > 0))
    }

    func yourRanking(scope: CompanyRanking.Scope = .country, metric: CompanyRanking.Metric = .revenue) -> (rank: Int, of: Int)? {
        CompanyRanking.yourRank(state, data: data, scope: scope, metric: metric)
    }

    mutating func leaveCyberToManager(companyID: Int) { update { s, _, _ in Cyber.leaveToManager(&s, companyID: companyID) } }

    func worldImage() -> WorldAround.Image { WorldAround.image(state, data: data) }
    mutating func peopleYouKnow() -> [WorldAround.Contact] {
        var r: [WorldAround.Contact] = []
        update { s, d, _ in r = WorldAround.contacts(&s, data: d) }
        return r
    }
    func favours() -> [WorldAround.Favour] { WorldAround.favours(state) }
    mutating func keepPromise(favourID: Int) -> WorldAround.ActionResult {
        var r = WorldAround.ActionResult.refused("")
        update { s, d, _ in r = WorldAround.keepPromise(&s, favourID: favourID, data: d) }
        return r
    }
    mutating func callInFavour(favourID: Int) -> WorldAround.ActionResult {
        var r = WorldAround.ActionResult.refused("")
        update { s, d, _ in r = WorldAround.callIn(&s, favourID: favourID, data: d) }
        return r
    }
    mutating func askForFavour(contactID: String) -> WorldAround.ActionResult {
        var r = WorldAround.ActionResult.refused("")
        update { s, d, _ in r = WorldAround.askFavour(&s, contactID: contactID, data: d) }
        return r
    }
    func mapOwnership() -> [WorldAround.OwnershipNode] { WorldAround.ownership(state, data: data) }
    func mapPresence() -> [WorldAround.CountryPresence] { WorldAround.presence(state, data: data) }
    mutating func mapInfluence() -> WorldAround.Influence {
        var r = WorldAround.Influence(inner: [], allies: [], others: [], seenAs: "")
        update { s, d, _ in r = WorldAround.influence(&s, data: d) }
        return r
    }
    var localPaperName: String? { WorldAround.paperName(state, data: data) }

    func keyAccountProfile(_ a: KeyAccounts.Account) -> KeyAccounts.Profile { KeyAccounts.profile(a, data: data) }

    func softwareProduct(companyID: Int) -> SoftwareProducts.Product? { SoftwareProducts.product(state, companyID: companyID) }
    mutating func startSoftware(companyID: Int, type: String, model: String, name: String? = nil) -> Bool {
        var r = false
        update { s, d, _ in r = SoftwareProducts.start(&s, companyID: companyID, type: type, model: model, name: name, data: d) }
        return r
    }
    @discardableResult
    mutating func setSoftwareCoders(companyID: Int, coders: Int) -> SettingResult {
        applySetting(refuse: { s in
            guard let co = s.company(companyID), !co.value(CompanyKey.softwareProducts).isNull else { return "This company has no software product." }
            if coders > 10 { return "Ten coders is the most." }
            if coders < 0 { return "There are no coders left to let go." }
            return nil
        }, probe: { $0.company(companyID)?.value("swp") ?? .null }) { s, _, _ in SoftwareProducts.setCoders(&s, companyID: companyID, coders: coders) }
    }
    mutating func setSoftwareSelfCoding(companyID: Int, on: Bool) { update { s, _, _ in SoftwareProducts.setSelfCoding(&s, companyID: companyID, on: on) } }
    @discardableResult
    mutating func setSoftwareModel(companyID: Int, model: String) -> SettingResult {
        applySetting(refuse: { $0.company(companyID) == nil ? "That company no longer exists." : nil }, probe: { $0.companySnapshot(companyID) }) { s, d, _ in SoftwareProducts.setModel(&s, companyID: companyID, model: model, data: d) }
    }
    mutating func setSoftwareInternalPercent(companyID: Int, percent: Int) { update { s, _, _ in SoftwareProducts.setInternalPercent(&s, companyID: companyID, percent: percent) } }
    func ownSoftwareOffers(buyerID: Int, equipmentName: String) -> [SoftwareProducts.Offer] { SoftwareProducts.offers(state, equipmentName: equipmentName, buyerID: buyerID) }
    mutating func useOwnSoftware(companyID: Int, equipmentID: String, producerID: Int) -> SoftwareProducts.AdoptResult {
        var r = SoftwareProducts.AdoptResult.notPossible
        update { s, d, _ in r = SoftwareProducts.adopt(&s, companyID: companyID, equipmentID: equipmentID, producerID: producerID, data: d) }
        return r
    }
}
