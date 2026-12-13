#if DEBUG
import SwiftUI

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
            VStack(alignment: .leading, spacing: MB.Space.l) {
                controls
                MBSegmented(selection: $section, items: sections.map { $0.id }, title: { (id: String) -> String in sections.first(where: { $0.id == id })?.title ?? id },
                            label: "Gallery section", identifier: { (id: String) -> String in "gallery-section-\(id)" })
                if store.engine == nil {
                    MBEmptyState.nothingYet(title: "Start or load a game to use the gallery")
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
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.l)
        }
        .accessibilityIdentifier("gallery-screen")
        .mbScreen(title: "Gallery", subtitle: "Every moment, haptic and sound")
        .background(GalleryPopups())
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Slow motion").mbText(.caption)
            MBSegmented(selection: slowBinding, items: speeds, title: { (n: Int) -> String in "\(n)x" }, label: "Slow motion",
                        identifier: { (n: Int) -> String in "gallery-slow-\(n)" })
            Text("Reduce Motion").mbText(.caption)
            MBSegmented(selection: reduceBinding, items: ReduceChoice.allCases, title: { (c: ReduceChoice) -> String in c.rawValue }, label: "Reduce Motion",
                        identifier: { (c: ReduceChoice) -> String in "gallery-reduce-\(c.rawValue.lowercased())" })
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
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
            VStack(spacing: MB.Space.xxs) {
                Text(entry.title)
                Text(locked ? "Plays in the showcase game only." : entry.note).mbText(.caption)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(MBSecondaryButtonStyle(size: .compact))
        .disabled(locked)
        .accessibilityIdentifier(entry.id)
    }
}
#endif
