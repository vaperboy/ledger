import Foundation

public struct CityJobBuilding: Equatable, Sendable {
    public var placeID: String
    public var ownerID: String
    public var floors: Int
    public var condition: Double
    public var lastMarkPeriod: Int?

    public init(placeID: String, ownerID: String, floors: Int, condition: Double = 100, lastMarkPeriod: Int? = nil) {
        self.placeID = placeID
        self.ownerID = ownerID
        self.floors = floors
        self.condition = condition
        self.lastMarkPeriod = lastMarkPeriod
    }
}

public struct CityJobMark: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var placeID: String
    public var kind: String
    public var openedHour: Int
    public var dueHour: Int

    public init(id: String, placeID: String, kind: String, openedHour: Int, dueHour: Int) {
        self.id = id
        self.placeID = placeID
        self.kind = kind
        self.openedHour = openedHour
        self.dueHour = dueHour
    }
}

public struct CityJobProvider: Equatable, Sendable {
    public var companyID: Int
    public var ownerID: String
    public var trade: String
    public var distanceSteps: Int
    public var freeHours: Double
    public var weeklyJobs: Double
    public var cityJobsThisWeek: Double
    public var marketPrice: Double
    public var askPercent: Int

    public init(companyID: Int, ownerID: String, trade: String, distanceSteps: Int, freeHours: Double, weeklyJobs: Double,
                cityJobsThisWeek: Double = 0, marketPrice: Double, askPercent: Int = 100) {
        self.companyID = companyID
        self.ownerID = ownerID
        self.trade = trade
        self.distanceSteps = distanceSteps
        self.freeHours = freeHours
        self.weeklyJobs = weeklyJobs
        self.cityJobsThisWeek = cityJobsThisWeek
        self.marketPrice = marketPrice
        self.askPercent = askPercent
    }
}

public struct CityJobPayer: Equatable, Sendable {
    public var cash: Double
    public var ceilingPercent: Int
    public var paidToThisProviderOwnerThisWeek: Int

    public init(cash: Double = .infinity, ceilingPercent: Int = 100, paidToThisProviderOwnerThisWeek: Int = 0) {
        self.cash = cash
        self.ceilingPercent = ceilingPercent
        self.paidToThisProviderOwnerThisWeek = paidToThisProviderOwnerThisWeek
    }
}

public struct CityJobDeal: Equatable, Sendable {
    public var markID: String
    public var companyID: Int
    public var item: String
    public var price: Double
    public var travelMinutes: Int
    public var workHours: Double
    public var finishHour: Int
    public var displacedJobs: Double
    public var ownBuilding: Bool
}

public enum CityJobRefusal: Error, Equatable, Sendable {
    case wrongTrade, tooLate, noTime, noDemand, linkedAccounts, pairLimit, priceTooHigh, ownerCannotPay
}

public enum CityServiceJobs {
    public static func period(hour: Int, tuning: CityServicesTuning = .bundled) -> Int { hour / max(1, tuning.jobs.periodHours) }

    public static func chanceMille(floors: Int, condition: Double, tuning: CityServicesTuning = .bundled) -> Int {
        let rules = tuning.jobs
        let worn = Int((Double(rules.wornChanceMille) * (100 - min(max(condition, 0), 100)) / 100).rounded())
        return min(rules.chanceCapMille, rules.baseChanceMille + worn + rules.floorChanceMille * max(0, floors - 1))
    }

    public static func newMarks(seed: Int, period: Int, buildings: [CityJobBuilding], open: [CityJobMark],
                                tuning: CityServicesTuning = .bundled) -> [CityJobMark] {
        let rules = tuning.jobs
        let marked = Set(open.map(\.placeID))
        var found: [CityJobMark] = []
        for building in buildings where building.floors > 0 && !marked.contains(building.placeID) {
            if let last = building.lastMarkPeriod, period - last <= rules.cooldownPeriods { continue }
            let base = CityHash.mix(CityHash.mix(seed, CityHash.text(building.placeID)), period)
            guard CityHash.mix(base, 1) % 1000 < chanceMille(floors: building.floors, condition: building.condition, tuning: tuning) else { continue }
            let kinds = rules.kinds.filter { building.floors >= $0.minFloors }
            guard !kinds.isEmpty else { continue }
            let kind = kinds[CityHash.mix(base, 2) % kinds.count]
            let opened = period * rules.periodHours + CityHash.mix(base, 3) % max(1, rules.periodHours)
            found.append(CityJobMark(id: "\(building.placeID)#\(period)", placeID: building.placeID, kind: kind.id,
                                     openedHour: opened, dueHour: opened + rules.offerWaitHours))
        }
        return found
    }

    public static func travelMinutes(distanceSteps: Int, tuning: CityServicesTuning = .bundled) -> Int {
        tuning.jobs.travelBaseMinutes + tuning.jobs.travelMinutesPerStep * max(0, distanceSteps)
    }

    public static func price(market: Double, askPercent: Int, tuning: CityServicesTuning = .bundled) -> Double {
        let percent = min(max(askPercent, tuning.jobs.priceMinPercent), tuning.jobs.priceMaxPercent)
        return (max(0, market) * Double(percent) / 100).rounded()
    }

    public static func weeklyCap(weeklyJobs: Double, tuning: CityServicesTuning = .bundled) -> Double {
        max(0, weeklyJobs) * Double(tuning.jobs.demandSharePercent) / 100
    }

    public static func quote(_ mark: CityJobMark, ownerID: String, provider: CityJobProvider, payer: CityJobPayer, hour: Int,
                             links: CityOwnerLinks = CityOwnerLinks(), tuning: CityServicesTuning = .bundled) -> Result<CityJobDeal, CityJobRefusal> {
        guard let kind = tuning.kind(mark.kind), let item = kind.trades.first(where: { $0.trade == provider.trade })?.item else { return .failure(.wrongTrade) }
        let own = provider.ownerID == ownerID
        if !own && links.together(provider.ownerID, ownerID) { return .failure(.linkedAccounts) }
        let travel = travelMinutes(distanceSteps: provider.distanceSteps, tuning: tuning)
        let finish = hour + Int((Double(travel) / 60 + kind.workHours).rounded(.up))
        if hour >= mark.dueHour || finish > mark.dueHour { return .failure(.tooLate) }
        if provider.freeHours < kind.workHours + Double(travel) * 2 / 60 { return .failure(.noTime) }
        let amount = own ? 0 : price(market: provider.marketPrice, askPercent: provider.askPercent, tuning: tuning)
        let displaced = own || provider.marketPrice <= 0 ? 0 : amount / provider.marketPrice
        if !own {
            if provider.marketPrice <= 0 || provider.cityJobsThisWeek + displaced > weeklyCap(weeklyJobs: provider.weeklyJobs, tuning: tuning) {
                return .failure(.noDemand)
            }
            if payer.paidToThisProviderOwnerThisWeek >= tuning.jobs.pairPaidPerWeek { return .failure(.pairLimit) }
            if amount > price(market: provider.marketPrice, askPercent: payer.ceilingPercent, tuning: tuning) { return .failure(.priceTooHigh) }
            if amount > payer.cash { return .failure(.ownerCannotPay) }
        }
        return .success(CityJobDeal(markID: mark.id, companyID: provider.companyID, item: item, price: amount, travelMinutes: travel,
                                    workHours: kind.workHours, finishHour: finish, displacedJobs: displaced, ownBuilding: own))
    }

    public static func advertFee(market: Double, tuning: CityServicesTuning = .bundled) -> Double {
        max(1, (max(0, market) * Double(tuning.jobs.advertPercent) / 100).rounded())
    }

    public static func expired(_ open: [CityJobMark], hour: Int) -> [CityJobMark] {
        open.filter { hour >= $0.dueHour }
    }

    public static func wear(_ mark: CityJobMark, hour: Int, tuning: CityServicesTuning = .bundled) -> Double {
        let day = max(1, tuning.jobs.periodHours), wait = max(day, tuning.jobs.offerWaitHours)
        let days = min(max(0, hour - mark.openedHour), wait) / day
        return (tuning.kind(mark.kind)?.conditionLoss ?? 0) * Double(days) / Double(wait / day)
    }

    public static func conditionWaiting(_ mark: CityJobMark, condition: Double, from: Int, to: Int,
                                        tuning: CityServicesTuning = .bundled) -> Double {
        min(max(condition - max(0, wear(mark, hour: to, tuning: tuning) - wear(mark, hour: from, tuning: tuning)), 0), 100)
    }

    public static func waited(_ mark: CityJobMark, building: Building, from: Int, to: Int, property: PropertyTuning = .bundled,
                              tuning: CityServicesTuning = .bundled) -> (Building, [PropertyEffect]) {
        var next = building
        next.condition = conditionWaiting(mark, condition: building.condition, from: from, to: to, tuning: tuning)
        let crossed = next.condition < property.district.runDownBelow && building.condition >= property.district.runDownBelow
        return (next, crossed ? [.notice(PropertyNotice(kind: .conditionLow, subjectID: building.id))] : [])
    }
}
