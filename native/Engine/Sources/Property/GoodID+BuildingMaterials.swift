import GameCore

extension GoodID {
    public static let cement = GoodID(rawValue: "cement")
    public static let steel = GoodID(rawValue: "steel")
    public static let glass = GoodID(rawValue: "glass")
    public static let timber = GoodID(rawValue: "timber")
    public static let bricks = GoodID(rawValue: "bricks")
    public static let wiring = GoodID(rawValue: "wiring")
    public static let pipes = GoodID(rawValue: "pipes")

    public static let buildingMaterials: [GoodID] = [.cement, .steel, .glass, .timber, .bricks, .wiring, .pipes]
}
