import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct CustomersSummary: ScreenSummary {
    struct Account: Equatable, Identifiable {
        var account: KeyAccounts.Account
        var profile: KeyAccounts.Profile
        var monthly: Double?
        var id: Int { account.id }
    }

    struct Mix: Equatable {
        var kind: CustomerMix.Kind
        var consumerShare: Double
        var consumers: [Double]
        var businesses: [Double]
    }

    var performance: PerformanceSummary
    var review: ReviewSummary
    var reputationWord: String
    var mix: Mix?
    var accountsAllowed: Bool
    var accountLimit: Int
    var accounts: [Account]
    var lost: LostCustomers
    var salesADay: Int
    var openComplaints: Int
    var contractCount: Int
    var requests: [BusinessRequest]
    var causes: [LostCause] = []

    static func make(_ e: GameEngine, company co: Company) -> CustomersSummary {
        let companyID: Int = co.id
        let info = e.keyAccountInfo(co)
        return CustomersSummary(
            performance: PerformanceSummary.make(e.operationsFigures(companyID: companyID)),
            review: e.reviewSummary(co, limit: max(12, co.value("rv41").array.count)),
            reputationWord: StandingWords.reputation(co.reputation).lowercased(),
            mix: e.customerMix(co).map { (m: (kind: CustomerMix.Kind, consumerShare: Double, weeks: [CustomerMix.Week])) -> Mix in
                Mix(kind: m.kind, consumerShare: m.consumerShare, consumers: m.weeks.suffix(12).map { $0.consumers }, businesses: m.weeks.suffix(12).map { $0.businesses })
            },
            accountsAllowed: info.allowed,
            accountLimit: info.limit,
            accounts: info.accounts.map { Account(account: $0, profile: e.keyAccountProfile($0), monthly: e.accountMonthly(companyID: companyID, accountID: $0.id)) },
            lost: e.lostCustomers(companyID: companyID),
            salesADay: salesADay(units: e.salesItems(companyID: companyID).map(\.recentUnits), lastWeek: co.lastWeekUnits),
            openComplaints: e.complaintItems(companyID: companyID).count,
            contractCount: e.volumeContracts(companyID: companyID).count,
            requests: e.businessRequests(companyID: companyID),
            causes: e.lostCauses(companyID: companyID))
    }

    struct Leaving: Equatable {
        var today: Bool
        var causes: [LostCause]
        var total: Int { causes.reduce(0) { $0 + $1.count } }
    }

    struct WhoBuysSegment: Equatable, Identifiable {
        var id: String
        var share: Double
    }

    static func salesADay(units: [Double], lastWeek: Double) -> Int {
        let week: Double = units.isEmpty ? lastWeek : units.reduce(0, +)
        return Int(saturating: (week / 7).rounded())
    }

    static func whoBuysRing(kind: CustomerMix.Kind, consumerShare: Double, salesADay: Int) -> [WhoBuysSegment] {
        if salesADay <= 0 || kind == .consumers { return [] }
        return whoBuysSegments(consumerShare: consumerShare)
    }

    static func whoBuysLines(kind: CustomerMix.Kind, consumerShare: Double, salesADay: Int) -> [String] {
        if salesADay <= 0 { return ["Who usually buys here", "No sales yet"] }
        if kind == .consumers { return ["\(Figures.counted(salesADay, "sale", "sales")) a day, all to people who walk in"] }
        let shares: [WhoBuysSegment] = whoBuysSegments(consumerShare: consumerShare).filter { kind != .businesses || $0.id == "Businesses" }
        return shares.map { $0.id + " " + Figures.percent($0.share, decimals: 0) }
    }

    static func whoBuysSegments(consumerShare: Double) -> [WhoBuysSegment] {
        [WhoBuysSegment(id: "People", share: consumerShare), WhoBuysSegment(id: "Businesses", share: 1 - consumerShare)]
    }

    var leaving: Leaving {
        let week: [LostCause] = causes.filter { $0.count > 0 }.sorted { $0.count > $1.count }
        let now: [LostCause] = [LostCause(kind: .queue, count: lost.queueToday), LostCause(kind: .soldOut, count: lost.soldOutToday)].filter { $0.count > 0 }
        if week.isEmpty { return Leaving(today: !now.isEmpty, causes: now.sorted { $0.count > $1.count }) }
        return Leaving(today: false, causes: week)
    }

    var headline: String {
        let why: Leaving = leaving
        let liked: Bool = review.enough && review.rating >= 3.8
        if let top = why.causes.first {
            switch top.kind {
            case .queue: return liked ? "They like you, not the queue" : "The queue is turning people away"
            case .staff: return "Too few staff to serve everyone"
            case .soldOut: return liked ? "They like you, but things sell out" : "Selling out is turning people away"
            case .price: return liked ? "They like you, not the price" : "The price is turning people away"
            case .reviews: return "Your name is keeping people away"
            case .hours: return "People come when you are closed"
            }
        }
        if !review.enough { return "No reviews yet" }
        if review.rating < 3 { return "Customers are not happy" }
        return "Nobody was turned away"
    }

    var businessCount: Int { accounts.count + contractCount }

    var businessHeadline: String {
        switch businessCount {
        case 0: return "No business customers yet"
        case 1: return "One business buys from you"
        default: return "\(businessCount) businesses buy from you"
        }
    }
}
