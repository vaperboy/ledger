import Foundation

struct ArtPart: Equatable, Sendable {
    var file: String
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var flipped = false
    var mask: String? = nil
    var tint: UInt32? = nil
    var sheen: ArtSheen? = nil
}

struct ArtSheen: Equatable, Sendable {
    var left: Bool
    var x: Double
    var y: Double
    var width: Double
    var from: Double
    var to: Double
    var total: Double
    var top: Double
    var power: Double
    var band: Double
    var centre: Double
    var spread: Double
    var shade: Double
}

struct BuildingLook: Equatable, Hashable, Sendable {
    var family: String
    var tone: Int
    var roof: String
}

struct ArtShape: Equatable, Sendable {
    var name: String
    var floors: Int
    var width: Double
    var height: Double
    var anchorX: Double
    var anchorY: Double
    var scale: Double = BuildingComposer.pointsPerPixel
    var parts: [ArtPart] = []
    var look: BuildingLook? = nil
    var wear: Double = 0
}

struct BuildingRequest: Equatable, Sendable {
    var country: String
    var style: String? = nil
    var floors: Int
    var floorM2: Int = 0
    var side: Int = 1
    var seed: Int
    var tenants: [String] = []
    var toLet = false
}

struct BuildingComposer: Sendable {
    static let pointsPerPixel: Double = 0.2
    static let cellPoints: Double = 22
    static let bay: Double = 40
    static let bayMetres: Double = 4
    static let towerFrom = 12

    static let shops: [String] = ["florist", "cafe", "pharmacy", "bookshop", "bakery", "boutique", "restaurant", "grocery", "pub", "optician",
                                  "bicycle", "salon", "bank", "icecream", "butcher", "convenience"]
    static let businesses: [String] = ["dental", "gym", "law", "tech", "physio", "salon", "architect", "school", "restaurant", "insurance", "clinic"]

    static let styles: [String: (family: String, roofs: [String])] = [
        "wooden": ("nordic", []), "brick": ("brick", []), "nordic": ("nordic2", ["roof.nordicslate", "roof.green", "roof.turf"]),
        "falured": ("nordic", []), "stucco": ("plaster", ["roof.hip", "roof.tile", "roof.copper"]), "functionalist": ("plaster", ["roof.terrace", "roof.green", "roof.gravel"]),
        "tenement": ("plaster", ["roof.tile", "roof.hip", "roof.barrel"]), "gothic": ("brick", ["roof.stepgable", "roof.glazed"]), "panel": ("plaster", ["roof.gravel", "roof.terrace"]),
        "oldbaroque": ("plaster", ["roof.tile", "roof.copper", "roof.barrel"]), "redbrick": ("brick", ["roof.hip", "roof.stepgable", "roof.gravel"]), "timber": ("nordic2", ["roof.tile", "roof.hip", "roof.redmetal"]),
        "halftimber": ("brick", ["roof.halftimber"]), "altbau": ("plaster", ["roof.copper", "roof.tile", "roof.hip"]), "bauhaus": ("plaster", ["roof.terrace", "roof.green"]),
        "victorian": ("brick", ["roof.hip", "roof.stepgable", "roof.gravel"]), "georgian": ("usbrick", ["roof.hip", "roof.gravel", "roof.mansard"]), "tudor": ("brick", ["roof.halftimber"]),
        "haussmann": ("paris", ["roof.mansard"]), "provencal": ("plaster", ["roof.barrel", "roof.tile"]), "colombage": ("brick", ["roof.halftimber"]),
        "andalusian": ("plaster", ["roof.southterrace", "roof.barrel", "roof.terrace"]), "eixample": ("paris", ["roof.terrace", "roof.gravel"]), "mudejar": ("brick", ["roof.glazed", "roof.hip"]),
        "canal": ("brick", ["roof.stepgable"]), "amsterdamschool": ("brick", ["roof.glazed", "roof.hip", "roof.green"]),
        "brownstone": ("usbrick", ["roof.gravel", "roof.watertank", "roof.mansard"]), "mainstreet": ("usbrick", ["roof.gravel", "roof.watertank", "roof.hip"]), "glasstower": ("glass", []),
        "redbrickca": ("usbrick", ["roof.gravel", "roof.hip", "roof.watertank"]), "chateau": ("paris", ["roof.mansard"]), "glassca": ("glass", []),
        "federation": ("brick", ["roof.hip", "roof.redmetal"]), "laceterrace": ("plaster", ["roof.southterrace", "roof.hip"]), "coastal": ("plaster", ["roof.terrace", "roof.pool", "roof.green"]),
        "machiya": ("asian", ["roof.eastasian"]), "zakkyo": ("asian", ["roof.gravel", "roof.terrace"]), "jpmodern": ("asian", ["roof.terrace", "roof.green", "roof.pool"]),
        "hanok": ("asian", ["roof.eastasian"]), "villa": ("usbrick", ["roof.gravel", "roof.green"]), "krtower": ("glass", []),
        "colonialbr": ("plaster", ["roof.barrel", "roof.tile"]), "modernistbr": ("plaster", ["roof.terrace", "roof.green", "roof.pool"]),
        "chalet": ("nordic2", ["roof.alpine"]), "oldtownch": ("plaster", ["roof.tile", "roof.hip"]), "swissmodern": ("plaster", ["roof.terrace", "roof.green"]),
        "colonialmx": ("plaster", ["roof.barrel", "roof.southterrace"]), "hacienda": ("plaster", ["roof.barrel", "roof.tile"]), "mxmodern": ("plaster", ["roof.terrace", "roof.pool"]),
        "windtower": ("plaster", ["roof.desert", "roof.terrace"]), "islamicmodern": ("plaster", ["roof.desert", "roof.terrace"]), "aetower": ("glass", []),
        "palazzo": ("plaster", ["roof.tile", "roof.barrel"]), "coloured": ("plaster", ["roof.tile", "roof.southterrace"]), "rationalist": ("plaster", ["roof.terrace", "roof.gravel"]),
        "gabled": ("brick", ["roof.stepgable"]), "dkbrick": ("brick", ["roof.hip", "roof.glazed"]), "dkmodern": ("brick", ["roof.gravel", "roof.green"]),
        "fiwood": ("nordic", []), "nationalromantic": ("plaster", ["roof.copper", "roof.hip"]), "fimodern": ("nordic2", ["roof.nordicslate", "roof.green"]),
        "georgianie": ("usbrick", ["roof.hip", "roof.gravel"]), "shopfront": ("brick", ["roof.hip", "roof.gravel"]),
        "shophouse": ("asian", ["roof.eastasian", "roof.terrace"]), "colonialsg": ("plaster", ["roof.tile", "roof.hip"]), "gardentower": ("glass", []),
    ]

    static let glassWhenTall: Set<String> = ["nordic", "functionalist", "panel", "bauhaus", "coastal", "zakkyo", "jpmodern", "modernistbr", "swissmodern",
                                             "mxmodern", "islamicmodern", "rationalist", "dkmodern", "fimodern"]

    let set: TileSet

    static let bundled: BuildingComposer? = TileSet.bundled.map(BuildingComposer.init(set:))

    private static func mix(_ seed: Int, _ a: Int, _ b: Int = 0) -> Int {
        var value = UInt64(truncatingIfNeeded: seed) &* 0x9E37_79B9_7F4A_7C15
        value ^= UInt64(truncatingIfNeeded: a &+ 1) &* 0xBF58_476D_1CE4_E5B9
        value ^= UInt64(truncatingIfNeeded: b &+ 1) &* 0x94D0_49BB_1331_11EB
        value ^= value >> 29
        value &*= 0xBF58_476D_1CE4_E5B9
        value ^= value >> 32
        return Int(value % 2_147_483_647)
    }

    private static func channels(_ hex: String) -> [Double] {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return [Double((value >> 16) & 0xFF), Double((value >> 8) & 0xFF), Double(value & 0xFF)]
    }

    static func apart(_ a: String, _ b: String) -> Double {
        zip(channels(a), channels(b)).map { ($0 - $1) * ($0 - $1) }.reduce(0, +).squareRoot()
    }

    static func ratio(tone: String, wall: String) -> UInt32 {
        let shares: [UInt32] = zip(channels(tone), channels(wall)).map { UInt32(min(1, $0 / max($1, 1)) * 255) }
        return shares[0] << 16 | shares[1] << 8 | shares[2]
    }

    func tone(_ look: BuildingLook) -> String {
        let list: [String] = set.tones[look.family] ?? ["#dddddd"]
        return list[min(max(look.tone, 0), list.count - 1)]
    }

    func family(_ request: BuildingRequest) -> String {
        if let style = request.style, let found = Self.styles[style] {
            if Self.glassWhenTall.contains(style) && request.floors >= Self.towerFrom { return "glass" }
            return found.family
        }
        guard let shares = set.countries[request.country]?.families, !shares.isEmpty else { return "plaster" }
        let low = shares.filter { $0.family != "glass" }
        let pool = request.floors >= Self.towerFrom || low.isEmpty ? shares : low
        var draw = Double(Self.mix(request.seed, 1) % 1000) / 1000 * pool.map(\.weight).reduce(0, +)
        for share in pool {
            if draw < share.weight { return share.family }
            draw -= share.weight
        }
        return pool[pool.count - 1].family
    }

    func look(_ request: BuildingRequest, near: [BuildingLook]) -> BuildingLook {
        let family: String = family(request)
        let every: [Int] = Array((set.tones[family] ?? ["#dddddd"]).indices)
        let national: [Int] = set.countries[request.country]?.tones[family] ?? every
        let tones: [Int] = national.count < 3 ? every : national
        let taken: [String] = near.map { tone($0) }
        let distinct: [Int] = tones.filter { index in
            let colour = tone(BuildingLook(family: family, tone: index, roof: ""))
            return taken.allSatisfy { Self.apart(colour, $0) >= 40 }
        }
        let fallback: [Int] = tones.filter { index in near.first.map { $0.family != family || $0.tone != index } ?? true }
        let choice: [Int] = distinct.isEmpty ? (fallback.isEmpty ? tones : fallback) : distinct
        let picked: Int = choice[Self.mix(request.seed, 2) % choice.count]

        var roofs: [String] = request.style.flatMap { Self.styles[$0]?.roofs } ?? []
        if roofs.isEmpty { roofs = set.familyRules[family]?.roofs ?? [] }
        if family == "glass" { roofs = ["roof.green", "roof.pool", "roof.penthouse", "top.crown", "top.slant", "stepped"] }
        let unused: [String] = roofs.filter { roof in !near.contains { $0.roof == roof } }
        let pool: [String] = unused.isEmpty ? roofs : unused
        let roof: String = pool.isEmpty ? "roof.gravel" : pool[Self.mix(request.seed, 3) % pool.count]
        return BuildingLook(family: family, tone: picked, roof: roof)
    }

    func footprint(floorM2: Int, floors: Int, side: Int, seed: Int) -> (left: Int, right: Int) {
        let most: Int = side <= 1 ? 3 : side == 2 ? 5 : 6
        let least: Int = floors <= 2 ? 2 : 3
        let area: Double = floorM2 > 0 ? Double(floorM2) / Double(max(floors, 1)) : Double(side * side) * 40
        let bays: Double = max(area / (Self.bayMetres * Self.bayMetres), 1)
        var left = min(max(Int(bays.squareRoot().rounded()), least), most)
        var right = min(max(Int((bays / Double(left)).rounded(.up)), least), most)
        if Self.mix(seed, 4) % 2 == 0 { swap(&left, &right) }
        if side <= 1 && floors <= 2 && Self.mix(seed, 5) % 4 == 0 { right = 1 }
        return (left, right)
    }

    private struct Sheet {
        var parts: [ArtPart] = []

        mutating func put(_ file: String, anchor: [Double], size: [Double], at x: Double, _ y: Double, scale: Double = 1, flipped: Bool = false,
                          mask: String? = nil, tint: UInt32? = nil) {
            guard !file.isEmpty, anchor.count == 2, size.count == 2 else { return }
            let across: Double = flipped ? size[0] - anchor[0] : anchor[0]
            parts.append(ArtPart(file: file, x: x - across * scale, y: y - anchor[1] * scale, width: size[0] * scale, height: size[1] * scale,
                                 flipped: flipped, mask: mask, tint: tint))
        }

        func shape(name: String, floors: Int, look: BuildingLook?, scale: Double) -> ArtShape {
            let left: Double = parts.map(\.x).min() ?? 0
            let top: Double = parts.map(\.y).min() ?? 0
            let right: Double = parts.map { $0.x + $0.width }.max() ?? 1
            let bottom: Double = parts.map { $0.y + $0.height }.max() ?? 1
            let moved: [ArtPart] = parts.map { part in
                var next = part
                next.x -= left
                next.y -= top
                if var sheen = next.sheen {
                    sheen.x -= left
                    sheen.y -= top
                    next.sheen = sheen
                }
                return next
            }
            return ArtShape(name: name, floors: floors, width: right - left, height: bottom - top, anchorX: -left, anchorY: -top,
                            scale: scale, parts: moved, look: look)
        }
    }

    private func face(_ sheet: inout Sheet, _ key: String, left: Bool, look: BuildingLook, at x: Double, _ y: Double) {
        guard let pair = set.tiles[key] else { return }
        let tile = pair.face(left)
        if tile.files != nil {
            sheet.put(tile.name(tone: look.tone), anchor: tile.anchor, size: tile.size, at: x, y)
        } else {
            sheet.put(tile.name(tone: 0), anchor: tile.anchor, size: tile.size, at: x, y, mask: tile.mask,
                      tint: tile.wall.map { Self.ratio(tone: tone(look), wall: $0) })
        }
    }

    private func overlay(_ sheet: inout Sheet, _ key: String, left: Bool, family: String, at x: Double, _ y: Double) {
        guard let pair = set.interiors[family]?[key] else { return }
        let tile = pair.face(left)
        sheet.put(tile.name(tone: 0), anchor: tile.anchor, size: tile.size, at: x, y)
    }

    private func ground(_ sheet: inout Sheet, shop: String?, left: Bool, look: BuildingLook, at x: Double, _ y: Double) {
        guard let shop else {
            face(&sheet, "\(look.family).emptylet.street", left: left, look: look, at: x, y)
            return
        }
        if look.family == "nordic" {
            face(&sheet, "nordic.emptylet.street", left: left, look: look, at: x, y)
            overlay(&sheet, shop, left: left, family: "nordic", at: x, y)
        } else {
            face(&sheet, shop, left: left, look: look, at: x, y)
        }
    }

    private func business(_ sheet: inout Sheet, upper: String, base: String, left: Bool, look: BuildingLook, at x: Double, _ y: Double) {
        if upper == "office.upper" || upper == "hotelroom.upper" {
            face(&sheet, "\(look.family).\(upper)", left: left, look: look, at: x, y)
        } else {
            face(&sheet, base, left: left, look: look, at: x, y)
            overlay(&sheet, upper, left: left, family: look.family, at: x, y)
        }
    }

    private func variants(_ look: BuildingLook, seed: Int) -> [String] {
        if let groups = set.variantGroups[look.family], !groups.isEmpty {
            return groups[Self.mix(seed, 6) % groups.count].map { "\(look.family).\($0).upper" }
        }
        let own: [String] = ["flats", "flats2", "hotelroom"].map { "\(look.family).\($0).upper" }
        return own.filter { set.tiles[$0] != nil }
    }

    private func streetShop(_ trade: String?, request: BuildingRequest, bay: Int) -> String? {
        if let trade, let street = set.trades[trade]?.street { return street }
        if request.toLet { return nil }
        var index = Self.mix(request.seed, 7, bay) % Self.shops.count
        if bay > 0 && index == Self.mix(request.seed, 7, bay - 1) % Self.shops.count { index = (index + 1) % Self.shops.count }
        return Self.shops[index] + ".street"
    }

    private func upperFloors(_ request: BuildingRequest) -> [Int: String] {
        var found: [Int: String] = [:]
        var floor = 1
        for trade in request.tenants {
            guard let upper = set.trades[trade]?.upper, floor < max(request.floors, 1) else { continue }
            found[floor] = upper
            floor += 1
        }
        return found
    }

    private func block(_ sheet: inout Sheet, request: BuildingRequest, look: BuildingLook, left nL: Int, right nR: Int, floors: Int,
                       at x: Double, _ y: Double, tenants: [Int: String], trade: String?, door: Int?) {
        let pool: [String] = variants(look, seed: request.seed)
        let calm: Bool = look.family == "asian" && floors >= 8
        let grouped: Bool = set.variantGroups[look.family] != nil
        let plain: String = "\(look.family).emptylet.upper"
        for floor in 0..<floors {
            for left in [true, false] {
                let count = left ? nL : nR
                for i in stride(from: count - 1, through: 0, by: -1) {
                    let px: Double = x + (left ? -1 : 1) * Self.bay * Double(i)
                    let py: Double = y - Self.bay / 2 * Double(i) - Self.bay * Double(floor)
                    if floor == 0 {
                        if !left && door == i {
                            face(&sheet, "\(look.family).flatsentrance.street", left: left, look: look, at: px, py)
                        } else {
                            let slot = left ? nR + i : i
                            ground(&sheet, shop: streetShop(trade, request: request, bay: slot), left: left, look: look, at: px, py)
                        }
                    } else if let upper = tenants[floor] {
                        business(&sheet, upper: upper, base: plain, left: left, look: look, at: px, py)
                    } else if !pool.isEmpty {
                        let pick: Int = calm ? 0 : grouped ? (i + floor) : (i + floor + (left ? 0 : 1) + Self.mix(request.seed, 8))
                        face(&sheet, pool[pick % pool.count], left: left, look: look, at: px, py)
                    }
                }
            }
        }
    }

    private func roof(_ sheet: inout Sheet, _ name: String, left nL: Int, right nR: Int, at x: Double, _ top: Double) {
        guard let tile = set.roofs[name] else { return }
        let n = min(nL, nR), long = max(nL, nR)
        guard n > 0 else { return }
        for i in stride(from: (long + n - 1) / n - 1, through: 0, by: -1) {
            let k = Double(min(i * n, long - n))
            let sign: Double = nL > nR ? -1 : 1
            sheet.put(tile.name(tone: 0), anchor: tile.anchor, size: tile.size, at: x + sign * Self.bay * k, top - Self.bay / 2 * k, scale: Double(n) / 3)
        }
    }

    func building(_ request: BuildingRequest, look: BuildingLook) -> ArtShape {
        let floors = max(request.floors, 1)
        let trade: String? = request.tenants.first
        var tenants: [Int: String] = upperFloors(request)
        if tenants.isEmpty && !request.toLet && floors > 1 && Self.mix(request.seed, 9) % 5 < 2 {
            let pick = Self.businesses[Self.mix(request.seed, 10) % Self.businesses.count]
            tenants[1] = pick + ".upper"
        }
        var sheet = Sheet()
        let name: String = "b|\(look.family)|\(look.tone)|\(look.roof)|\(floors)|\(request.floorM2)|\(request.side)|\(request.seed)|\(request.toLet)|\(request.tenants.joined(separator: ","))"
        if look.family == "glass" {
            tower(&sheet, request: request, look: look, floors: floors, trade: trade, tenants: tenants)
        } else {
            let size = footprint(floorM2: request.floorM2, floors: floors, side: request.side, seed: request.seed)
            let wing: Bool = request.side >= 3 && floors >= 2
            if wing {
                let low = max(1, floors / 2)
                let span = min(request.side, 3)
                let wx: Double = -Self.bay * Double(size.left), wy: Double = -Self.bay / 2 * Double(size.left)
                var other = request
                other.seed = Self.mix(request.seed, 11)
                block(&sheet, request: other, look: look, left: span, right: size.right, floors: low, at: wx, wy, tenants: [:], trade: nil, door: nil)
                roof(&sheet, set.familyRules[look.family]?.roofs.last ?? "roof.gravel", left: span, right: size.right, at: wx, wy - Self.bay * Double(low))
            }
            let door: Int? = Self.mix(request.seed, 12) % 5 < 3 ? Self.mix(request.seed, 13) % size.right : nil
            block(&sheet, request: request, look: look, left: size.left, right: size.right, floors: floors, at: 0, 0, tenants: tenants, trade: trade, door: door)
            roof(&sheet, look.roof, left: size.left, right: size.right, at: 0, -Self.bay * Double(floors))
        }
        let spread: (left: Double, right: Double) = (sheet.parts.map(\.x).min() ?? 0, sheet.parts.map { $0.x + $0.width }.max() ?? 0)
        let widest: Double = max(spread.right - spread.left, 1)
        let room: Double = Double(max(request.side, 1)) * Self.cellPoints * 1.9
        return sheet.shape(name: name, floors: floors, look: look, scale: min(Self.pointsPerPixel, room / widest))
    }

    private func tower(_ sheet: inout Sheet, request: BuildingRequest, look: BuildingLook, floors: Int, trade: String?, tenants: [Int: String]) {
        let rules = set.towers
        let choices: [(Int, Int)] = request.side <= 1 ? [(2, 2)] : [(2, 2), (3, 2), (2, 3), (3, 3)]
        var (nL, nR) = choices[Self.mix(request.seed, 14) % choices.count]
        var top: String = look.roof
        var steps: [Int: Bool] = [:]
        if top == "stepped" && floors >= 10 && request.side > 1 {
            nL = 3
            nR = 3
            let first = max(3, floors - 5 - Self.mix(request.seed, 15) % 3)
            let leftFirst = Self.mix(request.seed, 16) % 2 == 0
            steps[first] = leftFirst
            steps[first + 2] = !leftFirst
        } else if floors >= 10 && Self.mix(request.seed, 17) % 100 < 55 {
            steps[floors * (55 + Self.mix(request.seed, 18) % 28) / 100] = Self.mix(request.seed, 19) % 2 == 0
        }
        if top == "stepped" { top = "roof.green" }
        let base: String = Self.mix(request.seed, 20) % 2 == 0 ? "glass.flats.upper" : "glass.flats2.upper"
        let groundHeight = rules.groundHeight
        let total: Double = groundHeight + Self.bay * Double(floors - 1)
        let door: Int = Self.mix(request.seed, 13) % nR

        for i in stride(from: nL - 1, through: 0, by: -1) {
            let x = -Self.bay * Double(i), y = -Self.bay / 2 * Double(i)
            face(&sheet, "glass.emptylet.street", left: true, look: look, at: x, y)
            if let shop = streetShop(trade, request: request, bay: nR + i) { face(&sheet, shop, left: true, look: look, at: x, y) }
        }
        for j in stride(from: nR - 1, through: 0, by: -1) {
            let x = Self.bay * Double(j), y = -Self.bay / 2 * Double(j)
            face(&sheet, door == j ? "glass.flatsentrance.street" : "glass.emptylet.street", left: false, look: look, at: x, y)
            if door != j, let shop = streetShop(trade, request: request, bay: j) { face(&sheet, shop, left: false, look: look, at: x, y) }
        }

        var runs: [(left: Int, right: Int, from: Double, to: Double)] = []
        var start: Double = 0
        for floor in stride(from: 1, to: floors, by: 1) {
            let rise: Double = groundHeight + Self.bay * Double(floor - 1)
            if let onLeft = steps[floor] {
                runs.append((nL, nR, start, rise))
                if let cap = rules.tops["flat.\(nL)x\(nR)"] { sheet.put(cap.name(tone: look.tone), anchor: cap.anchor, size: cap.size, at: 0, -rise) }
                if onLeft { nL = max(nL - 1, 1) } else { nR = max(nR - 1, 1) }
                start = rise
            }
            for left in [true, false] {
                let count = left ? nL : nR
                for i in stride(from: count - 1, through: 0, by: -1) {
                    let x: Double = (left ? -1 : 1) * Self.bay * Double(i)
                    let y: Double = -rise - Self.bay / 2 * Double(i)
                    if let upper = tenants[floor] {
                        business(&sheet, upper: upper, base: base, left: left, look: look, at: x, y)
                    } else {
                        var tile = floor % rules.technicalEvery == 0 ? rules.technicalTile : base
                        let lit = Self.mix(request.seed, floor * 8 + i, left ? 1 : 2)
                        if tile == base && lit % 100 < 7 && !rules.litTiles.isEmpty { tile = rules.litTiles[lit / 100 % rules.litTiles.count] }
                        face(&sheet, tile, left: left, look: look, at: x, y)
                    }
                }
            }
        }
        runs.append((nL, nR, start, total))
        for run in runs {
            for left in [true, false] {
                let width = Self.bay * Double(left ? run.left : run.right)
                let shine = ArtSheen(left: left, x: 0, y: 0, width: width, from: run.from, to: run.to, total: total, top: rules.sheen.topAlpha,
                                     power: rules.sheen.power, band: rules.sheen.bandAlpha, centre: rules.sheen.bandCentre,
                                     spread: rules.sheen.bandWidth, shade: rules.sheen.footShade)
                sheet.parts.append(ArtPart(file: "", x: left ? -width : 0, y: -run.to - width / 2, width: width, height: run.to - run.from + width / 2, sheen: shine))
            }
        }
        let key = "\(nL)x\(nR)"
        if top == "top.slant" || top == "top.crown", let cap = rules.tops["\(top.dropFirst(4)).\(key)"] {
            sheet.put(cap.name(tone: look.tone), anchor: cap.anchor, size: cap.size, at: 0, -total)
            return
        }
        if let cap = rules.tops["flat.\(key)"] { sheet.put(cap.name(tone: look.tone), anchor: cap.anchor, size: cap.size, at: 0, -total) }
        let helipad: Bool = floors >= rules.helipadFrom && Self.mix(request.seed, 21) % 2 == 0
        if let roofTile = set.roofs[helipad ? rules.helipadRoof : top] {
            sheet.put(roofTile.name(tone: 0), anchor: roofTile.anchor, size: roofTile.size, at: 0, -total, scale: Double(min(nL, nR)) / 3)
        }
    }

    func sprite(_ sprite: TileSprite?, name: String, flipped: Bool = false, scale: Double = BuildingComposer.pointsPerPixel) -> ArtShape? {
        guard let sprite else { return nil }
        var sheet = Sheet()
        sheet.put(sprite.name(tone: 0), anchor: sprite.anchor, size: sprite.size, at: 0, 0, flipped: flipped)
        return sheet.shape(name: "p|\(name)|\(flipped)", floors: 0, look: nil, scale: scale)
    }

    static func homeFamily(_ country: String) -> String {
        switch country {
        case "NO", "SE", "FI", "DK": return "nordic"
        case "US", "CA", "AU": return "usa"
        case "ES", "IT", "BR", "MX", "AE", "SG": return "warm"
        default: return "europe"
        }
    }

    private func placed(_ sprite: TileSprite, name: String, side: Int, floors: Int) -> ArtShape {
        var sheet = Sheet()
        sheet.put(sprite.name(tone: 0), anchor: sprite.anchor, size: sprite.size, at: 0, 0)
        let width: Double = sprite.size.first ?? 1
        let room: Double = Double(max(side, 1)) * Self.cellPoints * 1.9
        return sheet.shape(name: name, floors: floors, look: nil, scale: min(Self.pointsPerPixel, room / max(width, 1)))
    }

    static func homeKey(country: String, floorM2: Int, floors: Int) -> String {
        let family: String = homeFamily(country)
        let level: Int = floorM2 < 90 ? 1 : floorM2 < 140 ? 2 : floorM2 < 200 ? 3 : floorM2 < 300 ? 4 : 5
        guard floors == 1 else { return "home.\(family).\(level)" }
        let flat: String = family == "europe" ? "nordic" : family
        let highest: Int = flat == "nordic" ? 1 : 2
        return "home.\(flat).\(min(level, highest))"
    }

    func home(country: String, floorM2: Int, side: Int, floors: Int) -> ArtShape? {
        let key: String = Self.homeKey(country: country, floorM2: floorM2, floors: floors)
        return set.homes[key].map { placed($0, name: "h|\(key)|\(side)", side: side, floors: 1) }
    }

    func firm(_ key: String, side: Int) -> ArtShape? {
        guard let steps = set.firms[key], !steps.isEmpty else { return nil }
        let limit: Double = Double(max(side, 1)) * Self.cellPoints * 1.9
        let fitting = steps.indices.filter { (steps[$0].size.first ?? 0) * Self.pointsPerPixel <= limit }
        let step: Int = fitting.last ?? 0
        return placed(steps[step], name: "f|\(key)|\(step)|\(side)", side: side, floors: 1)
    }

    func company(trade: String?, request: BuildingRequest) -> ArtShape? {
        guard let trade, let found = set.trades[trade], let firm = found.firm else { return nil }
        if (found.street != nil || found.upper != nil) && (request.side <= 1 || request.floors > 2) { return nil }
        return self.firm(firm, side: request.side)
    }
}
