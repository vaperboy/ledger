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
            ring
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

    private static let oldFaded: Double = 0.35
    private static let oldLift: CGFloat = 96

    private var date: some View {
        ZStack {
            stamp(cover.fromWeekday, cover.fromDate)
                .opacity(flipped ? Self.oldFaded : 1)
                .offset(y: flipped ? -Self.oldLift : 0)
                .animation(MBMotion.fade, value: flipped)
            stamp(cover.toWeekday, cover.toDate)
                .opacity(flipped ? 1 : 0).offset(y: flipped ? 0 : MB.Space.xxl)
                .animation(reduceMotion ? MBMotion.fade : MBMotion.roll.delay(MBMotion.quick), value: flipped)
        }
    }

    private func stamp(_ weekday: String, _ date: String) -> some View {
        VStack(spacing: MB.Space.xxs) {
            Text(weekday).mbText(.name, color: MB.inkBright)
            Text(date).mbText(.displayFigure, color: MB.inkBright).lineLimit(1).minimumScaleFactor(0.5)
        }
        .padding(.horizontal, MB.Space.page)
    }

    private var ring: some View {
        VStack(spacing: MB.Space.xs) {
            Spacer()
            ZStack {
                MBRingGauge(value: Double(cover.weekDay) / 7, label: "Day \(cover.weekDay) of 7", tone: .brass, size: .s64, style: .segments(7))
                MBIconView(.play, size: MB.Icon.l, color: MB.brass)
            }
            Text("Day \(cover.weekDay) of 7").mbText(.micro, color: MB.inkBright)
        }
        .padding(.bottom, MB.Space.xl)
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
