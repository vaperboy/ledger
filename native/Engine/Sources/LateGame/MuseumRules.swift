import Foundation

public enum MuseumRules {
    public static func canOpen(hasGallery: Bool, pieces: Int, tuning: LateTuning = .bundled) -> Bool {
        hasGallery && pieces >= tuning.museum.minPieces
    }

    public static func themes(kinds: [String], tuning: LateTuning = .bundled) -> [String] {
        Dictionary(grouping: kinds, by: { $0 }).filter { $0.value.count >= tuning.museum.themeSize }.keys.sorted()
    }
}
