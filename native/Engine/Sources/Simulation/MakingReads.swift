import Foundation
import GameCore
import Countries
import Businesses
import Production
import Property

public struct SoftwareOutlook: Equatable, Sendable {
    public var weeksLeft: Int?
    public var weeksSavedByOneMore: Int?
    public var ownCompanies: Int
    public var ownMonthly: Double
    public var testOwn: Int
    public var testOthers: Int
    public var testCost: Double
}

public struct LineOutlook: Equatable, Sendable {
    public var costEach: Double?
    public var season: ProductionSeason
    public var seasonYield: Double
    public var bestSeason: ProductionSeason
    public var bestYield: Double
}

public extension GameEngine {
    @discardableResult
    mutating func startSoftwareTrial(companyID: Int) -> Bool {
        var done = false
        update { s, d, _ in done = SoftwareProducts.startTrial(&s, companyID: companyID, data: d) }
        return done
    }

    func softwareOutlook(companyID: Int) -> SoftwareOutlook? {
        guard let co = state.company(companyID), let product = SoftwareProducts.product(state, companyID: companyID) else { return nil }
        let quality = min(1, max(0, co.reputation / 100))
        var left: Int?
        var saved: Int?
        if product.phase != .live {
            left = SoftwareProducts.weeksLeft(progress: product.progress, coders: product.coders, selfHours: product.selfHours, quality: quality)
            if product.coders < 10, let now = left,
               let more = SoftwareProducts.weeksLeft(progress: product.progress, coders: product.coders + 1, selfHours: product.selfHours, quality: quality) {
                saved = max(0, now - more)
            }
        }
        var users = 0
        var monthly = 0.0
        for other in state.companies where other.status.isLive && other.id != companyID {
            let uses = state.equipmentRecords(of: other.id).object.values.filter { !$0["ownF"].isNull && $0["ownF"].int == companyID }
            guard !uses.isEmpty else { continue }
            users += 1
            monthly += uses.reduce(0) { $0 + ($1["sub"].isNull ? 0 : $1["sub"]["fee"].double) }
        }
        let group = SoftwareProducts.trialGroup(state, type: product.type, makerID: companyID)
        return SoftwareOutlook(weeksLeft: left, weeksSavedByOneMore: saved, ownCompanies: users, ownMonthly: monthly,
                               testOwn: group.own, testOthers: group.others,
                               testCost: SoftwareProducts.trialCost(others: group.others, scale: currency(for: co).scaledPrice))
    }

    func lineOutlook(line lineID: Int) -> LineOutlook? {
        let rules = BuildRules(state: state, data: data)
        guard let record = state.productionLine(lineID), let recipe = rules.production.recipe(record.recipeID),
              let code = state.storageCountry(record.buildingRef) else { return nil }
        let quote = rules.productionQuote(recipe, state, countryCode: code, countries: data.countries)
        let spent = quote.weeklyInputs + quote.weeklyWages + quote.weeklyWear
        let season = ProductionSeason(week: state.week)
        let best = ProductionSeason.allCases.max { recipe.yieldFactor(in: $0) < recipe.yieldFactor(in: $1) } ?? season
        return LineOutlook(costEach: quote.weeklyOutput > 0 ? spent / quote.weeklyOutput : nil, season: season,
                           seasonYield: recipe.yieldFactor(in: season), bestSeason: best, bestYield: recipe.yieldFactor(in: best))
    }
}
