import SwiftUI
import GameCore
import Simulation

struct GovNewsSummary: ScreenSummary {
    struct Line: Equatable, Sendable, Identifiable {
        var id: Int
        var text: String
        var tone: String
        var toneWord: String
        var date: String
    }

    var lines: [Line]
    var saveID: String

    static func make(_ read: WorldRead?, saveID: String) -> GovNewsSummary {
        let items: [GovNews] = read.map { (r: WorldRead) -> [GovNews] in Array(r.gov.news.prefix(40)) } ?? []
        let lines: [Line] = items.map { (n: GovNews) -> Line in
            Line(id: n.id, text: n.text, tone: n.tone, toneWord: toneWord(n.tone), date: GameCalendar.dateString(week: n.week))
        }
        return GovNewsSummary(lines: lines, saveID: saveID)
    }

    static func toneWord(_ tone: String) -> String { tone == "good" ? "Good news" : tone == "bad" ? "Warning" : "Notice" }
}

struct GovernmentNewsSection: View {
    var engine: GameEngine
    @Environment(GameStore.self) var store
    @State private var summary: GovNewsSummary?
    @State private var seenBefore: Int

    init(engine: GameEngine) {
        self.engine = engine
        _seenBefore = State(initialValue: UserDefaults.standard.integer(forKey: "news.govSeen." + GameStore.saveID(engine.state)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if let summary {
                if let lead = summary.lines.first {
                    Text("Source: the government. Rates, inflation, elections, terms of office and the courts, as it announces them.")
                        .mbText(.caption, color: MB.inkFaint)
                        .fixedSize(horizontal: false, vertical: true)
                    leadStory(lead, order: 0)
                    ForEach(Array(summary.lines.dropFirst().enumerated()), id: \.element.id) { (pair: (offset: Int, element: GovNewsSummary.Line)) in
                        item(pair.element, order: pair.offset + 1)
                    }
                } else {
                    MBEmptyState.nothingYet(title: "No announcements yet.")
                }
                if AdminAccess.isAdmin {
                    Button { store.openApp(.admin, request: .world(.overview)) } label: {
                        MBRow(title: "Open World in Admin", chevron: true)
                    }
                    .buttonStyle(MBRowButtonStyle())
                }
            }
        }
        .accessibilityIdentifier("news-government")
        .task(id: store.cachedWorldRead?.gov.news.first?.id) {
            summary = GovNewsSummary.make(store.cachedWorldRead, saveID: GameStore.saveID(engine.state))
        }
        .onAppear { markSeen() }
        .onChange(of: summary) { markSeen() }
    }

    private func markSeen() {
        guard let newest = summary?.lines.map({ (l: GovNewsSummary.Line) -> Int in l.id }).max() else { return }
        UserDefaults.standard.set(newest, forKey: "news.govSeen." + GameStore.saveID(engine.state))
    }

    private func toneColor(_ tone: String) -> Color { tone == "good" ? MB.gain : tone == "bad" ? MB.loss : MB.inkFaint }

    @ViewBuilder private func staggered<V: View>(_ view: V, id: Int, order: Int) -> some View {
        if id > seenBefore { view.mbStagger(order) } else { view }
    }

    private func leadStory(_ n: GovNewsSummary.Line, order: Int) -> some View {
        staggered(
            VStack(alignment: .leading, spacing: MB.Space.m) {
                MBStatusPill(text: n.toneWord + " \u{00B7} " + n.date, state: .mark)
                Text(n.text).mbText(.momentTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .overlay(alignment: .topTrailing) {
                MBIconView(.dome, size: 120, color: MB.brass.opacity(0.08))
                    .padding(MB.Space.m)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine),
            id: n.id, order: order)
    }

    private func item(_ n: GovNewsSummary.Line, order: Int) -> some View {
        staggered(
            HStack(alignment: .top, spacing: MB.Space.m) {
                Text(n.date).mbText(.micro, color: MB.inkFaint).frame(width: 74, alignment: .leading)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(n.text).mbText(.bodyStrong, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    if n.tone != "n" { Text(n.toneWord).mbText(.caption, color: toneColor(n.tone)) }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, MB.Space.s)
            .accessibilityElement(children: .combine),
            id: n.id, order: order)
    }
}
