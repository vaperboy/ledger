#if DEBUG
import SwiftUI

struct EventProbe: View {
    static let isOn = ProcessInfo.processInfo.arguments.contains("-ui-probe")

    @Environment(GameStore.self) private var store
    @ObservedObject var popups: MBPopupHost

    private var state: String {
        let c: MBEventCenter = store.events
        return ["stage=\(c.stage?.id ?? "none")", "moments=\(c.waitingMoments.count)", "alarms=\(c.waitingAlarms.count)",
                "tasks=\(c.openTasks.sorted().joined(separator: "+"))", "holding=\(c.isHolding)", "covered=\(c.coveredByStage)", "start=\(c.startCovers)",
                "popups=\(popups.gathered().count)", "claims=\(popups.claims)", "popupOpen=\(store.popupOpen)", "gate=\(MBInputGate.shared.locked)",
                "sheets=\(MBSheetWatch.shared.open)", "films=\(NextDayFilmPlayer.playing)"].joined(separator: " ")
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { (_: TimelineViewDefaultContext) in
            Color.clear.frame(width: 2, height: 2)
                .accessibilityElement()
                .accessibilityIdentifier("event-probe")
                .accessibilityLabel(state)
        }
        .allowsHitTesting(false)
    }
}
#endif
