import SwiftUI

struct NextDayCover: View {
    let cover: DayCover
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var progress: Double = 0
    @State private var flipped = false
    @State private var arrived = false

    private var showsFilm: Bool { !reduceMotion && NextDayFilmFiles.url(for: cover.season) != nil }

    var body: some View {
        ZStack {
            MB.groundDeep.ignoresSafeArea()
            if showsFilm {
                NextDayFilm(season: cover.season).ignoresSafeArea()
                MB.scrimNight.ignoresSafeArea()
            } else {
                MBSkySweep(progress: reduceMotion ? 1 : progress)
            }
            date
        }
        .opacity(arrived ? 1 : 0)
        .onAppear { withAnimation(MBMotion.reveal) { arrived = true } }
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
            Text(cover.fromDate).opacity(flipped ? 0 : 1).offset(y: flipped ? -MB.Space.xxl : 0)
                .animation(MBMotion.fade, value: flipped)
            Text(cover.toDate).opacity(flipped ? 1 : 0).offset(y: flipped ? 0 : MB.Space.xxl)
                .animation(reduceMotion ? MBMotion.fade : MBMotion.roll.delay(MBMotion.quick), value: flipped)
        }
        .mbText(.displayFigure, color: MB.inkBright)
    }
}

struct NextDayCoverHost: ViewModifier {
    @Environment(GameStore.self) private var store

    func body(content: Content) -> some View {
        content
            .overlay {
                ZStack {
                    if let cover = store.dayCover {
                        NextDayCover(cover: cover)
                            .id(cover.started)
                            .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(MBMotion.reveal.delay(MBMotion.short))))
                    }
                }
                .animation(MBMotion.reveal, value: store.dayCover?.started)
            }
    }
}
