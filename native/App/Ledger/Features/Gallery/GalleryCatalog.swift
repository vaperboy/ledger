import SwiftUI
import Observation

struct GalleryEntry: Identifiable {
    let id: String
    let title: String
    let note: String
    let changesGame: Bool
    let run: @MainActor (GameStore, Entitlements) -> Void
}

struct GallerySection: Identifiable {
    let id: String
    let title: String
    let entries: [GalleryEntry]
}

/// The motion sample the gallery last played; `token` changes on every play so the same sample restarts.
@MainActor @Observable
final class GalleryMotionRequest {
    static let shared = GalleryMotionRequest()
    var id: String?
    var token = UUID()

    func play(_ id: String) {
        self.id = id
        token = UUID()
    }
}

/// A 44 pt square that slides right and back with one curve, so each curve can be seen on its own.
private struct GalleryMotionSample: View {
    var curve: Animation
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var moved = false

    var body: some View {
        HStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.gold).frame(width: 44, height: 44)
                .offset(x: moved ? 160 : 0)
            Spacer()
        }
        .task {
            Motion.animate(reduceMotion ? nil : curve) { moved = true }
            await Motion.sleep(0.8)
            Motion.animate(reduceMotion ? nil : curve) { moved = false }
        }
    }
}

/// A figure that counts from 0 to 48,000.
private struct GalleryCountSample: View {
    @State private var value: Double = 0

    var body: some View {
        CountedFigure(value: value, format: { (v: Double) -> String in Int(v.rounded()).formatted() }, tint: Theme.gold, duration: 0.9)
            .font(.system(size: 28, weight: .semibold))
            .task { value = 48_000 }
    }
}

/// The view a motion entry shows while it plays.
struct GalleryMotionView: View {
    var id: String

    var body: some View {
        switch id {
        case "gallery-motion-confetti": ConfettiBurst().frame(width: 340, height: 300)
        case "gallery-motion-move": GalleryMotionSample(curve: Motion.moveAnimation)
        case "gallery-motion-quick": GalleryMotionSample(curve: Motion.quickAnimation)
        case "gallery-motion-reveal": GalleryMotionSample(curve: Motion.revealAnimation)
        case "gallery-motion-size": GalleryMotionSample(curve: Motion.sizeAnimation)
        case "gallery-motion-count": GalleryCountSample()
        default: EmptyView()
        }
    }
}

@MainActor
enum GalleryCatalog {
    private static func popup(_ id: String, _ title: String, _ note: String) -> GalleryEntry {
        GalleryEntry(id: id, title: title, note: note, changesGame: false, run: { _, _ in GalleryPopupRequest.shared.id = id })
    }

    private static func haptic(_ name: String, _ title: String, _ play: @escaping @MainActor () -> Void) -> GalleryEntry {
        GalleryEntry(id: "gallery-haptic-\(name)", title: title, note: "Haptics.\(name)()", changesGame: false, run: { _, _ in play() })
    }

    private static func sound(_ name: String, _ cue: SoundCue) -> GalleryEntry {
        GalleryEntry(id: "gallery-sound-\(name)", title: name, note: "Plays even with sounds off.", changesGame: false, run: { _, _ in SoundCues.preview(cue) })
    }

    private static func motion(_ name: String, _ title: String, _ note: String) -> GalleryEntry {
        let id: String = "gallery-motion-\(name)"
        return GalleryEntry(id: id, title: title, note: note, changesGame: false, run: { _, _ in GalleryMotionRequest.shared.play(id) })
    }

    private static func screen(_ route: String) -> GalleryEntry {
        GalleryEntry(id: "gallery-open-" + route.replacingOccurrences(of: ":", with: "-"), title: route, note: "Opens this screen.", changesGame: false,
                     run: { s, ent in _ = TestHookRunner.open(route, store: s, ent: ent) })
    }

    private static func eventTitle(_ raw: String) -> String {
        let text: String = raw.replacingOccurrences(of: ".", with: " ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// Each stage that adds a moment, haptic or sound adds its entry here, so the gallery always plays everything.
    static var sections: [GallerySection] {
        [
            GallerySection(id: "popups", title: "Popups", entries: [
                popup("gallery-compact-buy", "Compact: buy", "A confirm for a purchase."),
                popup("gallery-compact-hold", "Compact: let go", "A confirm for a loss."),
                popup("gallery-medium", "Medium: supplier", "A choice with three options."),
                popup("gallery-detail", "Detail: acquisition", "A sheet of figures."),
            ]),
            GallerySection(id: "events", title: "Moments", entries: TestEvent.allCases.map { (event: TestEvent) -> GalleryEntry in
                GalleryEntry(id: "gallery-event-\(event.rawValue)", title: eventTitle(event.rawValue), note: event.rawValue, changesGame: event.changesGame,
                             run: { s, _ in _ = TestHookRunner.fire(event, store: s) })
            }),
            GallerySection(id: "haptics", title: "Haptics", entries: [
                haptic("nextDay", "Next day") { Haptics.nextDay() },
                haptic("countDone", "Count done") { Haptics.countDone() },
                haptic("goalDone", "Goal done") { Haptics.goalDone() },
                haptic("option", "Option") { Haptics.option() },
                haptic("cashWarning", "Cash warning") { Haptics.cashWarning() },
                haptic("tap", "Tap") { Haptics.tap() },
                haptic("choose", "Choose") { Haptics.choose() },
                haptic("success", "Success") { Haptics.success() },
                haptic("warning", "Warning") { Haptics.warning() },
                haptic("failure", "Failure") { Haptics.failure() },
            ]),
            GallerySection(id: "sounds", title: "Sounds", entries: [
                sound("dayClose", .dayClose), sound("weekReport", .weekReport), sound("goal", .goal), sound("paymentOut", .paymentOut),
                sound("record", .record), sound("unlock", .unlock), sound("warning", .warning),
            ]),
            GallerySection(id: "motion", title: "Motion", entries: [
                motion("confetti", "Confetti burst", "The burst trophies and rewards use."),
                motion("move", "Move spring", "Motion.moveAnimation"),
                motion("quick", "Quick ease", "Motion.quickAnimation"),
                motion("reveal", "Reveal", "Motion.revealAnimation"),
                motion("size", "Size spring", "Motion.sizeAnimation"),
                motion("count", "Counted figure", "0 to 48,000 over 0.9 s."),
            ]),
            GallerySection(id: "screens", title: "Screens", entries: [
                "home", "phone", "app:bank", "app:market", "app:auctions", "world:election", "world:president", "world:donate", "world:record",
                "company:cafe", "company:cafe:customers", "company:cardealer:salesMarket", "entity:0:boardroom", "paywall", "gameOver",
            ].map { (route: String) -> GalleryEntry in screen(route) }),
        ]
    }
}
