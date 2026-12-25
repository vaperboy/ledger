import Foundation

public struct PeopleShop: Equatable, Sendable, Identifiable {
    public var placeID: String
    public var name: String
    public var trade: String
    public var distance: Int
    public var pull: Double
    public var draws: [CityPersonReason: Double]
    public var priceLevel: Double
    public var quality: Double
    public var waitShare: Double
    public var word: Double
    public var open: Bool
    public var companyID: Int?

    public var id: String { placeID }

    public init(placeID: String, name: String, trade: String, distance: Int = 0, pull: Double = 1, draws: [CityPersonReason: Double] = [:], priceLevel: Double = 1,
                quality: Double = 60, waitShare: Double = 0, word: Double = 0, open: Bool = true) {
        self.placeID = placeID
        self.name = name
        self.trade = trade
        self.distance = distance
        self.pull = pull
        self.draws = draws
        self.priceLevel = priceLevel
        self.quality = quality
        self.waitShare = waitShare
        self.word = word
        self.open = open
    }
}

public struct PeopleCatchment: Equatable, Sendable {
    public var home: PeopleHome
    public var shops: [PeopleShop]

    public init(home: PeopleHome, shops: [PeopleShop]) {
        self.home = home
        self.shops = shops
    }
}

public struct PeopleWorkplace: Equatable, Sendable, Identifiable {
    public var placeID: String
    public var kind: CityPlaceKind
    public var jobs: Int
    public var distance: Int

    public var id: String { placeID }

    public init(placeID: String, kind: CityPlaceKind, jobs: Int, distance: Int) {
        self.placeID = placeID
        self.kind = kind
        self.jobs = jobs
        self.distance = distance
    }
}

public struct PeopleShopChoice: Equatable, Sendable, Identifiable {
    public var shop: PeopleShop
    public var reason: CityPersonReason
    public var visits = 1

    public var id: String { shop.placeID }
}

public struct PeopleDay: Equatable, Sendable {
    public var person: CityPerson
    public var job: String
    public var workplaceID: String?
    public var shopping: [PeopleShopChoice]
    public var homeAddress = ""
    public var workAddress: String?
}

public struct PeopleRegular: Equatable, Sendable, Identifiable {
    public var person: CityPerson
    public var happy: Bool
    public var broughtFriend: Bool
    public var friendNames: [String] = []
    public var visits = 1

    public var id: String { person.id }
}

public struct PeopleLostRegular: Equatable, Sendable, Identifiable {
    public var person: CityPerson
    public var reason: CityPersonReason
    public var visits = 1

    public var id: String { person.id }
}

public struct PeopleRegularsRead: Equatable, Sendable {
    public var count: Int
    public var happy: Int
    public var friends: Int
    public var lost: [CityPersonReason: Int]
    public var shown: [PeopleRegular]
    public var shownLost: [PeopleLostRegular]

    public var lostCount: Int { lost.values.reduce(0, +) }
}

public enum CityShopping {
    public static func chance(of placeID: String, among shops: [PeopleShop]) -> Double {
        let total = shops.reduce(0) { $0 + $1.pull }
        return total > 0 ? (shops.first { $0.placeID == placeID }?.pull ?? 0) / total : 0
    }

    static func errands(_ person: CityPerson, shops: [PeopleShop], tuning: PeopleTuning) -> [String] {
        Array(Set(shops.map(\.trade)).sorted {
            (PeopleDraw.unit("errand|\(person.id)|\($0)"), $0) < (PeopleDraw.unit("errand|\(person.id)|\($1)"), $1)
        }.prefix(tuning.shopping.errands))
    }

    static func pick(_ person: CityPerson, trade: String, among shops: [PeopleShop]) -> PeopleShop? {
        PeopleDraw.pick("shop|\(person.id)|\(trade)", shops.sorted { $0.placeID < $1.placeID }, id: { $0.placeID }, weight: { $0.pull })
    }

    static func reason(_ chosen: PeopleShop, among shops: [PeopleShop], tuning: PeopleTuning) -> CityPersonReason {
        guard shops.count > 1 else { return .onlyOne }
        var best: (reason: CityPersonReason, lead: Double)?
        for reason in [CityPersonReason.cheapest, .busyStreet, .nearShops, .transport] {
            if reason == .cheapest && shops.contains(where: { $0.priceLevel < chosen.priceLevel }) { continue }
            let average = shops.reduce(0) { $0 + ($1.draws[reason] ?? 1) } / Double(shops.count)
            let lead = (chosen.draws[reason] ?? 1) / max(average, 0.000001)
            if lead > tuning.shopping.standoutLead && lead > (best?.lead ?? 0) { best = (reason, lead) }
        }
        if let best { return best.reason }
        return shops.allSatisfy({ $0.distance >= chosen.distance }) ? .closest : .handy
    }

    public static func day(_ person: CityPerson, workplaces: [PeopleWorkplace], shops: [PeopleShop], tuning: PeopleTuning = .bundled) -> PeopleDay {
        var job = tuning.stage(person.stage).job
        var workplaceID: String?
        if job.isEmpty {
            let found = PeopleDraw.pick("job|\(person.id)", workplaces, id: { $0.placeID },
                                        weight: { Double($0.jobs) / (1 + Double($0.distance) / tuning.staff.distanceScale) })
            if let found, let titles = tuning.jobTitles[found.kind.rawValue], !titles.isEmpty {
                job = titles[PeopleDraw.index("title|\(person.id)", count: titles.count)]
                workplaceID = found.placeID
            } else {
                job = tuning.awayJob
            }
        }
        let shopping: [PeopleShopChoice] = errands(person, shops: shops, tuning: tuning).compactMap { trade in
            let options = shops.filter { $0.trade == trade && stopping(person, shop: $0, tuning: tuning).reason == nil }
            return pick(person, trade: trade, among: options).map { PeopleShopChoice(shop: $0, reason: reason($0, among: options, tuning: tuning), visits: visits(person, shop: $0, tuning: tuning)) }
        }
        return PeopleDay(person: person, job: job, workplaceID: workplaceID, shopping: shopping)
    }

    static func visits(_ person: CityPerson, shop: PeopleShop, tuning: PeopleTuning) -> Int {
        PeopleDraw.between("visits|\(shop.placeID)|\(person.id)", tuning.shopping.visits(shop.trade))
    }

    static func friends(of person: CityPerson, shop: PeopleShop, names: PeopleNames) -> [String] {
        guard !names.first.isEmpty else { return [] }
        let count = 1 + PeopleDraw.index("friends|\(shop.placeID)|\(person.id)", count: 2)
        var found: [String] = []
        for turn in 0..<count {
            let name = names.first[PeopleDraw.index("friendname|\(shop.placeID)|\(person.id)|\(turn)", count: names.first.count)]
            if !found.contains(name) { found.append(name) }
        }
        return found
    }

    public static func allRegulars(of placeID: String, catchments: [PeopleCatchment], names: PeopleNames, tuning: PeopleTuning = .bundled) -> (kept: [String], lost: [String]) {
        var all = tuning
        all.regulars.shown = Int.max
        let read = regulars(of: placeID, catchments: catchments, names: names, tuning: all)
        return (read.shown.map(\.id), read.shownLost.map(\.id))
    }

    static func stopping(_ person: CityPerson, shop: PeopleShop, tuning: PeopleTuning) -> (reason: CityPersonReason?, happy: Bool) {
        guard shop.open else { return (.closed, false) }
        let rules = tuning.regulars
        let key = "\(shop.placeID)|\(person.id)"
        let queue = PeopleDraw.between("queue|\(key)", rules.queueTolerance)
        let price = PeopleDraw.between("price|\(key)", rules.priceTolerance)
        let quality = PeopleDraw.between("quality|\(key)", rules.qualityFloor)
        let breaches: [(CityPersonReason, Double)] = [
            (.queue, (shop.waitShare - queue) / queue),
            (.price, (shop.priceLevel - price) / (price - 1)),
            (.quality, (quality - shop.quality) / quality),
        ]
        if let worst = breaches.filter({ $0.1 > 0 }).max(by: { $0.1 < $1.1 }) { return (worst.0, false) }
        let happy = shop.waitShare <= queue * rules.happyQueueShare && shop.priceLevel <= price - rules.happyPriceMargin
            && shop.quality >= quality + rules.happyQualityMargin
        return (nil, happy)
    }

    public static func regulars(of placeID: String, catchments: [PeopleCatchment], names: PeopleNames, tuning: PeopleTuning = .bundled) -> PeopleRegularsRead {
        let rules = tuning.regulars
        var read = PeopleRegularsRead(count: 0, happy: 0, friends: 0, lost: [:], shown: [], shownLost: [])
        for catchment in catchments.sorted(by: { ($0.home.distance, $0.home.placeID) < ($1.home.distance, $1.home.placeID) }) {
            guard let target = catchment.shops.first(where: { $0.placeID == placeID }) else { continue }
            for person in CityResidents.residents(of: catchment.home, names: names, tuning: tuning) {
                guard PeopleDraw.unit("regular|\(target.trade)|\(person.id)") < rules.share,
                      errands(person, shops: catchment.shops, tuning: tuning).contains(target.trade) else { continue }
                let options = catchment.shops.filter {
                    $0.trade == target.trade && ($0.placeID == placeID || stopping(person, shop: $0, tuning: tuning).reason == nil)
                }
                guard pick(person, trade: target.trade, among: options)?.placeID == placeID else { continue }
                let found = stopping(person, shop: target, tuning: tuning)
                if let reason = found.reason {
                    read.lost[reason, default: 0] += 1
                    if read.shownLost.count < rules.shown { read.shownLost.append(PeopleLostRegular(person: person, reason: reason, visits: visits(person, shop: target, tuning: tuning))) }
                } else {
                    let friend = found.happy && PeopleDraw.unit("friend|\(placeID)|\(person.id)") < target.word
                    read.count += 1
                    if found.happy { read.happy += 1 }
                    if friend { read.friends += 1 }
                    if read.shown.count < rules.shown {
                        read.shown.append(PeopleRegular(person: person, happy: found.happy, broughtFriend: friend, friendNames: friend ? friends(of: person, shop: target, names: names) : [],
                                                        visits: visits(person, shop: target, tuning: tuning)))
                    }
                }
            }
        }
        return read
    }
}
