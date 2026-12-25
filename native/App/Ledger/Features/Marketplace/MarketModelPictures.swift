import Businesses

enum MarketModelPictures {
    static func named(_ title: String) -> String? {
        VehicleCatalog.allArtKeys
            .compactMap { (key: String) -> (key: String, name: String)? in
                VehicleCatalog.modelName(artKey: key).map { (name: String) -> (key: String, name: String) in (key: key, name: name) }
            }
            .filter { (model: (key: String, name: String)) -> Bool in title == model.name || title.hasPrefix(model.name + " ") }
            .max { $0.name.count < $1.name.count }?.key
    }

    private static let bodies: [(words: [String], cell: String)] = [
        (["panel", "van"], "van_l"), (["estate"], "car_estate"), (["hatchback"], "car_compact"), (["suv"], "car_suv"),
        (["pickup"], "pickup"), (["limousine"], "limousine"), (["van"], "van_box"),
    ]

    static func body(_ title: String) -> String? {
        let said: Set<String> = Set(title.lowercased().split(separator: " ").map { String($0) })
        return bodies.first { (entry: (words: [String], cell: String)) -> Bool in entry.words.allSatisfy { said.contains($0) } }?.cell
    }

    static func cell(kind: String, title: String) -> String? {
        guard kind == "car" || kind == "van" else { return nil }
        return named(title) ?? body(title)
    }
}
