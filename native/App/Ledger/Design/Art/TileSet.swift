import Foundation

struct TileFace: Decodable, Sendable {
    var file: String?
    var files: [String]?
    var size: [Double]
    var anchor: [Double]
    var mask: String?
    var wall: String?

    func name(tone: Int) -> String {
        if let files, !files.isEmpty { return files[min(max(tone, 0), files.count - 1)] }
        return file ?? ""
    }
}

struct TilePair: Decodable, Sendable {
    var family: String?
    var L: TileFace
    var R: TileFace

    func face(_ left: Bool) -> TileFace { left ? L : R }
}

struct TileSprite: Decodable, Sendable {
    var file: String?
    var files: [String]?
    var size: [Double]
    var anchor: [Double]
    var metres: [Double]?

    func name(tone: Int) -> String {
        if let files, !files.isEmpty { return files[min(max(tone, 0), files.count - 1)] }
        return file ?? ""
    }
}

struct TileTrade: Decodable, Sendable {
    var street: String?
    var upper: String?
    var firm: String?
}

struct TileShare: Decodable, Sendable {
    var family: String
    var weight: Double

    init(from decoder: any Decoder) throws {
        var list = try decoder.unkeyedContainer()
        family = try list.decode(String.self)
        weight = try list.decode(Double.self)
    }
}

struct TileCountry: Decodable, Sendable {
    var families: [TileShare]
    var tones: [String: [Int]]
}

struct TileFamily: Decodable, Sendable {
    var roofs: [String]
}

struct TileTowers: Decodable, Sendable {
    struct Sheen: Decodable, Sendable {
        var topAlpha: Double
        var power: Double
        var bandAlpha: Double
        var bandCentre: Double
        var bandWidth: Double
        var footShade: Double
    }

    var groundHeight: Double
    var technicalEvery: Int
    var technicalTile: String
    var litTiles: [String]
    var helipadFrom: Int
    var helipadRoof: String
    var tops: [String: TileSprite]
    var sheen: Sheen
}

struct TileSet: Decodable, Sendable {
    var tiles: [String: TilePair]
    var interiors: [String: [String: TilePair]]
    var roofs: [String: TileSprite]
    var firms: [String: [TileSprite]]
    var homes: [String: TileSprite]
    var cars: [String: TileSprite]
    var nature: [String: TileSprite]
    var trades: [String: TileTrade]
    var tones: [String: [String]]
    var countries: [String: TileCountry]
    var familyRules: [String: TileFamily]
    var variantGroups: [String: [[String]]]
    var towers: TileTowers

    static func load(_ data: Data) -> TileSet? { try? JSONDecoder().decode(TileSet.self, from: data) }

    static let folder: String = (Bundle.main.resourcePath ?? "") + "/Content/tiles"

    static let bundled: TileSet? = (try? Data(contentsOf: URL(fileURLWithPath: folder + "/tiles.json"))).flatMap(load)
}
