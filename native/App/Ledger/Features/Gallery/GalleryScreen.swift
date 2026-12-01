import SwiftUI

/// The hidden screen that plays every moment, haptic and sound on demand, at normal speed or in slow motion.
struct GalleryScreen: View {
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @State private var section: String = TestHooks.shared.gallerySection ?? "events"
    @State private var slow: Int = Int(TestHooks.shared.slow.rounded())
    @State private var reduce: ReduceChoice = ReduceChoice(TestHooks.shared.reduceMotion)

    private enum ReduceChoice: String, CaseIterable {
        case system = "System", on = "On", off = "Off"

        init(_ value: Bool?) {
            switch value {
            case true?: self = .on
            case false?: self = .off
            default: self = .system
            }
        }

        var value: Bool? {
            switch self {
            case .system: return nil
            case .on: return true
            case .off: return false
            }
        }
    }

    private let speeds: [Int] = [1, 2, 4, 10]

    var body: some View {
        let sections: [GallerySection] = GalleryCatalog.sections
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                controls
                SegmentedPill(items: sections.map { $0.id }, title: { (id: String) -> String in sections.first(where: { $0.id == id })?.title ?? id },
                              selection: $section, identifier: { (id: String) -> String in "gallery-section-\(id)" })
                if store.engine == nil {
                    EmptyState(glyph: Glyph.info, title: "Start or load a game to use the gallery")
                } else if let chosen = sections.first(where: { $0.id == section }) {
                    if let page = chosen.page {
                        MBGalleryPage(page)
                    } else {
                        if chosen.id == "controls" {
                            GalleryControls()
                        } else {
                            if section == "motion" || section == "grid", let id = GalleryMotionRequest.shared.id {
                                GalleryMotionView(id: id).id(GalleryMotionRequest.shared.token).frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if section == "charts" {
                                GalleryChartView().frame(maxWidth: .infinity, alignment: .leading)
                            }
                            ForEach(chosen.entries) { (entry: GalleryEntry) in row(entry) }
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.Space.page)
            .padding(.vertical, Theme.Space.l)
        }
        .appScreen(title: "Gallery", subtitle: "Every moment, haptic and sound", tab: .phone)
        .accessibilityIdentifier("gallery-screen")
        .background(GalleryPopups())
    }

    private var controls: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("Slow motion").textStyle(.label)
                SegmentedPill(items: speeds, title: { (n: Int) -> String in "\(n)x" }, selection: slowBinding,
                              identifier: { (n: Int) -> String in "gallery-slow-\(n)" })
                Text("Reduce Motion").textStyle(.label)
                SegmentedPill(items: ReduceChoice.allCases, title: { (c: ReduceChoice) -> String in c.rawValue }, selection: reduceBinding,
                              identifier: { (c: ReduceChoice) -> String in "gallery-reduce-\(c.rawValue.lowercased())" })
            }
        }
    }

    private var slowBinding: Binding<Int> {
        Binding(get: { slow }, set: { (n: Int) -> Void in
            slow = n
            TestHooks.shared.slow = Double(n)
            TestHooks.shared.applyWindowSpeed()
        })
    }

    private var reduceBinding: Binding<ReduceChoice> {
        Binding(get: { reduce }, set: { (c: ReduceChoice) -> Void in
            reduce = c
            TestHooks.shared.reduceMotion = c.value
        })
    }

    private func row(_ entry: GalleryEntry) -> some View {
        let locked: Bool = entry.changesGame && !store.isShowcaseGame
        return Button { entry.run(store, ent) } label: {
            VStack(spacing: 2) {
                Text(entry.title)
                Text(locked ? "Plays in the showcase game only." : entry.note).textStyle(.caption)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(SecondaryButtonStyle(fullWidth: true))
        .disabled(locked)
        .accessibilityIdentifier(entry.id)
    }
}
