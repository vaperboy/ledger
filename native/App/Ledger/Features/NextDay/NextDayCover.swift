import SwiftUI

struct NextDayCover: View {
    let cover: DayCover
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var filmShown = false
    @State private var filmLate = false
    @State private var flipped = false
    @State private var arrived = false

    private var showsFilm: Bool { !reduceMotion && NextDayFilmFiles.url(for: cover.season) != nil }

    private var showsSky: Bool { !reduceMotion && (!showsFilm || (filmLate && !filmShown)) }

    static let filmPatience: Double = 0.35

    var body: some View {
        ZStack {
            MB.groundDeep.ignoresSafeArea()
            if reduceMotion { MBSkySweep(progress: 1) }
            if showsSky { sky }
            if showsFilm {
                NextDayFilm(season: cover.season) { filmShown = true }.ignoresSafeArea()
                MB.scrimNight.ignoresSafeArea()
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
            await MBMotion.sleep(Self.filmPatience)
            guard !Task.isCancelled else { return }
            filmLate = true
        }
        .task {
            await MBMotion.sleep(DayCoverTiming.flip(reduceMotion: reduceMotion))
            guard !Task.isCancelled else { return }
            flipped = true
        }
    }

    private var sky: some View {
        TimelineView(.animation) { (now: TimelineViewDefaultContext) in
            MBSkySweep(progress: NextDayFilmPlan.sky(at: now.date.timeIntervalSince(cover.started)))
        }
        .ignoresSafeArea()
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
