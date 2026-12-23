import Foundation

struct WhatsNewFeature: Codable, Hashable {
    var title: String
    var text: String
    var painting: String
    var priority: Int
    var order: Int
    var focus: Double?
}

struct WhatsNewUpdate: Codable, Hashable, Identifiable {
    var id: String
    var fromBuild: Int
    var name: String
    var date: String?
    var features: [WhatsNewFeature]

    var shownFeatures: [WhatsNewFeature] { features.sorted { $0.order < $1.order } }
}

struct WhatsNewPage: Hashable, Identifiable {
    var updateID: String
    var label: String
    var feature: WhatsNewFeature

    var id: String { updateID + "." + String(feature.order) }
}

struct WhatsNewPlan: Equatable {
    var pages: [WhatsNewPage]
    var record: Int?
}

enum WhatsNewPlanner {
    static let existingPlayerBuild = 71
    static let pageLimit = 5

    static func plan(updates: [WhatsNewUpdate], current: Int, seen: Int?, hasSave: Bool) -> WhatsNewPlan {
        guard current > 0 else { return WhatsNewPlan(pages: [], record: nil) }
        guard let base = seen ?? (hasSave ? existingPlayerBuild : nil) else { return WhatsNewPlan(pages: [], record: current) }
        guard current > base else { return WhatsNewPlan(pages: [], record: nil) }
        return WhatsNewPlan(pages: pages(updates: updates, after: base, upTo: current), record: current)
    }

    static func pages(updates: [WhatsNewUpdate], after base: Int, upTo current: Int) -> [WhatsNewPage] {
        let missed = newestFirst(updates.filter { $0.fromBuild > base && $0.fromBuild <= current })
        let all = missed.enumerated().flatMap { (rank, update) in
            update.features.map { (rank: rank, updateID: update.id, feature: $0) }
        }
        let best = all.sorted { ($0.feature.priority, $0.rank, $0.feature.order) < ($1.feature.priority, $1.rank, $1.feature.order) }
            .prefix(pageLimit)
        return best.sorted { ($0.rank, $0.feature.order) < ($1.rank, $1.feature.order) }
            .map { WhatsNewPage(updateID: $0.updateID, label: label(rank: $0.rank), feature: $0.feature) }
    }

    static func newestFirst(_ updates: [WhatsNewUpdate]) -> [WhatsNewUpdate] {
        updates.sorted { $0.fromBuild > $1.fromBuild }
    }

    static func label(rank: Int) -> String {
        switch rank {
        case 0: return "New today"
        case 1: return "From the update before"
        default: return "Also new since you last played"
        }
    }
}

enum WhatsNewCatalog {
    private struct File: Codable { var updates: [WhatsNewUpdate] }

    static func decode(_ data: Data) throws -> [WhatsNewUpdate] {
        try JSONDecoder().decode(File.self, from: data).updates
    }

    static let updates: [WhatsNewUpdate] = {
        guard let root = Bundle.main.resourcePath,
              let data = FileManager.default.contents(atPath: root + "/Content/whats-new.json"),
              let list = try? decode(data) else { return [] }
        return WhatsNewPlanner.newestFirst(list)
    }()
}
