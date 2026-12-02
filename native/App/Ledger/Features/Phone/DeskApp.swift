import SwiftUI
import GameCore
import Businesses
import Simulation

extension Glyph {
    static let deskNotebook = "M6 4 H17 V20 H6 Z M9 4 V20 M12 8 H15 M12 11 H15"
}

extension GameStore {
    var deskWaitingNow: Bool { engine?.deskWaiting(realDay: GameStore.calendarDay()) ?? false }
}

enum NotebookCover {
    static func title(_ name: String) -> String { name.prefix(1).uppercased() + name.dropFirst() }
}

struct DeskTodaySummary: Equatable, Sendable {
    var kind: String
    var title: String
    var text: String
    var options: [String]
    var picked: Int?
}

struct DeskStorySummary: Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    var dateText: String
    var chosen: String
    var result: String
    var luckLine: String?
}

struct DeskChapterSummary: Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var blurb: String
    var need: Int
    var count: Int
    var finished: Bool
    var fact: String
    var stories: [DeskStorySummary]
}

struct WeeklyResultLine: Equatable, Sendable, Identifiable {
    var id: Int
    var title: String
    var companyName: String
    var change: Double?
    var dateText: String
}

struct WeeklyPlanSummary: Equatable, Sendable {
    var planned: Int
    var toNext: Int?
    var perkText: String
    var openMessageID: Int?
    var results: [WeeklyResultLine]
}

struct DeskSummary: ScreenSummary {
    var isOpen: Bool
    var today: DeskTodaySummary?
    var playingOut: [String]
    var pages: [DeskChapterSummary]
    var covers: [String]
    var storyCount: Int
    var plan: WeeklyPlanSummary?

    static var key: String { "desk.\(GameStore.calendarDay())" }

    init(_ e: GameEngine) {
        isOpen = e.deskOpen
        let t = e.deskToday(realDay: GameStore.calendarDay())
        today = t.map {
            DeskTodaySummary(kind: $0.item.kind, title: $0.item.title, text: $0.text, options: $0.item.options.map(\.label), picked: $0.picked)
        }
        playingOut = e.deskPlayingOut
        let raw = e.deskPages()
        pages = raw.map { p in
            DeskChapterSummary(
                id: p.id, name: p.chapter.name, blurb: p.chapter.blurb, need: p.chapter.need,
                count: min(p.stories.count, p.chapter.need), finished: p.finished, fact: p.chapter.fact,
                stories: p.stories.map { s in
                    DeskStorySummary(
                        id: s.id, title: s.title, dateText: GameCalendar.dateString(week: s.week), chosen: s.chosen, result: s.result,
                        luckLine: s.luck == 0 ? nil : (s.luck > 0 ? "It could have gone either way, and went your way." : "It could have gone either way. This time it did not."))
                })
        }
        covers = e.deskCovers()
        storyCount = raw.reduce(0) { $0 + $1.stories.count }
        if e.weeklyPlanOpen {
            let sum = e.weeklyPlan
            plan = WeeklyPlanSummary(
                planned: sum.planned, toNext: sum.toNext, perkText: sum.perkText, openMessageID: sum.openMessageID,
                results: e.weeklyPlanResults.prefix(4).map { r in
                    WeeklyResultLine(
                        id: r.week, title: WeeklyFocus.option(r.pick)?.title ?? "Plan",
                        companyName: e.state.company(r.companyID)?.name ?? "", change: r.revenueChange,
                        dateText: GameCalendar.dateString(week: r.week))
                })
        } else {
            plan = nil
        }
    }
}

struct DeskApp: View {
    @Environment(GameStore.self) var store
    @AppStorage("desk.cover") private var coverName: String = ""
    @State private var openChapters: Set<String> = []
    @State private var pressed: Int?

    var body: some View {
        let s = store.summary(DeskSummary.key) { DeskSummary($0) }
        MBScroll {
            VStack(spacing: MB.Space.l) {
                if let s {
                    if !s.isOpen {
                        MBEmptyState(drawing: .emptyDesk, title: "The Desk opens after a few weeks of trading. One small question a day, never a rush.", action: nil)
                            .frame(maxWidth: .infinity, minHeight: 360)
                            .padding(.top, MB.Space.xxl)
                            .accessibilityIdentifier("empty-desk")
                    } else {
                        todayCard(s)
                        playingOut(s)
                        WeeklyPlanCard(plan: s.plan, showsHistory: true)
                        notebook(s)
                    }
                }
            }
            .padding(.horizontal, MB.Space.l)
        }
        .mbScreen(title: "Desk", subtitle: PhoneApp.desk.subtitle, accent: PhoneApp.desk.mbAccent, showsBack: true)
        .task {
            if let e = store.engine, e.deskOpen, e.deskToday(realDay: GameStore.calendarDay()) == nil {
                store.act { $0.deskOpenToday(realDay: GameStore.calendarDay()) }
            }
        }
    }

    @ViewBuilder private func todayCard(_ s: DeskSummary) -> some View {
        if let t = s.today {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(t.kind).mbText(.caption)
                Text(t.title).mbText(.cardTitle)
                Text(t.text).mbText(.body)
                mbFold(
                    t.picked != nil,
                    outgoing: WrapRow(spacing: MB.Space.s) {
                        ForEach(Array(t.options.enumerated()), id: \.offset) { i, label in
                            MBChip(title: label, isSelected: pressed == i) { pick(i) }
                                .opacity(pressed == nil || pressed == i ? 1 : 0.3)
                                .animation(MBMotion.fade, value: pressed)
                                .accessibilityIdentifier("desk-choice-\(i)")
                        }
                    },
                    incoming: VStack(alignment: .leading, spacing: MB.Space.xs) {
                        if let p = t.picked, t.options.indices.contains(p) {
                            Text("You chose: \(t.options[p])").mbText(.name)
                        }
                        Text("It plays out over the next few days and the result will be in your Inbox. A new question tomorrow.").mbText(.caption)
                    })
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityIdentifier("desk-today")
        } else {
            MBEmptyState(drawing: .emptyDesk, title: "Nothing on the desk today. Come back tomorrow.", action: nil)
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-desk")
        }
    }

    private func pick(_ index: Int) {
        guard pressed == nil else { return }
        MBHaptics.play(.tick)
        pressed = index
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            let c: DeskStories.Choice? = store.act({ $0.deskChoose(option: index, realDay: GameStore.calendarDay()) }) ?? nil
            pressed = nil
            if let c { store.tell(c.chosen, c.told, tone: "good") }
        }
    }

    @ViewBuilder private func playingOut(_ s: DeskSummary) -> some View {
        if !s.playingOut.isEmpty {
            VStack(spacing: MB.Space.s) {
                ForEach(s.playingOut, id: \.self) { t in
                    MBRow(title: t, subtitle: "You will hear in the morning Inbox.") {
                        Circle().fill(MB.well).overlay { MBIconView(.hourglass, size: MB.Icon.l, color: MB.brass) }
                    } trailing: { EmptyView() }
                    .transition(.mbCard)
                }
            }
            .frame(maxWidth: .infinity)
            .mbCard(lift: .flat)
        }
    }

    private func notebook(_ s: DeskSummary) -> some View {
        let tint = MB.cover(coverName.isEmpty ? (s.covers.last ?? "") : coverName)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                MBIconView(.document, size: MB.Icon.l, color: tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(s.storyCount) \(s.storyCount == 1 ? "story" : "stories") kept").mbText(.name)
                    Text(s.covers.isEmpty ? "Finish a chapter to earn a cover." : "\(s.covers.count) of \(s.pages.count) covers earned").mbText(.caption)
                }
                Spacer(minLength: 0)
            }
            if !s.covers.isEmpty {
                WrapRow(spacing: MB.Space.s) {
                    ForEach(s.covers, id: \.self) { c in
                        let on = coverName == c || (coverName.isEmpty && c == s.covers.last)
                        MBChip(title: NotebookCover.title(c), isSelected: on) {
                            MBHaptics.play(.tick)
                            coverName = c
                        }
                        .accessibilityLabel("Cover \(NotebookCover.title(c))" + (on ? ", chosen" : ""))
                    }
                }
            }
            ForEach(s.pages) { chapter($0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func chapter(_ p: DeskChapterSummary) -> some View {
        let open = openChapters.contains(p.id)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Button {
                MBHaptics.play(.tick)
                withAnimation(MBMotion.enter) {
                    if open { openChapters.remove(p.id) } else { openChapters.insert(p.id) }
                }
            } label: {
                HStack(spacing: MB.Space.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).mbText(.name)
                        Text(p.blurb).mbText(.caption)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        MBRingGauge(value: Double(p.count) / Double(max(1, p.need)), label: p.name, tone: p.finished ? .gain : .brass, size: .s28)
                        Text(p.finished ? "Complete" : "\(p.count) of \(p.need)").mbText(.caption)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? "Hides the stories" : "Shows the stories")
            if open {
                if p.finished {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("What this chapter taught").mbText(.caption)
                        Text(p.fact).mbText(.body)
                    }
                }
                if p.stories.isEmpty {
                    Text("No stories yet. They come one a day, whichever fits your business.").mbText(.caption)
                }
                ForEach(Array(p.stories.enumerated()), id: \.element.id) { i, st in
                    story(st).mbStagger(min(i, 12))
                }
            }
        }
    }

    private func story(_ s: DeskStorySummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(s.title).mbText(.name)
                Spacer(minLength: 6)
                Text(s.dateText).mbText(.caption)
            }
            Text("You: \(s.chosen)").mbText(.caption, color: MB.brass)
            Text(s.result).mbText(.body)
            if let l = s.luckLine { Text(l).mbText(.caption) }
        }
        .padding(.leading, MB.Space.m)
        .overlay(alignment: .leading) { Rectangle().fill(MB.hair).frame(width: 1) }
        .accessibilityElement(children: .combine)
    }
}

struct WeeklyPlanCard: View {
    @Environment(GameStore.self) var store
    var plan: WeeklyPlanSummary?
    var showsHistory = true

    var body: some View {
        if let p = plan {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Weekly plan").mbText(.cardTitle)
                Text("\(p.planned) \(p.planned == 1 ? "week" : "weeks") planned").mbText(.name)
                if let n = p.toNext { Text("\(n) more for the next step").mbText(.caption) }
                let total = p.planned + (p.toNext ?? 0)
                MBTermCapsules(total: total, done: p.planned, unit: "week")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(p.planned) of \(total) weeks planned")
                Text(p.perkText).mbText(.caption)
                if let id = p.openMessageID {
                    Button("Plan this week") { store.openMessage(id) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                } else {
                    Text("A plan for next week comes with the weekly report. Skipping one takes nothing away.").mbText(.caption)
                }
                if showsHistory {
                    ForEach(Array(p.results.enumerated()), id: \.element.id) { i, r in
                        resultRow(r).mbStagger(i)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func resultRow(_ r: WeeklyResultLine) -> some View {
        let takings = r.change.map { c in
            "takings " + (c >= 0 ? "+" : "") + String(Int(saturating: (c * 100).rounded())) + "% on a usual week"
        } ?? "too early to compare"
        return MBRow(title: r.title, subtitle: r.companyName + " \u{00B7} " + takings) {
            MBIconView(.document, size: MB.Icon.l, color: MB.brass)
        } trailing: {
            if let c = r.change {
                MBPill(text: (c >= 0 ? "+" : "") + String(Int(saturating: (c * 100).rounded())) + "%",
                       direction: c > 0.005 ? .up : c < -0.005 ? .down : .flat)
            } else {
                MBPill(text: "too early", direction: .flat)
            }
        }
    }
}
