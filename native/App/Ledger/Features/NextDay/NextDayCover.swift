import SwiftUI

struct NextDayCover: View {
    let cover: DayCover
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var progress: Double = 0

    private var showsFilm: Bool { !reduceMotion && NextDayFilmFiles.url(for: cover.season) != nil }
    private var flipped: Bool { progress >= DayCoverTiming.flipAt }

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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Moving to " + cover.toDate)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("next-day-cover")
        .task {
            guard !reduceMotion else { return }
            withAnimation(MBMotion.timed(.linear, DayCoverTiming.minimum)) { progress = 1 }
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

struct NextDayCoverHost: ViewModifier {
    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                ZStack {
                    if let cover = store.dayCover {
                        NextDayCover(cover: cover)
                            .id(cover.started)
                            .transition(.opacity)
                    }
                }
                .animation(MBMotion.timed(.easeOut, reduceMotion ? 0.15 : 0.25), value: store.dayCover)
            }
    }
}
