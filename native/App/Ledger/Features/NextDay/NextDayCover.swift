import SwiftUI

struct NextDayCover: View {
    let cover: DayCover
    let running: Bool
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var progress: Double = 0
    @State private var flipped = false

    private var showsFilm: Bool { !reduceMotion && NextDayFilmFiles.url(for: cover.season) != nil }

    var body: some View {
        ZStack {
            MB.groundDeep.ignoresSafeArea()
            if showsFilm {
                NextDayFilm(season: cover.season, running: running).ignoresSafeArea()
                MB.scrimNight.ignoresSafeArea()
            } else {
                MBSkySweep(progress: reduceMotion ? 1 : progress)
            }
            date
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Moving to " + cover.toDate)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("next-day-cover")
        .task {
            if !reduceMotion {
                withAnimation(MBMotion.clock(DayCoverTiming.minimum)) { progress = 1 }
            }
            await MBMotion.sleep(DayCoverTiming.flip(reduceMotion: reduceMotion))
            guard !Task.isCancelled else { return }
            flipped = true
        }
    }

    private var date: some View {
        ZStack {
            Text(cover.fromDate).opacity(flipped ? 0 : 1).offset(y: flipped ? -MB.Space.l : 0)
            Text(cover.toDate).opacity(flipped ? 1 : 0).offset(y: flipped ? 0 : MB.Space.l)
        }
        .mbText(.displayFigure, color: MB.inkBright)
        .animation(reduceMotion ? MBMotion.fade : MBMotion.resolved(.roll), value: flipped)
    }
}

struct DayCoverStage: Equatable {
    private(set) var shown: DayCover?
    private(set) var running: Bool = false

    mutating func follow(_ cover: DayCover?) {
        if let cover { shown = cover }
        running = cover != nil
    }

    mutating func clear() {
        if !running { shown = nil }
    }
}

struct NextDayCoverHost: ViewModifier {
    @Environment(GameStore.self) private var store
    @State private var stage = DayCoverStage()
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if let cover = stage.shown {
                    NextDayCover(cover: cover, running: stage.running)
                        .id(cover.started)
                        .opacity(visible ? 1 : 0)
                        .allowsHitTesting(stage.running)
                        .accessibilityHidden(true, isEnabled: !stage.running)
                        .transition(.identity)
                }
            }
            .task(id: store.dayCover) { await follow(store.dayCover) }
    }

    private func follow(_ cover: DayCover?) async {
        stage.follow(cover)
        if cover != nil { await MBMotion.sleep(0.01) }
        withAnimation(MBMotion.reveal) { visible = cover != nil }
        guard cover == nil else { return }
        await MBMotion.sleep(DayCoverTiming.leave)
        guard !Task.isCancelled else { return }
        stage.clear()
    }
}
