import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events

public struct FranchiseComparison: Equatable, Sendable {
    public var brand: [Double]
    public var own: [Double]

    public var weeks: Int { min(brand.count, own.count) }

    public func money(brandSide: Bool, week: Int) -> Double {
        let side = brandSide ? brand : own
        return side.isEmpty ? 0 : side[min(max(0, week), side.count - 1)]
    }

    public func paidBack(brandSide: Bool) -> Int? {
        let side = brandSide ? brand : own
        guard let low = side.firstIndex(where: { $0 < 0 }) else { return nil }
        return side[low...].firstIndex { $0 >= 0 }
    }
}

public struct FranchiseTrial: @unchecked Sendable {
    public static let years = 3
    public static var weeks: Int { years * 52 }

    var state: GameState
    var data: GameData
    var events: EventLibrary
    var marketing: MarketingTables
    var brand: FranchiseBrands.Brand
    var fee: Double
    var cityID: String
    var ownSize: Double
    var brandSize: Double
    var ownChoices: SetupChoices
    var invest: Double

    public func run(weeks: Int = FranchiseTrial.weeks) -> FranchiseComparison {
        FranchiseComparison(brand: path(branded: true, weeks: weeks), own: path(branded: false, weeks: weeks))
    }

    private func path(branded: Bool, weeks: Int) -> [Double] {
        var bare = state
        StartTrialWorld.strip(&bare)
        var e = GameEngine(state: bare, data: data, events: events, marketing: marketing)
        var id = 0
        var start = 0.0
        let seed: Int = state.seed &+ 104_729
        let trade = brand.tradeID, city = cityID, size = branded ? brandSize : ownSize, choices = ownChoices, b = brand, entry = fee
        let cash = invest + (branded ? fee : 0)
        e.update { s, d, ctx in
            s.random = DeterministicRandom(seed: seed)
            Ledger.move(&s, 20_000_000_000, why: "Trial run")
            guard case .success(let made) = CompanySetup.create(&s, tradeID: trade, cityID: city, size: size, data: d, context: ctx) else { return }
            id = made
            s.cash = cash
            start = s.cash
            if branded, let i = s.companyIndex(made) {
                Payments.companyPays(&s, companyID: made, amount: entry, category: "oth", label: "Franchise entry fee")
                FranchiseBrands.applyToCompany(&s, companyIndex: i, brand: b, terms: FranchiseBrands.standardTerms(b, fee: entry), data: d)
            }
            _ = CompanyAssembly.assemble(&s, data: d, companyID: made, pick: nil, choices: choices, mode: .firstRun)
        }
        guard id != 0, e.state.company(id) != nil else { return [] }
        var out: [Double] = [e.state.cash - start]
        for _ in 0..<weeks {
            for _ in 0..<7 {
                e.nextDay()
                for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
            }
            guard let co = e.state.company(id), co.status.isLive else { break }
            out.append(e.state.cash - start)
        }
        while out.count <= weeks { out.append(out.last ?? 0) }
        return out
    }
}

public extension GameEngine {
    func franchiseTrial(brandID: String, cityID: String? = nil) -> FranchiseTrial? {
        guard let brand = franchiseBrand(brandID), let bd = data.catalog[brand.tradeID] else { return nil }
        let city = cityID ?? state.player.cityID
        let country = homeCountry
        guard let c = country.city(city) ?? country.cities.first else { return nil }
        let ownSize = affordableStartSize(tradeID: bd.id, cityID: c.id) ?? CompanySetup.recommendedSize(bd, city: c)
        let choices = suggestedChoices(tradeID: bd.id, cityID: c.id, size: ownSize)
        guard let plan = newCompanyPlan(tradeID: bd.id, cityID: c.id, size: ownSize, choices: choices, withAlternatives: false) else { return nil }
        return FranchiseTrial(state: state, data: data, events: events, marketing: marketing, brand: brand, fee: franchiseEntryFee(brand), cityID: c.id,
                              ownSize: ownSize, brandSize: CompanySetup.recommendedSize(bd, city: c, brandStrength: brand.strength / 100),
                              ownChoices: choices, invest: max(plan.intoCompany, plan.recommendedInvestment))
    }
}
