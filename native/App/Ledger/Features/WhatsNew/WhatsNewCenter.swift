import Foundation
import Observation
import UIKit

@MainActor @Observable
final class WhatsNewCenter {
    static let shared = WhatsNewCenter()
    static let seenKey = "whatsNew.seenBuild"
    static let task = "whatsNew"
    static let route = "whatsNew"
    private static let paintingPixels = 1216

    private(set) var pages: [WhatsNewPage] = []
    private(set) var presented = false
    private(set) var paintings: [String: UIImage] = [:]
    var suspended = false
    var index = 0

    @ObservationIgnored private var record: Int?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var waiting: Bool { !pages.isEmpty }
    var isShown: Bool { presented && !suspended }
    var seenBuild: Int? { defaults.object(forKey: Self.seenKey) as? Int }

    func prepareAtLaunch(hasSave: Bool) {
        if TestHooks.shared.openRoute == Self.route { preview(); return }
        guard !TestHooks.shared.automated else { return }
        prepare(updates: WhatsNewCatalog.updates, current: LaunchGuard.build, hasSave: hasSave)
    }

    func prepare(updates: [WhatsNewUpdate], current: Int, hasSave: Bool) {
        let plan = WhatsNewPlanner.plan(updates: updates, current: current, seen: seenBuild, hasSave: hasSave)
        guard !plan.pages.isEmpty else {
            if let build = plan.record { defaults.set(build, forKey: Self.seenKey) }
            return
        }
        pages = plan.pages
        record = plan.record
        index = 0
    }

    func preview() {
        guard !presented else { return }
        pages = WhatsNewPlanner.pages(updates: WhatsNewCatalog.updates, after: 0, upTo: Int.max)
        record = nil
        index = 0
    }

    func loadPaintings(scale: CGFloat) async {
        for page in pages {
            let name = page.feature.painting
            guard paintings[name] == nil, let source = ArtAsset.source(name) else { continue }
            paintings[name] = await ArtLoader.shared.image(source, pixels: Self.paintingPixels, scale: scale)
        }
    }

    func present() {
        guard waiting, !presented else { return }
        presented = true
        if let record { defaults.set(record, forKey: Self.seenKey) }
    }

    func dismiss() {
        presented = false
        suspended = false
        pages = []
        paintings = [:]
        record = nil
    }
}
