import SwiftUI
import Businesses
import Simulation

struct BoxPlan: Equatable {
    var kind: BoxKind
    var count: Int
    var stock: Int
    var gold: Int

    var toPay: Int { max(0, count - stock) }
    var cost: Int { kind.isPaid ? toPay * kind.price : 0 }
    var possible: Bool { toPay == 0 || (kind.isPaid && cost <= gold) }
    var needsGold: Bool { kind.isPaid && toPay > 0 && cost > gold }

    var title: String {
        let what: String = count == 1 ? "box" : "\(count) boxes"
        if toPay == 0 { return "Open \(what)" }
        if kind.isPaid { return "Open \(what) for \(StoreText.gold(cost))" }
        return count == 1 ? "No box to open" : "Open \(what)"
    }
}

struct BoxCounterSummary: ScreenSummary {
    var stock: Int
    var gold: Int
    var one: BoxPlan
    var ten: BoxPlan
    var status: String
}

struct BoxView: View {
    var kind: BoxKind
    @Environment(GameStore.self) var store
    @Environment(\.mbZoomNamespace) private var zoomNS
    private let session = StoreSession.shared
    @State private var stageRequest: BoxStageRequest?
    @State private var shortOfGold = false
    @State private var shortNeed = 0
    @State private var showPacks = false
    @State private var showInfo = false
    @State private var working = false
    @State private var summary: BoxCounterSummary?
    @State private var scanSweep = false

    private var paidAllowed: Bool { StoreGate.paidBoxesAllowed }
    private var xray: Bool { kind.isPaid && !paidAllowed }
    private var scan: XRayScan? { session.scans[kind.rawValue] }
    private var travelKey: String { "box." + kind.rawValue }

    private var subtitle: String {
        if xray { return "X-ray: see it, then buy it" }
        return kind.isPaid ? "Paid with gold" : "A gift from the Season Pass"
    }

    var body: some View {
        let stock: Int = session.state.count(kind)
        let one: BoxPlan = BoxPlan(kind: kind, count: 1, stock: stock, gold: session.available)
        let ten: BoxPlan = BoxPlan(kind: kind, count: 10, stock: stock, gold: session.available)
        VStack(spacing: MB.Space.m) {
            Spacer(minLength: 0)
            counter(stock: stock)
            Spacer(minLength: 0)
            buttons(one: one, ten: ten, stock: stock)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .mbScreen(title: kind.title, subtitle: subtitle, accent: PhoneApp.store.mbAccent) {
            HStack(spacing: MB.Space.s) {
                MBRoundButton(icon: .info, label: "Odds and rules") { showInfo = true }
                MBGoldPill(id: "boxScreen", showsPlus: false)
            }
        }
        .navigationTransition(.zoom(sourceID: travelKey, in: zoomNS))
        .task {
            await session.load()
            if xray { await session.loadScans() }
            if let unseen = session.pendingOpening { present(.resume(unseen)) }
        }
        .task(id: stock &+ session.available) {
            summary = BoxCounterSummary(stock: stock, gold: session.available, one: one, ten: ten, status: statusLine(stock))
        }
        .boxStage($stageRequest)
        .mbSheet(isPresented: $showInfo, title: "Odds and rules", detent: .full) { LootBoxInfoSheet(kind: kind) }
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .fit) {
            ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false; showPacks = true })
        }
        .navigationDestination(isPresented: $showPacks) { StoreApp() }
        .environment(\.rewardPlaceOpener, { (place: RewardPlace) in show(place) })
    }

    private func counter(stock: Int) -> some View {
        let height: CGFloat = scan != nil && xray ? 120 : 190
        return VStack(spacing: MB.Space.m) {
            ZStack {
                RadialGradient(colors: [MB.brassHi.opacity(0.14), .clear], center: .center, startRadius: 0, endRadius: 130)
                    .frame(width: 260, height: 200)
                    .offset(y: -40)
                Ellipse().fill(Color.black.opacity(0.45)).frame(width: 150, height: 18).offset(y: height / 2 + 4)
                BoxPicture(kind: kind, size: height)
                    .mbTravelTarget(id: "picture-" + travelKey)
                    .overlay { if working && xray && scan == nil { sweep(height: height) } }
                    .animation(MBMotion.enter, value: height)
            }
            .frame(height: 230)
            if xray, let scan, let entry = xrayEntry(scan.result) {
                VStack(spacing: MB.Space.xs) {
                    LootFlipCard(entry: entry, faceUp: true, width: 110)
                        .transition(.opacity.combined(with: .offset(y: 10)))
                    RewardFacts(item: Unlockable(scan.result), rarity: scan.result.rarity)
                    if scan.result.guaranteed { Text("A guaranteed rare.").mbText(.caption, color: MB.brass) }
                }
            } else {
                Text(xray ? "X-ray shows the item inside this box before you pay. It is free." : kind.blurb)
                    .mbText(.body, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if kind.isPaid && stock == 0 && !xray {
                HStack(spacing: MB.Space.xs) {
                    MBIconView(.coin, size: 18, color: MB.brass)
                    Text(kind.price.formatted()).mbText(.cardFigure)
                    Text("gold").mbText(.caption, color: MB.inkSoft)
                }
            }
            Text(statusLine(stock)).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center).lineLimit(2)
            if xray, let why = session.problem { Text(why).mbText(.caption, color: MB.loss).multilineTextAlignment(.center) }
        }
    }

    private func sweep(height: CGFloat) -> some View {
        Capsule()
            .fill(MB.brassHi)
            .frame(width: height, height: 2)
            .shadow(color: MB.glowHot, radius: 6)
            .offset(y: scanSweep ? height / 2 : -height / 2)
            .onAppear { withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { scanSweep = true } }
            .onDisappear { scanSweep = false }
    }

    @ViewBuilder private func buttons(one: BoxPlan, ten: BoxPlan, stock: Int) -> some View {
        if xray {
            if scan != nil {
                MBHoldButton(title: "Hold to buy · \(StoreText.gold(kind.price))", doneTitle: "Bought", tone: .gold, duration: 0.8) {
                    if session.available < kind.price { ask(gold: kind.price) } else { present(.scanned(kind)) }
                }
                .accessibilityIdentifier("box-xray-buy")
            } else {
                Button { Task { await scanBox() } } label: { Text("X-ray the box").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(working)
                    .accessibilityIdentifier("box-xray")
            }
        } else {
            VStack(spacing: MB.Space.s) {
                Button { tap(one) } label: { Text(primaryTitle(one, stock: stock)).frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(!kind.isPaid && stock == 0)
                    .accessibilityHint(!kind.isPaid && stock == 0 ? "You have no Season boxes right now." : "")
                    .accessibilityIdentifier("box-open")
                Button { tap(ten) } label: { Text(tenTitle(ten)).frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .disabled(!kind.isPaid && !ten.possible)
                    .accessibilityIdentifier("box-open-ten")
            }
        }
    }

    private func primaryTitle(_ plan: BoxPlan, stock: Int) -> String {
        if plan.needsGold { return "Get gold" }
        return stock > 0 || !kind.isPaid ? "Open box" : "Open box · \(StoreText.gold(kind.price))"
    }

    private func tenTitle(_ plan: BoxPlan) -> String {
        if plan.needsGold { return "Get gold" }
        return plan.cost > 0 ? "Open 10 · \(StoreText.gold(plan.cost))" : "Open 10"
    }

    private func tap(_ plan: BoxPlan) {
        if plan.needsGold { ask(gold: plan.cost); return }
        guard plan.possible else { return }
        present(.open(kind, count: plan.count))
    }

    private func ask(gold: Int) {
        shortNeed = gold
        shortOfGold = true
    }

    private func present(_ request: BoxStageRequest) {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { stageRequest = request }
    }

    private func show(_ place: RewardPlace) {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { stageRequest = nil }
        let s: GameStore = store
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            switch place {
            case .cabinet: s.push(.cabinet)
            case .wardrobe: s.push(.customise)
            case .wallet, .bank, .pass: s.open(place)
            }
        }
    }

    private func statusLine(_ stock: Int) -> String {
        if xray { return scan == nil ? "\(StoreText.gold(session.available)) available." : "Buy this to scan the next one." }
        if stock > 0 { return stock == 1 ? "You have 1 box in stock." : "You have \(stock) boxes in stock." }
        if kind.isPaid { return "\(StoreText.gold(session.available)) available." }
        return "You have no Season boxes right now."
    }

    private func xrayEntry(_ r: BoxResult) -> HaulEntry? {
        var entry: HaulEntry? = HaulEntry.group([r]).first
        entry?.item = nil
        entry?.detail = ""
        return entry
    }

    private func scanBox() async {
        guard !working else { return }
        working = true
        await session.scan(kind)
        working = false
    }
}

struct OpenedBox: Identifiable {
    let id = UUID()
    var opening: BoxOpening
}

struct BoxResultCard: View {
    var opened: OpenedBox
    var paidBoxesAllowed: Bool
    var onShort: () -> Void
    var onNew: (OpenedBox) -> Void
    var onRevealed: (UUID) -> Void
    /// The item was shown by an X-ray scan before it was bought: no suspense, the card turns over at once.
    var known: Bool = false
    var onNext: (() -> Void)? = nil
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.popupBodyRoom) private var bodyRoom
    private let session = StoreSession.shared
    @State private var working = false
    @State private var revealed = false
    @State private var canSkip = false
    @State private var start = Date()
    @State private var faceUp = false
    /// The pending turn-over of the current card, cancelled when the next opening starts so it cannot flip the new card early.
    @State private var turning: Task<Void, Never>?
    @State private var showInfo = false
    @State private var desk = PieceDesk()

    private var kind: BoxKind { opened.opening.kind }
    private func close() { if let c = popupClose { c() } else { systemDismiss() } }
    private var shown: Bool { revealed || reduceMotion }
    private var best: BoxRarity { opened.opening.results.map(\.rarity).max() ?? .common }

    /// One height for the box and for the prize, so the popup never resizes or scrolls: what the popup can spare, capped.
    private var room: CGFloat { max(200, min(400, bodyRoom - PopupLayout.topGap - PopupLayout.inset)) }

    var body: some View {
        Group {
            if showInfo {
                VStack(spacing: Theme.Space.m) {
                    ScrollView(.vertical) { LootBoxInfoContent(kind: kind) }
                    Button { Motion.animate(.easeInOut(duration: 0.2)) { showInfo = false } } label: { Text("Back to the box").frame(maxWidth: .infinity) }
                        .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: 0, idealHeight: room, maxHeight: room)
            } else {
                reveal
            }
        }
        .task(id: opened.id) { await play() }
    }

    private var reveal: some View {
        let r: BoxResult = opened.opening.results[0]
        return VStack(spacing: Theme.Space.s) {
            stage(r)
            if shown && faceUp {
                details(r)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                    .transition(.opacity.combined(with: .offset(y: 10)))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 0, idealHeight: room, maxHeight: room)
        .overlay(alignment: .topTrailing) { LootInfoButton { Motion.animate(.easeInOut(duration: 0.2)) { showInfo = true } } }
        .mbSheetLocked(!shown)
        .mbSheetFooter {
            PopupFooter(cancel: "Done", action: againTitle, onCancel: { if shown { close() } else { reveal(r) } }, onAction: { another() },
                        actionEnabled: canAgain && !working && shown && faceUp)
        }
    }

    /// What the prize is, what it does and what can be done with it; the picture above gives up height for these lines.
    private func details(_ r: BoxResult) -> some View {
        let item: Unlockable = Unlockable(r)
        return VStack(spacing: Theme.Space.xs) {
            RewardFacts(item: item, extra: extra(r), rarity: r.rarity)
            prizeActions(r, item)
            if r.guaranteed { Text("This was your guaranteed rare.").textStyle(.caption).lineLimit(1).minimumScaleFactor(0.7) }
            ForEach(opened.opening.completed, id: \.id) { (c: ArtifactCollection) in
                Text("Collection complete: \(c.name). Reward: \(GoldCosmetics.cosmetic(c.rewardID)?.item.title ?? "a cosmetic").")
                    .textStyle(.caption, tint: Theme.gain).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// The short fact beside the rarity: the piece's number, a new look, a doubled prize.
    private func extra(_ r: BoxResult) -> String {
        switch r.content {
        case .artifact(let item): return ArtifactCatalog.label(item)
        case .cosmetic: return "New"
        case .gold(_, let doubled): return doubled ? "Doubled" : ""
        case .money: return ""
        }
    }

    private func play() async {
        turning?.cancel()
        faceUp = false
        if known {
            revealed = true
            canSkip = true
            showInfo = false
            onRevealed(opened.id)
            await turnOver(opened.opening.results[0])
            return
        }
        if reduceMotion {
            revealed = true
            canSkip = true
            onRevealed(opened.id)
            await turnOver(opened.opening.results[0])
            return
        }
        revealed = false
        canSkip = true
        showInfo = false
        let began: Date = Date()
        start = began
        if await LootHaptics.buildUp(best, from: began, stopped: { revealed }) { reveal(opened.opening.results[0]) }
    }

    private func reveal(_ r: BoxResult) {
        if revealed { return }
        Motion.animate(.spring(response: 0.55, dampingFraction: 0.66)) { revealed = true }
        onRevealed(opened.id)
        turning?.cancel()
        turning = Task { await turnOver(r) }
    }

    /// The face-down card waits a moment, longer for rarer prizes, then turns over.
    private func turnOver(_ r: BoxResult) async {
        try? await Task.sleep(nanoseconds: UInt64((known ? 0.5 : LootTiming.hold(r.rarity)) * 1_000_000_000))
        if Task.isCancelled || faceUp { return }
        Motion.animate(.easeOut(duration: 0.35)) { faceUp = true }
        await LootHaptics.flip(r.rarity)
    }

    private func tapStage(_ r: BoxResult) {
        guard canSkip else { return }
        if !revealed && !reduceMotion {
            reveal(r)
        } else if !faceUp {
            Motion.animate(.easeOut(duration: 0.35)) { faceUp = true }
            Task { await LootHaptics.flip(r.rarity) }
        }
    }

    /// The box while it opens, then the prize card. It takes whatever height the text below leaves, and the card shrinks with it.
    private func stage(_ r: BoxResult) -> some View {
        GeometryReader { (g: GeometryProxy) in
            stageBody(r, size: g.size)
        }
        .frame(maxWidth: .infinity).frame(minHeight: 96)
        .overlay(alignment: .bottom) {
            if !shown && canSkip { Text("Tap to skip").textStyle(.caption) }
        }
        .contentShape(Rectangle())
        .onTapGesture { tapStage(r) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown ? "Prize: \(r.rarity.title)" : "Opening the box")
    }

    private func stageBody(_ r: BoxResult, size: CGSize) -> some View {
        let tint: Color = r.rarity.tint
        // the prize card is as tall as the stage allows, so the picture on it is big
        let cardWidth: CGFloat = max(60, min(190, (size.height - 16) / 1.4, size.width * 0.62))
        let spread: CGFloat = min(size.width, cardWidth * 2.1)
        return ZStack {
            if shown {
                // the prize sits in gas and light of its own rarity colour, with no frame round it
                RadialGradient(colors: [tint.opacity(faceUp ? 0.5 : 0.28), tint.opacity(0)], center: .center, startRadius: 4, endRadius: spread * 0.5)
                    .frame(width: spread, height: spread)
                    .allowsHitTesting(false)
                LootMist(color: tint, amount: faceUp ? 0.9 : 0.5)
                    .frame(width: spread, height: spread)
                if faceUp {
                    StoreRays(tint: tint, size: spread, strength: r.rarity >= .epic ? 0.6 : 0.32)
                        .transition(.opacity)
                }
                if let entry = HaulEntry.group([r]).first {
                    LootFlipCard(entry: entry, faceUp: faceUp, width: cardWidth)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
                if !reduceMotion { LootFlash(color: LootGlow(best).color).id(opened.id) }
                if faceUp && r.rarity >= .rare && !reduceMotion {
                    ConfettiBurst(count: r.rarity == .legendary ? 90 : r.rarity == .epic ? 60 : 30, goldOnly: r.rarity == .legendary, originFraction: 0.5)
                        .id(opened.id)
                }
            } else {
                BoxShake(kind: kind, rarity: best, start: start)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// "Use now" for what can be put on, where it went for the rest, and selling for a piece.
    private func prizeActions(_ r: BoxResult, _ item: Unlockable) -> some View {
        VStack(spacing: Theme.Space.xs) {
            if case .artifact(let piece) = r.content {
                if desk.fates[piece.id] == nil { RewardUseBar(item: item) }
                PieceActions(item: piece, desk: desk)
            } else {
                RewardUseBar(item: item)
            }
        }
        .frame(maxWidth: 320)
    }

    private var canAgain: Bool {
        if known { return true }
        let stock: Int = session.state.count(kind)
        if stock > 0 { return true }
        return kind.isPaid && paidBoxesAllowed
    }

    private var againTitle: String {
        if known { return "Scan the next box" }
        let stock: Int = session.state.count(kind)
        if stock > 0 { return "Open another (\(stock) in stock)" }
        return kind.isPaid ? "Open another for \(StoreText.gold(kind.price))" : "No more boxes"
    }

    private func another() {
        guard !working, shown else { return }
        if known { close(); onNext?(); return }
        if session.state.count(kind) == 0 && kind.isPaid && session.available < kind.price { close(); onShort(); return }
        working = true
        Task {
            let out = await session.openBoxes(kind, count: 1, paidBoxesAllowed: paidBoxesAllowed)
            working = false
            if let out { onNew(OpenedBox(opening: out)) }
            else if session.problem != nil { close(); onShort() }
        }
    }
}

// MARK: Opening a bundle

/// A bundle just bought: its boxes are opened one by one from stock.
struct BundleRun: Identifiable {
    let id = UUID()
    var kind: BoxKind
    var total: Int
}

/// Opens a bought bundle box by box with the usual box-opening card ("box 2 of 5"), or skips to a summary of everything won.
/// Each box is opened from stock on the server, so boxes left when the app closes stay in the stock.
struct BundleOpenSequence: View {
    var run: BundleRun
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private let session = StoreSession.shared
    @State private var opened: OpenedBox?
    @State private var won: [BoxResult] = []
    @State private var done = false
    @State private var working = false

    private var count: Int { won.count }
    private var left: Int { max(0, run.total - count) }
    private func close() { if let c = popupClose { c() } else { systemDismiss() } }

    var body: some View {
        Group {
            if done {
                summary
            } else if let opened {
                VStack(spacing: Theme.Space.s) {
                    BoxResultCard(opened: opened, paidBoxesAllowed: false, onShort: {}, onNew: { (next: OpenedBox) in take(next) },
                                  onRevealed: { (_: UUID) in session.acknowledgeOpening() })
                    if left > 0 {
                        Button { skip() } label: { Text(working ? "Opening..." : "Skip to results (\(left) more)").frame(maxWidth: .infinity) }
                            .buttonStyle(SecondaryButtonStyle(size: .compact, fullWidth: true))
                            .disabled(working)
                            .accessibilityIdentifier("bundle-skip")
                    }
                }
                .mbSheetTitle("Box \(count) of \(max(run.total, count))")
            } else {
                VStack(spacing: Theme.Space.m) {
                    ProgressView()
                    Text(session.problem ?? "Opening your first box").textStyle(.caption).multilineTextAlignment(.center)
                    if session.problem != nil {
                        Button { close() } label: { Text("Close").frame(maxWidth: .infinity) }.buttonStyle(SecondaryButtonStyle(fullWidth: true))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 160)
            }
        }
        .task(id: run.id) { await first() }
    }

    private func first() async {
        guard opened == nil, !done else { return }
        session.acknowledgeOpening()
        if let out = await session.openBoxes(run.kind, count: 1, paidBoxesAllowed: false) { take(OpenedBox(opening: out)) }
    }

    private func take(_ next: OpenedBox) {
        won.append(contentsOf: next.opening.results)
        opened = next
    }

    /// Opens what is left of the bundle in one go (ten at most per call) and shows the haul.
    private func skip() {
        guard !working else { return }
        working = true
        session.acknowledgeOpening()
        Task {
            var todo: Int = min(left, session.state.count(run.kind))
            while todo > 0 {
                guard let out = await session.openBoxes(run.kind, count: min(10, todo), paidBoxesAllowed: false) else { break }
                session.acknowledgeOpening()
                won.append(contentsOf: out.results)
                todo -= out.results.count
            }
            working = false
            done = true
        }
    }

    private var summary: some View {
        let entries: [HaulEntry] = HaulEntry.group(won)
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(won.count == 1 ? "1 box opened" : "\(won.count) boxes opened").textStyle(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    ForEach(entries) { (e: HaulEntry) in
                        HStack(spacing: Theme.Space.s) {
                            RewardThumb(item: e.unlockable, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.count > 1 ? "\(e.count)x " + e.title : e.title).textStyle(.body, weight: .semibold).lineLimit(1)
                                Text(e.line).textStyle(.caption, tint: e.rarity.tint)
                            }
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .frame(maxHeight: 360)
            if session.state.count(run.kind) > 0 {
                Text("\(session.state.count(run.kind)) left in your stock.").textStyle(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle("Everything you won")
        .mbSheetFooter { PopupFooter(cancel: "Back to the Store", action: "Done", onCancel: { close() }, onAction: { close() }) }
    }
}
