import SwiftUI
import GameCore
import Events
import Businesses
import Simulation

struct MBGameOverStage: View {
    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var centred = false
    @State private var rolling = false

    var body: some View {
        if let e = store.engine {
            let over = e.state.gameOver
            let end: Double = over["nw"].isNull ? e.netWorth.total : over["nw"].double
            let from: Double = e.dayHistory.netWorth.last ?? end
            let frame: CGRect = store.events.heroFrame
            GeometryReader { g in
                let centre = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
                let origin: CGPoint = frame == .zero ? centre : CGPoint(x: frame.midX, y: frame.midY)
                VStack(spacing: MB.Space.xs) {
                    Text("Net worth").mbText(.caption, color: MB.inkSoft)
                    figure(e, end: end, from: from)
                }
                .scaleEffect(centred && !reduceMotion ? MBTextRole.displayFigure.size / MBTextRole.heroFigure.size : 1)
                .position(centred || reduceMotion ? centre : origin)
                .opacity(visible ? 1 : 0)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .task { await run() }
        }
    }

    @ViewBuilder private func figure(_ e: GameEngine, end: Double, from: Double) -> some View {
        if rolling {
            MBRollingFigure(value: end, currency: e.homeCurrency, role: .heroFigure, tint: end < 0 ? MB.loss : nil,
                            start: .value(reduceMotion ? end : from), duration: 1.4, feedback: false)
        } else {
            MBRollingFigure(value: from, currency: e.homeCurrency, role: .heroFigure, tint: from < 0 ? MB.loss : nil, feedback: false)
        }
    }

    private func wait(_ ms: Double) async {
        try? await Task.sleep(for: .milliseconds(ms * TestHooks.shared.slow))
    }

    private func run() async {
        if reduceMotion {
            rolling = true
            withAnimation(MBMotion.fade) { visible = true; centred = true }
            await wait(450)
            guard !Task.isCancelled else { return }
            land()
            await wait(150)
            guard !Task.isCancelled else { return }
            withAnimation(MBMotion.fade) { store.gameOverShown = true }
            return
        }
        await wait(900)
        guard !Task.isCancelled else { return }
        visible = true
        withAnimation(MBMotion.zoom) { centred = true }
        await wait(420)
        guard !Task.isCancelled else { return }
        rolling = true
        await wait(1400)
        guard !Task.isCancelled else { return }
        land()
        await wait(80)
        guard !Task.isCancelled else { return }
        withAnimation(MBMotion.enter) { store.gameOverShown = true }
    }

    private func land() {
        MBHaptics.play(.figureLand)
        MBSound.play(.figureLand)
    }
}

struct GameOverView: View {
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    var engine: GameEngine
    @State private var barGrown: CGFloat = 0
    @State private var crestsLanded = false
    @State private var arrivedFromStage = false

    var body: some View {
        let s = engine.state
        let over = s.gameOver
        let endWeek = over["week"].isNull ? s.week : over["week"].int
        let endWorth: Double = over["nw"].isNull ? engine.netWorth.total : over["nw"].double
        let reason: String = over["reason"].string == "insolvent"
            ? "You owe more than you own and the bank has ended it."
            : "Your account stayed empty for too long. The bank has stopped lending."
        let weeks = max(1, endWeek + 1)
        ZStack(alignment: .top) {
            MBGround()
            if MBEventCatalog.paintingExists("moment.gameover") {
                MBArt(.painting("moment.gameover"))
                    .frame(maxWidth: .infinity)
                    .frame(height: 360, alignment: .top)
                    .clipped()
                    .opacity(0.45)
                    .mask(
                        LinearGradient(
                            stops: [.init(color: .black, location: 0.4), .init(color: .clear, location: 0.7)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    MBStatusPill(text: "Career ended · " + GameCalendar.dateString(week: endWeek), state: .mark)
                    Text("The ledger is closed").mbText(.momentTitle, color: MB.ink)
                    MBRollingFigure(value: endWorth, currency: engine.homeCurrency, role: .displayFigure, tint: endWorth < 0 ? MB.loss : nil,
                                    start: arrivedFromStage ? .value(endWorth) : .zero, duration: 1.4, feedback: false)
                    Text("\(s.player.name)'s net worth at the end").mbText(.caption, color: MB.inkSoft)
                    Text(reason).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, MB.Space.xl)
                runCard(weeks: weeks, endWeek: endWeek, s: s).mbStagger(0)
                companiesCard(s).mbStagger(1)
                totalsCard(s).mbStagger(2)
                trophyStrip(Trophies.entries(s).filter { $0.reachedWeek != nil }).mbStagger(3)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: MB.Space.s) {
                Text("This career starts again from zero.").mbText(.caption, color: MB.inkFaint)
                Button("New career") { Task { await store.quitToMenu() } }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("game-over-start")
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.top, MB.Space.m)
            .padding(.bottom, MB.Space.s)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            arrivedFromStage = store.events.gameOverStarted != nil
            let spoken = MBMoneyFormat.parts(endWorth, currency: engine.homeCurrency, signed: false, short: false).spoken
            AccessibilityNotification.Announcement("Career over. Final net worth \(spoken).").post()
            withAnimation(MBMotion.gauge.delay(reduceMotion ? 0 : 0.3)) { barGrown = 1 }
            withAnimation(MBMotion.reward.delay(reduceMotion ? 0 : 0.5)) { crestsLanded = true }
        }
    }

    private func card<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(title).mbText(.overline, color: MB.inkFaint)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func figureCell(_ label: String, _ value: String, tint: Color = MB.inkBright) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            Text(value).mbText(.cardFigure, color: tint).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func runCard(weeks: Int, endWeek: Int, s: GameState) -> some View {
        card("The run") {
            HStack(alignment: .top, spacing: MB.Space.m) {
                figureCell("Lasted", duration(weeks: weeks))
                figureCell("Ended", GameCalendar.dateString(week: endWeek))
                figureCell("Best net worth", store.short(max(s.stats.peakNetWorth, 0)))
            }
        }
    }

    private func companiesCard(_ s: GameState) -> some View {
        let businesses = s.companies
        let standing = businesses.filter { $0.status.isLive }.count
        let sold = businesses.filter { $0.status == .sold }.count
        let bust = businesses.filter { $0.status == .bust }.count
        return card("Companies") {
            if businesses.isEmpty {
                Text("You never started or bought a company.").mbText(.body, color: MB.inkSoft)
            } else {
                outcomeBar(standing: standing, sold: sold, bust: bust)
                HStack(alignment: .top, spacing: MB.Space.m) {
                    figureCell("Standing", "\(standing)", tint: standing > 0 ? MB.gain : MB.inkBright)
                    figureCell("Sold", "\(sold)")
                    figureCell("Went bust", "\(bust)", tint: bust > 0 ? MB.loss : MB.inkBright)
                }
            }
        }
    }

    private func outcomeBar(standing: Int, sold: Int, bust: Int) -> some View {
        let total = CGFloat(max(1, standing + sold + bust))
        return GeometryReader { g in
            HStack(spacing: MB.Space.xxs) {
                if standing > 0 { Rectangle().fill(MB.gain).frame(width: g.size.width * barGrown * CGFloat(standing) / total) }
                if sold > 0 { Rectangle().fill(MB.inkSoft).frame(width: g.size.width * barGrown * CGFloat(sold) / total) }
                if bust > 0 { Rectangle().fill(MB.loss).frame(width: g.size.width * barGrown * CGFloat(bust) / total) }
            }
            .clipShape(Capsule())
        }
        .frame(height: MB.Stroke.gauge)
        .accessibilityHidden(true)
    }

    private func totalsCard(_ s: GameState) -> some View {
        let trophies = Trophies.entries(s)
        let reached = trophies.filter { $0.reachedWeek != nil }.count
        let rows: [(icon: MBIcon, title: String, value: String)] = [
            (.team, "Wages paid", store.short(s.stats.wagesPaid)),
            (.document, "Tax paid", store.short(s.stats.taxPaid)),
            (.coinIn, "Dividends you received", store.short(s.stats.dividendsReceived)),
            (.bank, "Interest paid", store.short(s.stats.interestPaid)),
            (.trophy, "Trophies", "\(reached) of \(trophies.count)"),
        ]
        return card("Over the whole run") {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { (i: Int, r: (icon: MBIcon, title: String, value: String)) in
                    if i > 0 { MBHairline() }
                    MBRow(title: r.title, leading: { MBIconView(r.icon, size: 20, color: MB.inkSoft) }, trailing: {
                        Text(r.value).mbText(.rowFigure, color: MB.inkBright)
                    })
                }
            }
        }
    }

    @ViewBuilder private func trophyStrip(_ reached: [Trophies.Entry]) -> some View {
        let shown: [Trophies.Entry] = Array(reached.prefix(6))
        if !shown.isEmpty {
            HStack(spacing: MB.Space.s) {
                ForEach(Array(shown.enumerated()), id: \.offset) { (i: Int, t: Trophies.Entry) in
                    MBArt(.cell(sheet: "trophies", cell: ArtLibrary.trophyKey(id: t.id, group: t.group)))
                        .frame(width: 40, height: 40)
                        .clipShape(Circle())
                        .overlay(Circle().strokeBorder(MB.brass, lineWidth: 1.5))
                        .mbCrestPop(fromLeading: true, trigger: crestsLanded)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func duration(weeks: Int) -> String {
        if weeks < 13 { return "\(weeks) week\(weeks == 1 ? "" : "s")" }
        let years = weeks / 52, months = (weeks % 52) * 12 / 52
        var parts: [String] = []
        if years > 0 { parts.append("\(years) year\(years == 1 ? "" : "s")") }
        if months > 0 { parts.append("\(months) month\(months == 1 ? "" : "s")") }
        return parts.joined(separator: " ")
    }
}
