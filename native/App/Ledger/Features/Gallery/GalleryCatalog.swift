import SwiftUI
import UIKit
import Observation
import GameCore
import Simulation
import OnlineLogic

struct GalleryEntry: Identifiable {
    let id: String
    let title: String
    let note: String
    let changesGame: Bool
    let run: @MainActor (GameStore, Entitlements) -> Void

    func withID(_ newID: String) -> GalleryEntry { GalleryEntry(id: newID, title: title, note: note, changesGame: changesGame, run: run) }

    func retitled(_ newTitle: String) -> GalleryEntry { GalleryEntry(id: id, title: newTitle, note: note, changesGame: changesGame, run: run) }
}

private struct GalleryFounderHost: View {
    @State private var stage: MBFounderCard.Stage = .blank
    private let stages: [MBFounderCard.Stage] = [.blank, .filling, .signed, .stamped, .live]

    private func name(_ s: MBFounderCard.Stage) -> String {
        switch s {
        case .blank: return "Blank"
        case .filling: return "Filling"
        case .signed: return "Signed"
        case .stamped: return "Stamped"
        case .live: return "Live"
        }
    }

    var body: some View {
        VStack(spacing: MB.Space.l) {
            MBFounderCard(summary: MBFounderCard.Summary(name: "Alex Hughes", look: nil, flag: "GB", country: "United Kingdom", tradeLine: "Cafe owner",
                                                         founderSince: "Week 1", netWorth: 16_300_000, currencyCode: "GBP", level: 25, trophies: []),
                          stage: stage)
            MBSegmented(selection: $stage, items: stages, title: { (s: MBFounderCard.Stage) -> String in name(s) }, style: .tabs, label: "Stage")
        }
        .padding(MB.Space.page)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MB.ground.ignoresSafeArea())
    }
}

struct GallerySection: Identifiable {
    let id: String
    let title: String
    let entries: [GalleryEntry]
    var page: GalleryPage? = nil
}

@MainActor @Observable
final class GalleryMotionRequest {
    static let shared = GalleryMotionRequest()
    var id: String?
    var token = UUID()

    func play(_ id: String) {
        self.id = id
        token = UUID()
    }
}

@MainActor @Observable
final class GalleryChartState {
    static let shared = GalleryChartState()

    enum Kind { case glow, gauge, thin, slots }

    var kind: Kind?
    var token = UUID()
    var points: [Double] = MBSample.chart
    var range: MBGlowChart.Range = .month
    var gauge: Double = 0.2
    var thin: Double = 0.5
    var slots: [Double?] = [1200, nil, 800, -400, nil]

    func show(_ next: Kind) {
        kind = next
        token = UUID()
    }
}

struct GalleryChartView: View {
    private let state = GalleryChartState.shared

    var body: some View {
        switch state.kind {
        case .glow:
            MBGlowChart(points: state.points, range: state.range, labels: ["1", "10", "20", "Today"],
                        valueLabels: ["16.31M", "16.30M", "16.29M", "16.28M"])
                .id(state.token)
                .frame(height: 140)
        case .gauge:
            MBRingGauge(value: state.gauge, label: "Progress", tone: .brass, size: .s64, centre: "\(Int((state.gauge * 100).rounded()))")
                .id(state.token)
        case .thin:
            MBRingGauge(value: state.thin, label: "Time left", tone: .brass, size: .s64, style: .thinning,
                        centre: "\(Int((state.thin * 100).rounded()))")
                .id(state.token)
        case .slots:
            MBBarSlots(values: state.slots, labels: ["M", "T", "W", "T", "F"], currentIndex: 2, spoken: "This week")
                .id(state.token)
        case nil:
            EmptyView()
        }
    }
}

private struct GalleryLoop<Content: View>: View {
    var interval: Double
    @ViewBuilder var content: (Bool) -> Content
    @State private var on = false

    var body: some View {
        content(on)
            .task {
                while !Task.isCancelled {
                    await MBMotion.sleep(interval)
                    on.toggle()
                }
            }
    }
}

private struct GalleryWaveLine: Shape {
    func path(in rect: CGRect) -> Path {
        var line = Path()
        line.move(to: CGPoint(x: 0, y: rect.midY))
        line.addCurve(to: CGPoint(x: rect.maxX, y: rect.midY), control1: CGPoint(x: rect.width * 0.3, y: rect.minY), control2: CGPoint(x: rect.width * 0.6, y: rect.maxY))
        return line.strokedPath(StrokeStyle(lineWidth: 3, lineCap: .round))
    }
}

private struct GalleryRollingSample: View {
    @State private var high = false

    var body: some View {
        MBRollingFigure(value: high ? 48_000 : 12_300, format: { (v: Double) -> String in Int(v.rounded()).formatted() }, tint: MB.ink,
                        delta: true, feedback: true)
            .mbText(.bigFigure)
            .padding(.top, MB.Space.l)
            .task {
                while !Task.isCancelled {
                    await MBMotion.sleep(1.5)
                    high.toggle()
                }
            }
    }
}

private struct GalleryEdgeSample: View {
    @State private var color: Color?

    var body: some View {
        RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(Color.clear).frame(height: 56)
            .mbEdgeFlash(color, radius: MB.Radius.control)
            .task {
                await MBMotion.sleep(0.3)
                color = MB.gain
                await MBMotion.sleep(1.4)
                color = MB.loss
            }
    }
}

private struct GalleryShakeSample: View {
    @State private var count = 0

    var body: some View {
        Text(verbatim: "Not enough cash").mbText(.body, color: MB.loss).mbShake(count)
            .task {
                await MBMotion.sleep(0.3)
                count += 1
                await MBMotion.sleep(1.2)
                count += 1
            }
    }
}

private struct GalleryTabPillSample: View {
    @State private var selection = 0

    var body: some View {
        MBSegmented(selection: $selection, items: [0, 1, 2], title: { (i: Int) -> String in ["Day", "Week", "Year"][i] }, style: .tabs, label: "Range")
            .task {
                while !Task.isCancelled {
                    await MBMotion.sleep(1.5)
                    selection = (selection + 1) % 3
                }
            }
    }
}

private struct GalleryGridSample: View {
    var inserts: Bool
    @State private var items: [MBGridItem] = (0..<6).map { MBGridItem(id: "g\($0)", span: .half, kind: .half, priority: $0) }

    var body: some View {
        MBCardGrid(items: items) { (item: MBGridItem) in
            Text(verbatim: item.id).mbText(.caption)
                .frame(maxWidth: .infinity, maxHeight: item.kind == .fit ? 72 : .infinity)
                .mbCard(lift: .flat)
        }
        .task {
            await MBMotion.sleep(0.4)
            withAnimation(MBMotion.enter) {
                if inserts {
                    items.insert(MBGridItem(id: "new", span: .full, kind: .fit, priority: 0), at: 1)
                } else {
                    var next = items
                    var third = next.remove(at: 2)
                    third.span = .full
                    third.kind = .wide
                    next.insert(third, at: 0)
                    items = next
                }
            }
        }
    }
}

private struct GalleryPortraitSample: View {
    @State private var value = 0.6

    var body: some View {
        MBPortrait(face: nil, mood: nil, size: .m, label: "Sample", ring: .thinning(value))
            .task {
                await MBMotion.sleep(0.8)
                withAnimation(MBMotion.gauge) { value = 0.2 }
            }
    }
}

private struct GalleryStatesSample: View {
    var body: some View {
        VStack(spacing: MB.Space.l) {
            MBEmptyState.nothingYet(title: "Nothing here yet.", actionTitle: "Add one", action: {})
            MBSkeletonCard(kind: .half)
            MBLockedCard(title: "Startups", requirement: "Unlocks at level 12", progress: 0.75, progressText: "Level 9 of 12")
        }
    }
}

struct GalleryMotionView: View {
    var id: String

    var body: some View {
        switch id {
        case "gallery-motion-press":
            Button("Press and hold") {}.buttonStyle(MBPrimaryButtonStyle(size: .regular))
        case "gallery-motion-pressLit":
            MBRoundButton(icon: .plus, label: "Add", lit: true) {}
        case "gallery-motion-rowStagger":
            VStack(spacing: MB.Space.snug) {
                ForEach(0..<8, id: \.self) { (i: Int) in
                    RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous).fill(MB.hair).frame(height: 28).mbStagger(i)
                }
            }
        case "gallery-motion-cardIn":
            GalleryLoop(interval: 1.4) { (on: Bool) in
                ZStack {
                    if on {
                        RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).fill(MB.hair).frame(height: 64).transition(.mbCard)
                    }
                }
                .frame(height: 64)
                .animation(MBMotion.enter, value: on)
            }
        case "gallery-motion-fold":
            GalleryLoop(interval: 1.4) { (on: Bool) in
                mbFold(on, outgoing: Text(verbatim: "Collapsed").mbText(.cardTitle), incoming: Text(verbatim: "Expanded with its detail").mbText(.cardTitle))
            }
        case "gallery-motion-gaugeSettle":
            GalleryLoop(interval: 1.4) { (on: Bool) in
                HStack {
                    Capsule().fill(MB.brass).frame(width: on ? 280 : 60, height: 10).mbGaugeSettle(on ? 280 : 60)
                    Spacer(minLength: 0)
                }
            }
        case "gallery-motion-drawOn":
            GalleryWaveLine().mbDrawOn().foregroundStyle(MB.brass).frame(height: 60)
        case "gallery-motion-sealLand":
            GalleryTriggered { (on: Bool) in Circle().fill(MB.brass).frame(width: 56, height: 56).mbSealLand(on) }
        case "gallery-motion-crestPop":
            GalleryTriggered { (on: Bool) in Circle().fill(MB.brassHi).frame(width: 44, height: 44).mbCrestPop(fromLeading: true, trigger: on) }
        case "gallery-motion-edgeFlash": GalleryEdgeSample()
        case "gallery-motion-shake": GalleryShakeSample()
        case "gallery-motion-rollingFigure": GalleryRollingSample()
        case "gallery-motion-tabPill": GalleryTabPillSample()
        case "gallery-grid-reorder": GalleryGridSample(inserts: false)
        case "gallery-grid-insert": GalleryGridSample(inserts: true)
        case "gallery-portrait": GalleryPortraitSample()
        case "gallery-states": GalleryStatesSample()
        default: EmptyView()
        }
    }
}

private struct GalleryTriggered<Content: View>: View {
    @ViewBuilder var content: (Bool) -> Content
    @State private var on = false

    var body: some View {
        content(on).task {
            await MBMotion.sleep(0.3)
            on = true
        }
    }
}

@MainActor
enum GalleryCatalog {
    private static func popup(_ id: String, _ title: String, _ note: String) -> GalleryEntry {
        GalleryEntry(id: id, title: title, note: note, changesGame: false, run: { _, _ in GalleryPopupRequest.shared.id = id })
    }

    private static func motion(_ name: String, _ title: String, _ note: String) -> GalleryEntry {
        let id: String = "gallery-motion-\(name)"
        return GalleryEntry(id: id, title: title, note: note, changesGame: false, run: { _, _ in GalleryMotionRequest.shared.play(id) })
    }

    private static func chart(_ name: String, _ title: String, _ note: String, _ run: @escaping @MainActor (GalleryChartState) -> Void) -> GalleryEntry {
        GalleryEntry(id: "gallery-chart-\(name)", title: title, note: note, changesGame: false, run: { _, _ in run(GalleryChartState.shared) })
    }

    private static func grid(_ id: String, _ title: String, _ note: String) -> GalleryEntry {
        GalleryEntry(id: id, title: title, note: note, changesGame: false, run: { _, _ in GalleryMotionRequest.shared.play(id) })
    }

    private static func chat(_ id: String, _ title: String, _ note: String, _ talk: MBTalk) -> GalleryEntry {
        GalleryEntry(id: id, title: title, note: note, changesGame: false, run: { s, ent in GalleryChatPresenter.present(talk, store: s, ent: ent) })
    }

    private static func eventRow(_ sample: MBEventSample) -> GalleryEntry {
        let level: String
        switch MBEventCatalog.spec(sample.row).level {
        case .toast: level = "Toast"
        case .card: level = "Card"
        case .moment: level = "Moment"
        case .alarm: level = "Alarm"
        }
        let name: String = sample.name
        return GalleryEntry(id: "gallery-ev-\(name)", title: "\(level) · \(name)", note: "Plays the event row.", changesGame: false,
                            run: { s, _ in _ = EventGallery.fire("ev." + name, store: s) })
    }

    private static var eventRows: [GalleryEntry] {
        EventGallery.samples.map { eventRow($0) } + [
            GalleryEntry(id: "gallery-ev-gameOver", title: "Alarm · gameOver", note: "Plays the game over power-down.", changesGame: false,
                         run: { s, _ in _ = EventGallery.fire("ev.gameOver", store: s) }),
            GalleryEntry(id: "gallery-ev-dayAlarm", title: "Alarm · dayAlarm", note: "Plays a day that ends in a failure warning.", changesGame: true,
                         run: { s, _ in _ = EventGallery.fire("ev.dayAlarm", store: s) }),
            GalleryEntry(id: "gallery-ev-saveError", title: "Sheet · saveError", note: "Shows the save error.", changesGame: false,
                         run: { s, _ in _ = EventGallery.fire("ev.saveError", store: s) }),
            GalleryEntry(id: "gallery-decision-misconduct", title: "Card · misconduct", note: "A decision with three answers.", changesGame: false,
                         run: { s, ent in EventGallery.presentDecision(EventGallery.misconductSummary(store: s), store: s, ent: ent) }),
            GalleryEntry(id: "gallery-decision-breakdown", title: "Card · breakdown", note: "A decision about a broken van.", changesGame: false,
                         run: { s, ent in EventGallery.presentDecision(EventGallery.breakdownSummary(store: s), store: s, ent: ent) }),
        ]
    }

    private static func decisionCard(_ id: String, _ title: String, _ note: String, _ state: DecisionCardState) -> GalleryEntry {
        GalleryEntry(id: id, title: title, note: note, changesGame: false, run: { s, ent in
            GalleryViewPresenter.present(GalleryDecisionHost(state: state), store: s, ent: ent)
        })
    }

    private static func skinReveal(_ id: String, _ title: String, _ skin: String) -> GalleryEntry {
        GalleryEntry(id: id, title: title, note: "A chest reveal of this skin.", changesGame: false, run: { s, ent in
            guard let c = GoldCosmetics.cosmetic(skin) else { return }
            let entry = HaulEntry(id: "c|" + skin, kind: .cosmetic, title: c.item.title, rarity: c.rarity, detail: c.kindLabel, cosmetic: c)
            GalleryViewPresenter.present(LootFlipCard(entry: entry, faceUp: true, width: 220), store: s, ent: ent)
        })
    }

    private static func screen(_ route: String) -> GalleryEntry {
        GalleryEntry(id: "gallery-open-" + route.replacingOccurrences(of: ":", with: "-"), title: route, note: "Opens this screen.", changesGame: false,
                     run: { s, ent in _ = TestHookRunner.open(route, store: s, ent: ent) })
    }

    private static func eventTitle(_ raw: String) -> String {
        let text: String = raw.replacingOccurrences(of: ".", with: " ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    static var sections: [GallerySection] {
        [
            GallerySection(id: "popups", title: "Popups", entries: [
                popup("gallery-sheet-fit", "Sheet: fit", "A sheet as tall as its content."),
                popup("gallery-sheet-full", "Sheet: full", "A sheet at full height."),
                popup("gallery-confirm-spend", "Confirm: spend", "A purchase confirm with an amount."),
                popup("gallery-confirm-hold", "Confirm: hold", "A destructive confirm that is held."),
                popup("gallery-queue", "Queue", "A report and a celebration posted together; only the report shows."),
                popup("gallery-frame-meter", UserDefaults.standard.bool(forKey: "ledger.frameMeter") ? "Frame meter: On" : "Frame meter: Off", "Shows frame rate and dropped frames from the next screen change."),
            ]),
            GallerySection(id: "events", title: "Moments", entries: TestEvent.allCases.map { (event: TestEvent) -> GalleryEntry in
                GalleryEntry(id: "gallery-event-\(event.rawValue)", title: eventTitle(event.rawValue), note: event.rawValue, changesGame: event.changesGame,
                             run: { s, _ in _ = TestHookRunner.fire(event, store: s) })
            }),
            GallerySection(id: "morning", title: "Morning card", entries: [
                GalleryEntry(id: "gallery-morning-full", title: "Morning card", note: "Four tiles and three lines.", changesGame: false,
                             run: { s, ent in GalleryMorningPresenter.present(GalleryMorningPresenter.full, store: s, ent: ent) }),
                GalleryEntry(id: "gallery-morning-quiet", title: "Morning card: quiet day", note: "Two tiles, no lines.", changesGame: false,
                             run: { s, ent in GalleryMorningPresenter.present(GalleryMorningPresenter.quiet, store: s, ent: ent) }),
            ]),
            GallerySection(id: "recap", title: "Recap", entries: [
                GalleryEntry(id: "gallery-recap-replay", title: "Week recap", note: "The last closed week, replayed.", changesGame: false,
                             run: { s, _ in
                                 guard let id = s.engine?.reports(.week).last?.id else { return }
                                 s.replayRecap(kind: .week, reportID: id)
                             }),
            ]),
            GallerySection(id: "haptics", title: "Haptics", entries: [], page: .haptics),
            GallerySection(id: "sounds", title: "Sounds", entries: [], page: .sounds),
            GallerySection(id: "motion", title: "Motion", entries: [
                motion("press", "Press", "The press scale and release."),
                motion("pressLit", "Press, lit", "The lit round button pressed."),
                motion("rowStagger", "Row stagger", "Eight rows staggering in."),
                motion("cardIn", "Card in and out", "A card inserted and removed."),
                GalleryEntry(id: "gallery-motion-sheetIn", title: "Sheet in", note: "Opens the fit sheet.", changesGame: false,
                             run: { _, _ in GalleryPopupRequest.shared.id = "gallery-sheet-fit" }),
                motion("fold", "Fold", "One block folding into another."),
                motion("gaugeSettle", "Gauge settle", "A gauge settling on a new value."),
                motion("drawOn", "Draw on", "A line drawing itself."),
                motion("sealLand", "Seal land", "A seal landing."),
                motion("crestPop", "Crest pop", "A crest popping in."),
                motion("edgeFlash", "Edge flash", "A gain, then a loss."),
                motion("shake", "Shake", "A refusal."),
                motion("rollingFigure", "Rolling figure", "12,300 to 48,000 and back, with its delta label."),
                motion("tabPill", "Tab pill", "The pill gliding every 1.5 s."),
            ]),
            GallerySection(id: "charts", title: "Charts", entries: [
                chart("glow", "Glow chart", "Thirty points drawing on, range 30D.") { (c: GalleryChartState) in
                    c.points = MBSample.chart
                    c.range = .month
                    c.show(.glow)
                },
                chart("grow", "Grow", "One point added to the chart.") { (c: GalleryChartState) in
                    guard c.kind == .glow, let last = c.points.last else { return }
                    c.points.append(last + 3_200)
                },
                chart("gauge", "Gauge", "A gauge going from 20 to 80 percent.") { (c: GalleryChartState) in
                    c.gauge = 0.2
                    c.show(.gauge)
                    Task { @MainActor in
                        await MBMotion.sleep(0.6)
                        c.gauge = 0.8
                    }
                },
                chart("thin", "Thinning gauge", "Time left going from 50 to 20 percent.") { (c: GalleryChartState) in
                    c.thin = 0.5
                    c.show(.thin)
                    Task { @MainActor in
                        await MBMotion.sleep(0.6)
                        c.thin = 0.2
                    }
                },
                chart("slots", "Day slots", "Five slots, two still to come.") { (c: GalleryChartState) in
                    c.show(.slots)
                },
            ]),
            GallerySection(id: "screens", title: "Screens", entries: [
                "home", "phone", "app:bank", "app:market", "app:auctions", "world:election", "world:president", "world:donate", "world:record",
                "company:cafe", "company:cafe:customers", "company:cardealer:salesMarket", "entity:0:boardroom", "paywall", "gameOver",
            ].map { (route: String) -> GalleryEntry in screen(route) }),
            GallerySection(id: "colour", title: "Colour", entries: [], page: .colour),
            GallerySection(id: "type", title: "Type", entries: [], page: .type),
            GallerySection(id: "surfaces", title: "Surfaces", entries: [], page: .surfaces),
            GallerySection(id: "components", title: "Components", entries: [], page: .components),
            GallerySection(id: "controls", title: "Controls", entries: []),
            GallerySection(id: "paintings", title: "Paintings", entries: [], page: .paintings),
            GallerySection(id: "grid", title: "Grid", entries: [
                grid("gallery-grid-reorder", "Grid reorder", "The third card becomes wide and moves to the top."),
                grid("gallery-grid-insert", "Grid insert", "A card inserted at the second place."),
                grid("gallery-portrait", "Portrait", "The expiry ring thinning from 60 to 20 percent."),
                grid("gallery-states", "States", "An empty state, a skeleton and a locked card."),
            ]),
            GallerySection(id: "toasts", title: "Toasts", entries: [
                GalleryEntry(id: "gallery-toast-good", title: "Toast: good", note: "A routine confirmation.", changesGame: false,
                             run: { s, _ in s.show("Saved: Sounds on", tone: "good") }),
                GalleryEntry(id: "gallery-toast-warn", title: "Toast: warning", note: "A refusal with its haptic.", changesGame: false,
                             run: { s, _ in s.tell("Not enough cash", "You need £400 more.", tone: "warn") }),
                GalleryEntry(id: "gallery-toast-three", title: "Toast: three", note: "Two show, the third waits.", changesGame: false,
                             run: { s, _ in
                                 s.show("Saved: Sounds on", tone: "good")
                                 s.show("Backed up", tone: "info")
                                 s.show("Marked 3 messages as read", tone: "n")
                             }),
                GalleryEntry(id: "gallery-event-card", title: "Event card", note: "A large payment card.", changesGame: false,
                             run: { s, _ in
                                 s.events.post(MBEvent(level: .card, family: .moneyIn, title: "Payment from Northgate Offices",
                                                       text: "An invoice was paid in full.", amount: 12400, isLarge: true))
                             }),
            ]),
            GallerySection(id: "reports", title: "Reports", entries: [
                GalleryEntry(id: "gallery-reports-week", title: "Reports: week", note: "The week overview.", changesGame: false,
                             run: { s, _ in s.openApp(.profile, request: .reports(.week)) }),
            ]),
            GallerySection(id: "chat", title: "Chat", entries: [
                chat("gallery-chat-decision", "Chat: decision", "A decision with three answers.", MBTalkSamples.decision),
                chat("gallery-chat-hiring", "Chat: hiring", "A candidate with figures and a pay track.", MBTalkSamples.hiring),
                chat("gallery-chat-board", "Chat: board", "A board vote that carries.", MBTalkSamples.board),
                chat("gallery-chat-haggle", "Chat: haggle", "A Marketplace offer with the composer.", MBTalkSamples.haggle),
                chat("gallery-chat-resolved", "Chat: resolved", "A read-only closed thread.", MBTalkSamples.resolved),
            ]),
            GallerySection(id: "decisions", title: "Decisions", entries: [
                decisionCard("gallery-decision-card", "Decision card", "A question waiting for a reply.", .asked),
                decisionCard("gallery-decision-good", "Decision folded: good", "The card folds into a green line.",
                             .resolved(ResolvedLine(good: true, text: "Two regulars start on Saturday.", amount: -120, currencyCode: "GBP", link: nil))),
                decisionCard("gallery-decision-bad", "Decision folded: bad", "The card folds into a red line.",
                             .resolved(ResolvedLine(good: false, text: "The deal fell through.", amount: nil, currencyCode: "GBP", link: nil))),
                chat("gallery-decision-chat", "Decision chat", "The decision as a chat with the asker.", MBTalkSamples.decision),
                GalleryEntry(id: "gallery-manager", title: "Manager", note: "The manager happy, worried and celebrating.", changesGame: false,
                             run: { s, ent in GalleryViewPresenter.present(GalleryManagerHost(), store: s, ent: ent) }),
            ]),
            GallerySection(id: "inbox", title: "Inbox", entries: [screen("app:inbox").withID("gallery-inbox-open")]),
            GallerySection(id: "home", title: "Home", entries: [
                GalleryEntry(id: "gallery-home-turn", title: "Day turn", note: "Plays the day on Home.", changesGame: true,
                             run: { s, _ in _ = TestHookRunner.fire(.day, store: s) }),
                GalleryEntry(id: "gallery-home-trouble", title: "Company in trouble", note: "The first company runs out of cash and moves to the top.", changesGame: true,
                             run: { s, _ in
                                 _ = s.act { (e: inout GameEngine) -> Void in
                                     e.update { (st: inout GameState, _, _) -> Void in
                                         if let i = st.companies.indices.first(where: { st.companies[$0].status.isLive }) { st.companies[i].raw["cash"] = .number(-500) }
                                     }
                                 }
                             }),
            ]),
            GallerySection(id: "stats", title: "Stats", entries: [
                screen("stats").withID("gallery-stats-open"),
                GalleryEntry(id: "gallery-review", title: "Quarterly review", note: "Three graded targets appear one after another.", changesGame: false,
                             run: { s, ent in
                                 guard let offer = GalleryReviewSample.offer else { return }
                                 GalleryViewPresenter.present(GroupReviewSheet(offer: offer), store: s, ent: ent)
                             }),
            ]),
            GallerySection(id: "skins", title: "Skins", entries: [
                GalleryEntry(id: "gallery-skins-shelf", title: "Skin shelf", note: "The Store shelf with the skins sold for gold.", changesGame: false,
                             run: { s, ent in GalleryViewPresenter.present(NavigationStack { StoreShelfView() }, store: s, ent: ent) }),
                skinReveal("gallery-skins-reveal-card", "Card skin reveal", "card.alpine"),
                skinReveal("gallery-skins-reveal-bg", "Background reveal", "screen.aurorapeaks"),
            ]),
            GallerySection(id: "eventRows", title: "Event rows", entries: eventRows),
            GalleryEmpire.section,
            stage8c,
            onlineFeel,
            GallerySection(id: "first", title: "First impression", entries: [
                GalleryEntry(id: "gallery-first-launch", title: "Launch line", note: "Plays the gold line that opens the game.", changesGame: false,
                             run: { s, _ in _ = TestHookRunner.fire(.launchLine, store: s) }),
                GalleryEntry(id: "gallery-first-founding", title: "Founding moment", note: "A later company opens.", changesGame: false,
                             run: { s, _ in _ = TestHookRunner.fire(.founding, store: s) }),
                GalleryEntry(id: "gallery-first-founding-first", title: "First founding with painting", note: "The first company opens, with its painting.", changesGame: false,
                             run: { s, _ in _ = TestHookRunner.fire(.foundingFirst, store: s) }),
                screen("title").withID("gallery-first-title").retitled("Title screen"),
                screen("tutorial").withID("gallery-first-spotlight").retitled("Tutorial light"),
                screen("paywall").withID("gallery-first-paywall").retitled("Membership card"),
                GalleryEntry(id: "gallery-first-founder", title: "Founder card stages", note: "The founder card through its five stages.", changesGame: false,
                             run: { s, ent in GalleryViewPresenter.present(GalleryFounderHost(), store: s, ent: ent) }),
            ]),
            stage10,
        ]
    }
}

private struct GalleryChatHost: View {
    let talk: MBTalk
    let close: () -> Void

    var body: some View {
        MBChatScreen(talk: talk, onAnswer: { (option: MBChatOption) -> MBTalkStep? in MBTalkSamples.advance(talk, with: option) },
                     onSend: talk.allowsFreeText ? { (_: String) -> Void in } : nil, onBack: close)
    }
}

private struct GalleryManagerHost: View {
    @State private var mood: MBManagerMood = .happy

    private func name(_ m: MBManagerMood) -> String {
        switch m {
        case .happy: return "Happy"
        case .worried: return "Worried"
        case .celebrating: return "Celebrating"
        }
    }

    var body: some View {
        VStack(spacing: MB.Space.xl) {
            MBManagerFigure(mood: mood, size: 200)
            MBSegmented(selection: $mood, items: MBManagerMood.allCases, title: { (m: MBManagerMood) -> String in name(m) }, style: .tabs, label: "Mood")
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MB.cardBottom)
    }
}

private struct GalleryDecisionHost: View {
    let state: DecisionCardState

    private static let summary = DecisionCardSummary(
        id: 1, sender: MBManager.name, role: "Corner Shop", mood: .happy, companyID: 0,
        question: "The freezer broke down. Repair it for 400 or replace it for 2,100?", expiry: 0.5,
        expiryText: "Expires in 2 weeks", isStrategic: false, isQuiet: false, talkID: "decision.1", look: .plain)

    var body: some View {
        MBDecisionCard(summary: Self.summary, state: state, currencyCode: "GBP", onOpen: {}, onLater: {}, onOpenLink: { _ in })
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(MB.cardBottom)
    }
}

@MainActor
enum GalleryViewPresenter {
    static func present<V: View>(_ view: V, store: GameStore, ent: Entitlements) {
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var top: UIViewController = scenes.flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        let controller = UIHostingController(rootView: view.environment(store).environment(ent))
        controller.modalPresentationStyle = .pageSheet
        top.present(controller, animated: true)
    }
}

@MainActor
enum GalleryChatPresenter {
    static func present(_ talk: MBTalk, store: GameStore, ent: Entitlements) {
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var top: UIViewController = scenes.flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        weak var host: UIViewController?
        let root = GalleryChatHost(talk: talk, close: { host?.dismiss(animated: true) })
            .environment(store)
            .environment(ent)
        let controller = UIHostingController(rootView: root)
        controller.modalPresentationStyle = .fullScreen
        controller.view.backgroundColor = .black
        host = controller
        top.present(controller, animated: true)
    }
}

private struct GalleryMorningHost: View {
    let summary: MorningSummary
    let close: () -> Void

    var body: some View {
        Color.clear
            .modifier(MorningCardHost(summary: summary, dismiss: close))
            .mbPopupHost()
    }
}

@MainActor
enum GalleryMorningPresenter {
    static let full = MorningSummary(id: 1, dateTitle: "Monday, day 3", currencyCode: "GBP", moneyIn: 6_200, moneyOut: 7_400,
                                     best: .init(name: "Harbour Cafe", crest: .file("trade.cafe"), sales: 84),
                                     comingLine: "A decision expires", comingWhen: "This week", needsCount: 2, needsLine: "2 decisions",
                                     cashLow: false,
                                     lines: ["Payments of £12,400 from Northgate Offices", "Loans repaid by £500", "Best day of the week so far"],
                                     isQuiet: false, bestDay: true, mood: .celebrating, managerLine: "Best day of the week.")
    static let quiet = MorningSummary(id: 2, dateTitle: "Tuesday, day 4", currencyCode: "GBP", moneyIn: 2_100, moneyOut: 1_800, best: nil, comingLine: "The week closes",
                                      comingWhen: "In 3 days", needsCount: 0, needsLine: "Nothing waits", cashLow: false, lines: [],
                                      isQuiet: true, bestDay: false, mood: .happy, managerLine: "A steady day.")

    static func present(_ summary: MorningSummary, store: GameStore, ent: Entitlements) {
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var top: UIViewController = scenes.flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        weak var host: UIViewController?
        let root = GalleryMorningHost(summary: summary, close: { host?.dismiss(animated: true) })
            .environment(store)
            .environment(ent)
        let controller = UIHostingController(rootView: root)
        controller.modalPresentationStyle = .overFullScreen
        controller.view.backgroundColor = .clear
        host = controller
        top.present(controller, animated: true)
    }
}

enum GalleryReviewSample {
    private static func figures(_ sales: Double, _ profit: Double) -> String {
        "{\"sales\":\(sales),\"costs\":\(sales * 0.7),\"profit\":\(profit),\"cashEnd\":48000,\"staff\":9,\"reputationStart\":60,\"reputationEnd\":64,\"netWorthChange\":12000,\"months\":3,\"bestName\":\"Harbour Cafe\",\"bestProfit\":9000,\"companies\":2}"
    }

    private static func target(_ kind: String, _ grade: Int?, _ result: String) -> String {
        let g: String = grade.map { ",\"grade\":\($0)" } ?? ""
        return "{\"kind\":\"\(kind)\",\"goal\":10,\"stretch\":20,\"start\":0,\"goalText\":\"Reach 10\",\"stretchText\":\"stretch 20\",\"nowText\":\"5\",\"resultText\":\"\(result)\"\(g)}"
    }

    static let offer: ReviewOffer? = {
        let graded: String = "{\"id\":1,\"year\":1,\"label\":\"Q1\",\"figures\":\(figures(60000, 8000)),\"targets\":[\(target("sales", 2, "Sales up 24%")),\(target("cash", 1, "Cash held")),\(target("hire", 0, "No hires"))],\"score\":1.0,\"grade\":1,\"note\":\"\"}"
        let json: String = "{\"label\":\"Q2\",\"nextLabel\":\"Q3\",\"figures\":\(figures(72000, 11000)),\"previous\":\(figures(60000, 8000)),\"graded\":\(graded),\"options\":[\(target("sales", nil, "")),\(target("cash", nil, "")),\(target("hire", nil, "")),\(target("costs", nil, ""))],\"nextEnd\":0,\"deferUntil\":0}"
        return try? JSONDecoder().decode(ReviewOffer.self, from: Data(json.utf8))
    }()
}

extension GalleryCatalog {
    private static func online<V: View>(_ id: String, _ title: String, _ note: String, _ view: @escaping @MainActor () -> V) -> GalleryEntry {
        GalleryEntry(id: "gallery-s11-" + id, title: title, note: note, changesGame: false,
                     run: { s, ent in GalleryViewPresenter.present(view(), store: s, ent: ent) })
    }

    private static func link(_ id: String, _ title: String, _ event: TestEvent) -> GalleryEntry {
        GalleryEntry(id: "gallery-s11-link-" + id, title: title, note: event.rawValue, changesGame: false,
                     run: { s, _ in _ = TestHookRunner.fire(event, store: s) })
    }

    static var onlineFeel: GallerySection {
        GallerySection(id: "s11", title: "Online feel", entries: [
            link("slow", "Link: slow", .linkSlow),
            link("offline", "Link: offline", .linkOffline),
            link("reconnecting", "Link: reconnecting", .linkReconnecting),
            online("pending", "Pending card", "A card that waits for the server every 2 s.") { GalleryPendingSample() },
            online("rollback", "Rollback", "A figure that rolls up, then rolls back with a toast.") { GalleryRollbackSample() },
            online("live-row", "Live row", "One row pulses every 3 s.") { GalleryLiveRowSample() },
            online("state-loading", "Friends: loading", "The skeleton rows.") { GalleryFriendsState(phase: .loading) },
            online("state-empty", "Friends: empty", "No friends yet.") { GalleryFriendsState(phase: .empty("No friends yet.")) },
            online("state-failed", "Friends: failed", "Nothing loaded, with a retry.") {
                GalleryFriendsState(phase: .failed(OnlineWords.loadFailed, stale: nil, updated: nil))
            },
            online("state-stale", "Friends: stale", "The last list, with its stamp.") {
                GalleryFriendsState(phase: .failed(OnlineWords.loadFailed, stale: GalleryOnlineSample.friends, updated: Date().addingTimeInterval(-600)))
            },
            online("chat-pending", "Chat: delivery", "Sending, waiting, not sent and delivered.") { GalleryChatDeliverySample() },
            online("presence", "Presence", "Online, idle and private players.") { GalleryPresenceSample() },
            GalleryEntry(id: "gallery-s11-conflict", title: "Conflicts", note: "One toast per refusal, tapped through.", changesGame: false,
                         run: { s, _ in GalleryOnlineSample.nextConflict(store: s) }),
            GalleryEntry(id: "gallery-s11-lease", title: "Lease sheet", note: "The game is open on another phone.", changesGame: false,
                         run: { _, _ in TestHookRunner.online?.leaseIssue = .otherDevice }),
        ])
    }
}

@MainActor
enum GalleryOnlineSample {
    static let conflictKeys: [String] = [
        "not_live", "auction_low", "auction_cash", "already_leading", "deal_open", "already_friends", "request_pending", "already_set",
        "market_refund", "listing_closed", "offer_expired", "changed_meanwhile", "gone", "not_enough_gold", "other_device", "save_conflict",
        "rate_limited", "message_rejected", "not_your_thread", "replayed",
    ]
    private static var conflictIndex = 0

    static func nextConflict(store: GameStore) {
        let key: String = conflictKeys[conflictIndex % conflictKeys.count]
        conflictIndex += 1
        store.show(ConflictVoice.voice(serverKey: key, amount: "1,500", context: .none).text, tone: "warn")
    }

    static func player(_ id: String, _ name: String, colour: Int, seen: Double?, privacy: PrivacyLevel = .everyone) -> PlayerProfile {
        PlayerProfile(id: id, code: id.uppercased(), displayName: name, avatarColour: colour, countryCode: "UK", level: 12, badges: [],
                      privacy: privacy, companyCount: nil, companies: nil, gameWeek: nil, tradesCompleted: nil, relation: .friend,
                      lastSeen: seen.map { Date().timeIntervalSince1970 - $0 })
    }

    static let friends: [PlayerProfile] = [
        player("p1", "Nora Lind", colour: 1, seen: 30),
        player("p2", "Sam Okafor", colour: 3, seen: 1_200),
        player("p3", "Ines Duarte", colour: 5, seen: nil, privacy: .onlyMe),
    ]
}

private struct GalleryOnlineFrame<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) { content() }
            .padding(MB.Space.page)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(MB.ground.ignoresSafeArea())
    }
}

private struct GalleryPendingSample: View {
    @State private var pending = false

    var body: some View {
        GalleryOnlineFrame {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Bid on Harbour Lot 4").mbText(.name)
                Text("12,400").mbText(.cardFigure)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .mbPending(pending)
        }
        .task {
            while !Task.isCancelled {
                await MBMotion.sleep(2)
                pending.toggle()
            }
        }
    }
}

private struct GalleryRollbackSample: View {
    @Environment(GameStore.self) private var store
    @State private var value: Double = 12_000

    var body: some View {
        GalleryOnlineFrame {
            MBRollingFigure(value: value, format: { (v: Double) -> String in v.formatted(.number.precision(.fractionLength(0))) })
                .mbText(.cardFigure)
        }
        .task {
            while !Task.isCancelled {
                await MBMotion.sleep(1.5)
                value = 13_500
                await MBMotion.sleep(1.5)
                value = 12_000
                store.show(ConflictVoice.voice(serverKey: "auction_low", amount: "1,500", context: .auction(endedSoldToOther: false)).text, tone: "warn")
                await MBMotion.sleep(2)
            }
        }
    }
}

private struct GalleryLiveRowSample: View {
    @State private var live = false

    var body: some View {
        GalleryOnlineFrame {
            ForEach(Array(["Harbour Lot 4", "Painted chest", "Oak desk", "Brass lamp"].enumerated()), id: \.offset) { (i: Int, name: String) in
                HStack {
                    Text(name).mbText(.name)
                    Spacer()
                    Text("\(1_200 + i * 300)").mbText(.caption)
                }
                .padding(.vertical, MB.Space.s)
                .mbLivePulse(i == 1 && live)
                MBHairline()
            }
        }
        .task {
            while !Task.isCancelled {
                await MBMotion.sleep(3)
                live.toggle()
            }
        }
    }
}

private struct GalleryFriendsState: View {
    let phase: OnlineScreenPhase<[PlayerProfile]>

    var body: some View {
        GalleryOnlineFrame {
            OnlineScreenBody(phase: phase) { (players: [PlayerProfile]) in
                VStack(spacing: 0) {
                    ForEach(players) { (p: PlayerProfile) in PlayerRow(player: p) { EmptyView() } }
                }
            }
        }
    }
}

private struct GalleryChatDeliverySample: View {
    private static let messages: [MBChatMessage] = [
        MBChatMessage(id: "s11-1", kind: .theirs, sender: MBTalkParty(name: "Nora Lind", role: "Friend"), text: "Still bidding on the chest?"),
        MBChatMessage(id: "s11-2", kind: .yours, text: "Yes, at 1,500.", delivery: .sent),
        MBChatMessage(id: "s11-3", kind: .yours, text: "Going higher now.", delivery: .sending),
        MBChatMessage(id: "s11-4", kind: .yours, text: "Waiting for the network.", delivery: .local),
        MBChatMessage(id: "s11-5", kind: .yours, text: "Did that go through?", delivery: .failed),
    ]

    var body: some View {
        MBChatThread(messages: Self.messages, channel: "FRIENDS")
            .background(MB.ground.ignoresSafeArea())
    }
}

private struct GalleryPresenceSample: View {
    var body: some View {
        GalleryOnlineFrame {
            ForEach(GalleryOnlineSample.friends) { (p: PlayerProfile) in PlayerRow(player: p) { EmptyView() } }
        }
    }
}
