import Foundation

public enum CityHash {
    static let modulus = 2_147_483_647

    public static func text(_ value: String) -> Int {
        value.utf8.reduce(7) { ($0 * 131 + Int($1)) % modulus }
    }

    public static func mix(_ x: Int, _ value: Int) -> Int {
        let a = (x * 48271 + value + 1) % modulus
        return (a * a + a * 7 + 11) % modulus
    }
}

public enum CityLayout {
    public static let reach = 40

    public struct Cell: Equatable, Sendable {
        public var x: Int
        public var y: Int
    }

    public static func area(x: Int, y: Int) -> CityArea {
        let distance = x * x + y * y
        if distance <= 8 || (y < 0 && 2 * abs(x) <= -y) { return .centre }
        if x > 0 && 2 * abs(y) <= x { return .harbour }
        if x < 0 && 2 * abs(y) <= -x { return .oldTown }
        if y > 0 && 2 * abs(x) <= y { return distance >= 36 ? .countryside : .suburbs }
        if x > 0 { return .suburbs }
        if y > 0 { return .riverside }
        return distance >= 36 ? .countryside : .suburbs
    }

    static let cells: [[Cell]] = {
        var found = [[Cell]](repeating: [], count: CityArea.allCases.count)
        for y in -reach...reach {
            for x in -reach...reach { found[area(x: x, y: y).rawValue].append(Cell(x: x, y: y)) }
        }
        return found.map { list in list.sorted { ($0.x * $0.x + $0.y * $0.y, $0.y, $0.x) < ($1.x * $1.x + $1.y * $1.y, $1.y, $1.x) } }
    }()

    public static func blockLimit(_ area: CityArea) -> Int { cells[area.rawValue].count }

    public static func seed(_ city: CityProfile, tuning: CityTuning = .bundled) -> Int {
        CityHash.text("\(city.countryCode):\(city.cityID):\(tuning.rules.layoutVersion)")
    }

    public static func isCapital(country: String, city: String, tuning: CityTuning = .bundled) -> Bool { tuning.capitals[country] == city }

    public static func sizeClass(_ city: CityProfile, tuning: CityTuning = .bundled) -> String {
        if isCapital(country: city.countryCode, city: city.cityID, tuning: tuning) { return "capital" }
        return city.population < tuning.rules.townBelow ? "town" : "big"
    }

    public static func sizePercent(_ city: CityProfile, tuning: CityTuning = .bundled) -> Int {
        switch sizeClass(city, tuning: tuning) {
        case "capital": return 90 + min(25, city.population * 25 / 10_000)
        case "big": return 90 + min(25, max(0, city.population - tuning.rules.townBelow) * 25 / 2850)
        default: return 80 + min(30, city.population * 30 / tuning.rules.townBelow)
        }
    }

    public static func blocksPerCycle(_ area: CityArea, tuning: CityTuning = .bundled) -> Int {
        (tuning.area(area).mix.count + tuning.rules.lotsPerBlock - 1) / tuning.rules.lotsPerBlock
    }

    public static func initialBlocks(_ city: CityProfile, _ area: CityArea, tuning: CityTuning = .bundled) -> Int {
        let places = (tuning.sizes[sizeClass(city, tuning: tuning)]?[area.rawValue] ?? 0) * sizePercent(city, tuning: tuning) / 100
        let mix = max(1, tuning.area(area).mix.count)
        return max(2, (places * 2 + mix) / (2 * mix)) * mix / tuning.rules.lotsPerBlock
    }

    public static func borderBlocks(_ city: CityProfile, _ area: CityArea, tuning: CityTuning = .bundled) -> Int {
        let initial = initialBlocks(city, area, tuning: tuning)
        let extra = max(2 * blocksPerCycle(area, tuning: tuning), (initial * tuning.rules.borderPercent + 99) / 100)
        return min(blockLimit(area), initial + extra)
    }

    public static func styleChoices(country: String, area: CityArea, tuning: CityTuning = .bundled) -> [String] {
        let all = tuning.styles(country: country)
        let kept = area == .oldTown ? all.filter { $0.modern != true } : all
        return (kept.isEmpty ? all : kept).map(\.id).sorted()
    }

    public static func openBlocks(_ city: CityProfile, _ area: CityArea, current: Int, taken: Int, tuning: CityTuning = .bundled) -> Int {
        var blocks = max(current, initialBlocks(city, area, tuning: tuning))
        let border = borderBlocks(city, area, tuning: tuning)
        while taken * 100 >= tuning.rules.growthFullPercent * blocks * tuning.rules.lotsPerBlock && blocks < border {
            blocks = min(border, blocks + blocksPerCycle(area, tuning: tuning))
        }
        return blocks
    }

    public static func places(_ city: CityProfile, _ area: CityArea, blocks: Range<Int>, tuning: CityTuning = .bundled) -> [CityPlace] {
        let seed = seed(city, tuning: tuning)
        var found: [CityPlace] = []
        for block in blocks.clamped(to: 0..<blockLimit(area)) {
            for lot in 0..<tuning.rules.lotsPerBlock { found.append(place(city, seed: seed, area, block: block, lot: lot, tuning: tuning)) }
        }
        return found
    }

    public static func places(_ city: CityProfile, openBlocks: [CityArea: Int] = [:], tuning: CityTuning = .bundled) -> [CityPlace] {
        CityArea.allCases.flatMap { area in
            places(city, area, blocks: 0..<max(openBlocks[area] ?? 0, initialBlocks(city, area, tuning: tuning)), tuning: tuning)
        }
    }

    public static func identifier(_ city: CityProfile, _ area: CityArea, block: Int, lot: Int, tuning: CityTuning = .bundled) -> String {
        "\(city.countryCode).\(city.cityID).\(tuning.rules.layoutVersion).\(area.rawValue).\(block).\(lot)"
    }

    public static func place(id: String, city: CityProfile, tuning: CityTuning = .bundled) -> CityPlace? {
        let parts = id.split(separator: ".").map(String.init)
        guard parts.count == 6, parts[0] == city.countryCode, parts[1] == city.cityID, Int(parts[2]) == tuning.rules.layoutVersion,
              let index = Int(parts[3]), let area = CityArea(rawValue: index), let block = Int(parts[4]), let lot = Int(parts[5]),
              block >= 0, block < blockLimit(area), lot >= 0, lot < tuning.rules.lotsPerBlock else { return nil }
        return place(city, seed: seed(city, tuning: tuning), area, block: block, lot: lot, tuning: tuning)
    }

    static func storeys(_ area: CityArea, country: String, draw: Int, tuning: CityTuning) -> Int {
        guard let mix = tuning.floorMix[country]?[area.rawValue] else { return tuning.area(area).floorsMin }
        return mix[draw % mix.count]
    }


    static func place(_ city: CityProfile, seed: Int, _ area: CityArea, block: Int, lot: Int, tuning: CityTuning) -> CityPlace {
        let rules = tuning.area(area)
        let number = block * tuning.rules.lotsPerBlock + lot
        let offset = CityHash.mix(seed, 100 + area.rawValue) % (rules.mix.count / tuning.rules.lotsPerBlock) * tuning.rules.lotsPerBlock
        let entry = rules.mix[(number * rules.step + offset) % rules.mix.count]
        func draw(_ salt: Int) -> Int { CityHash.mix(CityHash.mix(CityHash.mix(CityHash.mix(seed, area.rawValue), block), lot), salt) }

        let looks = styleChoices(country: city.countryCode, area: area, tuning: tuning)
        let style = looks.isEmpty ? "plain" : looks[draw(5) % looks.count]
        let size = max(10, entry.m2 * tuning.percentTiers[draw(1) % tuning.percentTiers.count] / 100 * (80 + draw(6) % 41) / 100)
        var floorM2 = 0, floors = 0, landM2 = size
        if !entry.land {
            let single = entry.kind == .warehouse || entry.kind == .farm
            let zoneCap = CityZones.maxFloors(area, block: nil, lot: nil, country: city.countryCode, city: city.cityID, tuning: tuning) ?? Int.max
            floors = single ? 1 : min(tuning.floorCap(country: city.countryCode, area: area) ?? rules.floorsMax, zoneCap,
                                    tuning.style(style, country: city.countryCode)?.floorsMax ?? Int.max, storeys(area, country: city.countryCode, draw: draw(2), tuning: tuning))
            floorM2 = size
            landM2 = entry.kind == .farm ? size * 6 : max(80, size * 13 / (10 * floors))
        }
        landM2 = max(landM2, entry.minLandM2 ?? 0)
        let widest = CityZones.zone(area, tuning: tuning).maxSide
        if widest > 0 { landM2 = min(landM2, widest * widest * CityPlace.cellM2 * 120 / 100) }
        let footfall = rules.footfall * (400 + 23 * Int(Double(city.population).squareRoot())) / 1000 * (70 + draw(3) % 61) / 100

        var price = 0, rent = 0
        if entry.land {
            let forest = entry.kind == .forest
            let rate = forest ? tuning.rates["slope"]!.price : tuning.rates["land"]!.price
            price = landM2 * rate * rules.pricePercent * max(city.rentMille, 300) * (forest ? 1000 : rules.landMille) / 100_000_000
            rent = price * tuning.rates["land"]!.rent / 1000 / 12
        } else {
            let rate = tuning.rates[entry.use]!
            price = floorM2 * rate.price * rules.pricePercent * city.rentMille / 100_000
            rent = floorM2 * rate.rent * rules.pricePercent * city.rentMille / 1_200_000
        }
        let worth = 85 + draw(7) % 31
        price = max(1000, price * worth / 100 / 1000 * 1000)
        rent = max(10, rent * worth / 100 / 10 * 10)

        let names = tuning.streets[city.countryCode] ?? ["Main Street {n}"]
        let street = names[(block + area.rawValue * names.count / 6) % names.count]
        let door = block / names.count * 24 + area.rawValue * 4 + lot + 1
        let cell = cells[area.rawValue][block]
        let starter = entry.role == .ready && floorM2 > 0 && floorM2 <= 150 && [CityArea.oldTown, .riverside, .suburbs].contains(area) && draw(4) % 100 < 30
        return CityPlace(id: identifier(city, area, block: block, lot: lot, tuning: tuning), area: area, block: block, lot: lot,
                         x: cell.x * 2 + lot % 2, y: cell.y * 2 + lot / 2, address: street.replacingOccurrences(of: "{n}", with: String(door)),
                         landM2: landM2, floorM2: floorM2, floors: floors, kind: entry.kind, uses: entry.uses, footfall: footfall,
                         basePrice: price, baseRent: rent, starter: starter, style: style, role: entry.role, civic: entry.civic)
    }

    public static func line(_ place: CityPlace) -> String {
        "\(place.id)|\(place.x)|\(place.y)|\(place.address)|\(place.landM2)|\(place.floorM2)|\(place.floors)|\(place.kind.rawValue)|\(place.uses.joined(separator: ","))|\(place.footfall)|\(place.basePrice)|\(place.baseRent)|\(place.starter ? 1 : 0)|\(place.style)|\(place.role.rawValue)|\(place.civic ?? "")\n"
    }

    public static func digest(_ places: [CityPlace]) -> Int {
        places.reduce(7) { sum, place in line(place).utf8.reduce(sum) { ($0 * 131 + Int($1)) % CityHash.modulus } }
    }
}
