import Foundation
import GameCore

public enum VehicleCatalog {
    static let book: JSONValue = {
        guard let url = Bundle.module.url(forResource: "vehicle_art", withExtension: "json", subdirectory: "Resources"),
              let raw = try? Data(contentsOf: url), let json = try? JSONDecoder().decode(JSONValue.self, from: raw) else { return .null }
        return json
    }()

    public static func artKeys(_ modelID: String) -> [String] { book["models"][modelID].array.map { (k: JSONValue) -> String in k.string } }

    public static func modelName(artKey: String) -> String? {
        let n: JSONValue = book["names"][artKey]
        return n.isNull ? nil : n.string
    }

    public static func variant(modelID: String, index: Int) -> (art: String, model: String)? {
        let keys: [String] = artKeys(modelID)
        guard !keys.isEmpty else { return nil }
        let key: String = keys[max(0, index) % keys.count]
        guard let name = modelName(artKey: key) else { return nil }
        return (key, name)
    }

    public static var allModelIDs: [String] { Array(book["models"].object.keys).sorted() }
    public static var allArtKeys: [String] { Array(book["names"].object.keys).sorted() }

    public static func isPlaceholder(_ artKey: String) -> Bool { artKey.hasPrefix("vehicle.") }
}
