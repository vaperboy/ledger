import SwiftUI

enum PosterColours {
    static let shop = ["svc", "venue", "retail", "prod", "logi", "rent"]

    static func pair(_ id: String) -> (Color, Color) {
        let spec = EmblemCatalog.familyColors(id)
        return (Color(hex: spec.0), Color(hex: spec.1))
    }

    static func pair(at index: Int) -> (Color, Color) { pair(shop[abs(index % shop.count)]) }
}
