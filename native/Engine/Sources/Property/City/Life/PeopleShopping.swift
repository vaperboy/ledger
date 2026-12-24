import Foundation

public struct PeopleShop: Equatable, Sendable, Identifiable {
    public var placeID: String
    public var name: String
    public var category: String
    public var distance: Int
    public var priceLevel: Double
    public var quality: Double
    public var waitShare: Double
    public var open: Bool

    public var id: String { placeID }

    public init(placeID: String, name: String, category: String, distance: Int, priceLevel: Double = 1, quality: Double = 60, waitShare: Double = 0, open: Bool = true) {
        self.placeID = placeID
        self.name = name
        self.category = category
        self.distance = distance
        self.priceLevel = priceLevel
        self.quality = quality
        self.waitShare = waitShare
        self.open = open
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

    public var id: String { shop.placeID }
}

public struct PeopleDay: Equatable, Sendable {
    public var person: CityPerson
    public var job: String
    public var workplaceID: String?
    public var shopping: [PeopleShopChoice]
}

public struct PeopleRegular: Equatable, Sendable, Identifiable {
    public var person: CityPerson
    public var happy: Bool
    public var broughtFriend: Bool

    public var id: String { person.id }
}

public struct PeopleLostRegular: Equatable, Sendable, Identifiable {
    public var person: CityPerson
    public var reason: CityPersonReason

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
    static func factors(_ shop: PeopleShop, stage: CityLifeStage, tuning: PeopleTuning) -> [(CityPersonReason, Double)] {
        let taste = tuning.stage(stage)
        return [
            (.closest, 1 / (1 + Double(shop.distance) / tuning.shopping.distanceScale)),
            (.cheapest, pow(1 / max(shop.priceLevel, 0.1), taste.priceWeight)),
            (.best, pow((max(shop.quality, 0) + 20) / 80, taste.qualityWeight)),
            (.shortQueue, max(0.05, 1 - tuning.shopping.queueWeight * shop.waitShare)),
        ]
    }

    static func choose(_ person: CityPerson, among shops: [PeopleShop], tuning: PeopleTuning) -> PeopleShopChoice? {
        let weighed = shops.map { (shop: $0, factors: factors($0, stage: person.stage, tuning: tuning)) }
        guard let found = PeopleDraw.pick("shop|\(person.id)", weighed, id: { $0.shop.placeID }, weight: { $0.factors.reduce(1) { $0 * $1.1 } }) else { return nil }
        guard shops.count > 1 else { return PeopleShopChoice(shop: found.shop, reason: .onlyOne) }
        var best: (reason: CityPersonReason, lead: Double) = (.closest, -Double.infinity)
        for (slot, factor) in found.factors.enumerated() {
            let average = weighed.reduce(0.0) { $0 + log($1.factors[slot].1) } / Double(weighed.count)
            let lead = log(factor.1) - average
            if lead > best.lead { best = (factor.0, lead) }
        }
        return PeopleShopChoice(shop: found.shop, reason: best.reason)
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
        let open = Dictionary(grouping: shops.filter(\.open), by: \.category)
        let wanted = open.keys.sorted { PeopleDraw.unit("errand|\(person.id)|\($0)") < PeopleDraw.unit("errand|\(person.id)|\($1)") }
            .prefix(tuning.shopping.errands)
        let shopping = wanted.compactMap { choose(person, among: open[$0]!.sorted { $0.placeID < $1.placeID }, tuning: tuning) }
        return PeopleDay(person: person, job: job, workplaceID: workplaceID, shopping: shopping)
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

    public static func regulars(of shop: PeopleShop, homes: [PeopleHome], names: PeopleNames, tuning: PeopleTuning = .bundled) -> PeopleRegularsRead {
        let rules = tuning.regulars
        var read = PeopleRegularsRead(count: 0, happy: 0, friends: 0, lost: [:], shown: [], shownLost: [])
        var seen = 0
        for home in homes.sorted(by: { ($0.distance, $0.placeID) < ($1.distance, $1.placeID) }) {
            let chance = rules.share / (1 + Double(home.distance) / rules.distanceScale)
            let shares = CityResidents.shares(home.surroundings, tuning: tuning)
            for index in 0..<max(0, home.residents) where seen < rules.most {
                guard PeopleDraw.unit("regular|\(shop.placeID)|\(home.placeID)#\(index)") < chance else { continue }
                seen += 1
                let person = CityResidents.person(home: home, index: index, names: names, shares: shares, tuning: tuning)
                let found = stopping(person, shop: shop, tuning: tuning)
                if let reason = found.reason {
                    read.lost[reason, default: 0] += 1
                    if read.shownLost.count < rules.shown { read.shownLost.append(PeopleLostRegular(person: person, reason: reason)) }
                } else {
                    let friend = found.happy && PeopleDraw.unit("friend|\(shop.placeID)|\(person.id)") < rules.friendChance
                    read.count += 1
                    if found.happy { read.happy += 1 }
                    if friend { read.friends += 1 }
                    if read.shown.count < rules.shown { read.shown.append(PeopleRegular(person: person, happy: found.happy, broughtFriend: friend)) }
                }
            }
        }
        return read
    }
}
