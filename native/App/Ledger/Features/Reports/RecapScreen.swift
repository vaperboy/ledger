import SwiftUI

struct RecapHost: ViewModifier {
    @Environment(GameStore.self) private var store
    @Environment(AdCoordinator.self) private var ads
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var leaving = false

    private var current: RecapSummary? { store.events.alarmPending ? nil : store.recap }

    func body(content: Content) -> some View {
        content
            .overlay {
                ZStack {
                    if let s = current {
                        MBRecapStage(summary: s, onFinish: { finish() }, onFigureLand: { MBHaptics.play(.figureLand) }, onFlare: flare)
                            .id(s.id)
                            .opacity(leaving ? 0 : 1)
                            .transition(.opacity)
                            .task(id: s.id) {
                                leaving = false
                                MBSound.play(.weekClose)
                            }
                    }
                }
                .animation(MBMotion.timed(.easeOut, reduceMotion ? 0.15 : 0.25), value: current?.id)
                .animation(MBMotion.timed(.easeOut, reduceMotion ? 0.15 : 0.25), value: leaving)
            }
    }

    private func flare() {
        MBHaptics.play(.rewardRise)
        MBSound.play(.reward)
    }

    private func finish() {
        guard !leaving else { return }
        leaving = true
        MBHaptics.play(.close)
        Task { @MainActor in
            await MBMotion.sleep(reduceMotion ? 0.15 : 0.25)
            store.finishRecap(ads: ads)
        }
    }
}
