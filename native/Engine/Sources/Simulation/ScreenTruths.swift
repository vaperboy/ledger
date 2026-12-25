import Foundation
import GameCore
import Countries
import Businesses
import Production
import PlayerMarket

public enum ServerFeatureProblem: Equatable, Sendable {
    case signIn, missing, failed

    public var line: String {
        switch self {
        case .signIn: return "Sign in to use this."
        case .missing: return "This switches on with the next server update."
        case .failed: return "Could not load this. Check your connection."
        }
    }
}

public enum SalesWords {
    public static func pace(weeklyUnits: Double, numbers: NumberStyle) -> String? {
        guard weeklyUnits > 0 else { return nil }
        let daily = weeklyUnits / 7
        if daily >= 1 {
            let text = numbers.trimmed(daily, daily >= 10 ? 0 : 1)
            return text + " a day"
        }
        let weekly = Int(weeklyUnits.rounded())
        return weekly >= 1 ? "about \(weekly) a week" : "less than 1 a week"
    }

    public static func status(_ word: String, isService: Bool) -> String? {
        isService && word == "Service" ? nil : word
    }
}

public struct SalesHistoryRead: Equatable, Sendable {
    public var points: [Double]
    public var note: String?

    public static let weeksShown = 12

    public init(series: [Double]) {
        let kept = Array(series.suffix(Self.weeksShown))
        points = kept.count >= 2 ? kept : []
        note = points.isEmpty ? nil : "Line: the last \(points.count) weeks, week by week"
    }
}

public struct SupplierHeaderRead: Equatable, Sendable {
    public var packPrice: Double
    public var packName: String
    public var captions: [String]
}

public struct CheaperSupplierRead: Equatable, Sendable {
    public var sellerID: String
    public var sellerName: String
    public var weeklySaving: Double
}

public extension Currency {
    func monthly(weekly: Double) -> String { amount(weekly * 52 / 12) }
}

public extension GameEngine {
    func salesHistory(companyID: Int) -> SalesHistoryRead {
        SalesHistoryRead(series: state.company(companyID).map { companyHealth($0).revenueSeries } ?? [])
    }

    func buysOutsideHelp(companyID: Int) -> Bool {
        supplierGoods(companyID: companyID).contains { $0.isService && $0.weeklyUnits > 0 }
    }

    func supplierHeader(companyID: Int, good: GoodID) -> SupplierHeaderRead? {
        let offers = supplierOffers(companyID: companyID, good: good)
        guard let average = Self.averageSupplierPrice(offers), let pack = offers.first else { return nil }
        var captions = ["Average price now, per \(pack.packName)"]
        if let change = goodWeeklyChange(good, companyID: companyID) {
            let percent = Int((change * 100).rounded())
            captions.append(percent == 0 ? "Market price: no change this week"
                : "Market price: \(percent > 0 ? "up" : "down") \(Figures.percentPoints(Double(abs(percent)), decimals: 0)) this week")
        }
        return SupplierHeaderRead(packPrice: CentRounding.cents(average * Double(max(1, pack.packUnits))), packName: pack.packName, captions: captions)
    }

    func cheaperSupplier(companyID: Int, good: GoodID) -> CheaperSupplierRead? {
        guard let row = supplierGoods(companyID: companyID).first(where: { $0.good == good }), let current = row.contracts.first, !current.isOwn,
              current.weeklyCost > 0, current.unitsPerWeek > 0 else { return nil }
        let used = current.weeklyCost / max(0.000001, current.priceAfterGroup)
        guard let best = supplierOffers(companyID: companyID, good: good)
            .filter({ $0.sellerID != current.sellerID && !$0.isFull && $0.coverage >= current.coverage - 0.001 && $0.priceAfterGroup > 0 })
            .min(by: { ($0.priceAfterGroup, $0.sellerID) < ($1.priceAfterGroup, $1.sellerID) }) else { return nil }
        let saving = CentRounding.cents((current.priceAfterGroup - best.priceAfterGroup) * used)
        return saving >= 1 ? CheaperSupplierRead(sellerID: best.sellerID, sellerName: best.sellerName, weeklySaving: saving) : nil
    }
}
