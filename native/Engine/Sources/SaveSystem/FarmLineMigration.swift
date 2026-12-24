import Foundation
import GameCore
import Businesses

enum FarmLineMigration {
    static func apply(_ state: [String: JSONValue]) -> [String: JSONValue] {
        guard (state["cos"]?.array ?? []).contains(where: { FarmFactory.handles($0["type"].string) }),
              let raw = try? JSONEncoder().encode(JSONValue.object(state)),
              var game = try? JSONDecoder().decode(GameState.self, from: raw) else { return state }
        FarmFactory.convert(&game)
        guard let written = try? JSONEncoder().encode(game), let next = (try? JSONDecoder().decode(JSONValue.self, from: written))?.object else { return state }
        return next
    }
}
