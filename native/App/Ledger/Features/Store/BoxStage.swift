import SwiftUI
import Businesses
import Simulation

enum BoxStageRequest: Identifiable, Equatable {
    static func == (a: BoxStageRequest, b: BoxStageRequest) -> Bool { a.id == b.id }

    case open(BoxKind, count: Int)
    case resume(BoxOpening)
    case scanned(BoxKind)
    case bundle(BoxKind, total: Int)
    case all(BoxQueue)

    var id: String {
        switch self {
        case .open(let k, let n): return "open.\(k.rawValue).\(n)"
        case .resume: return "resume"
        case .scanned(let k): return "scanned.\(k.rawValue)"
        case .bundle(let k, let n): return "bundle.\(k.rawValue).\(n)"
        case .all(let q): return "all." + q.signature
        }
    }
}

extension View {
    func boxStage(_ request: Binding<BoxStageRequest?>) -> some View {
        fullScreenCover(item: request) { (r: BoxStageRequest) in
            BoxStage(request: r, close: {
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { request.wrappedValue = nil }
            })
            .presentationBackground(MB.groundDeep)
        }
    }
}

@MainActor @Observable
final class BoxStageModel {
    enum Phase { case ready, holding, waiting, burst, cardBack, faceUp, fan, details, failed }

    let request: BoxStageRequest
    var kind: BoxKind
    var count: Int
    var phase: Phase = .ready
    var opened = 0
    var holdStart: Date?
    var holdDuration = LootTiming.holdFull
    var burstStart: Date?
    var cardStart: Date?
    var flipped = 0
    var pick: String?
    var problem: String?
    var queue = BoxQueue(lots: [])
    var climbRarity: BoxRarity?
    var finished = false
    var needsGold = false
    var leaveRequested = false
    var results: [BoxResult] = []
    var completed: [ArtifactCollection] = []
    var entries: [HaulEntry] = []
    var rest: [HaulEntry] = []
    var pieces: [ArtifactItem] = []
    var summary = ""
    var chestGone = false
    var cardIn = false
    var lit = false
    var detailsOn = false
    var footerOn = false
    var figureOn = false
    var goldShown = 0
    var slow = false
    var bestLifted = false
    var flashBrass = 0
    var flashRarity = 0
    var sparkStart: Date?
    var sparkCount = 0
    var claimed: Set<String> = []
    var skipping = false
    var calm = false
    var reduce = false
    var releasedAt: Date?
    var releasedFrom = 0.0
    let appeared = Date()
    let driver = ClipDriver()
    let desk = PieceDesk()
    let auto: Bool
    private var burstLength = LootTiming.burstFull
    private var revealed = false
    private var banked: [BoxResult] = []
    private var bankedDone: [ArtifactCollection] = []
    private var script: Task<Void, Never>?
    private var watch: Task<Void, Never>?
    private var climb: Task<Void, Never>?
    private let session = StoreSession.shared

    init(request: BoxStageRequest) {
        self.request = request
        switch request {
        case .open(let k, let n): kind = k; count = n; auto = false
        case .resume(let o): kind = o.kind; count = o.results.count; auto = false
        case .scanned(let k): kind = k; count = 1; auto = false
        case .bundle(let k, let n): kind = k; count = 1; auto = false; queue = BoxQueue(kind: k, count: n)
        case .all(let q): kind = q.current ?? .free; count = 1; auto = true; queue = q
        }
    }

    var short: Bool { opened >= 1 && count == 1 }
    var sequenced: Bool { queue.total > 0 }
    var running: Bool { auto && !finished }
    var isScan: Bool { if case .scanned = request { return true } else { return false } }
    var plan: BoxPlan { BoxPlan(kind: kind, count: count, stock: session.state.count(kind), gold: session.available) }
    var nextShort: Bool { count == 1 && (opened >= 1 || phase == .details) }
    var holdLength: Double { nextShort ? LootTiming.holdRepeat : LootTiming.holdFull }
    var chestActive: Bool { !chestGone && (phase == .ready || phase == .holding || phase == .waiting || phase == .burst || phase == .failed) }
    var single: Bool { results.count == 1 }
    var glow: Color? { climbRarity.map { (r: BoxRarity) -> Color in MBRarity(r).vivid } }
    var burstTone: Color { glow ?? MB.brassHi }
    var bestRarity: BoxRarity { results.map(\.rarity).max() ?? .common }

    var clip: OpeningClip? {
        if calm || short { return nil }
        return ArtLibrary.openingClip(kind)
    }

    func cancelAll() {
        script?.cancel()
        watch?.cancel()
        climb?.cancel()
    }

    func pulse(at date: Date) -> LootPulse {
        if reduce { var p = LootPulse(hold: 0, strain: 0, burst: 0); p.gas = 0.3; p.shake = 0; p.wobble = 0; return p }
        switch phase {
        case .holding:
            let p: Double = min(1, max(0, date.timeIntervalSince(holdStart ?? date) / max(0.1, holdDuration)))
            return LootPulse(hold: p, strain: 0, burst: 0)
        case .waiting:
            return LootPulse(hold: 1, strain: 1, burst: 0)
        case .burst:
            let b: Double = min(1, max(0, date.timeIntervalSince(burstStart ?? date) / burstLength))
            return LootPulse(hold: 1, strain: 0, burst: b)
        default:
            if let at = releasedAt {
                let k: Double = date.timeIntervalSince(at) / 0.2
                if k < 1 { return LootPulse(hold: releasedFrom * (1 - k), strain: 0, burst: 0) }
            }
            if chestActive, phase != .failed, burstStart != nil, !chestGone, phase == .burst {
                return LootPulse(hold: 1, strain: 0, burst: 1)
            }
            return LootPulse(hold: 0, strain: 0, burst: 0)
        }
    }

    func holdPhase(_ p: MBHoldPhase) {
        switch p {
        case .began(let at, let duration):
            if phase == .details || phase == .failed { prepareNext() }
            releasedAt = nil
            holdStart = at
            holdDuration = duration
            phase = .holding
            if let clip, !short {
                driver.play(rate: Float(min(2.0, max(0.15, clip.lead / max(0.3, duration)))))
            }
        case .cancelled:
            releasedFrom = min(1, max(0, Date().timeIntervalSince(holdStart ?? Date()) / max(0.1, holdDuration)))
            releasedAt = Date()
            holdStart = nil
            phase = .ready
            driver.rewind(over: 0.2)
        case .landed:
            break
        }
    }

    func begin() {
        switch request {
        case .resume(let o):
            script = Task {
                try? await Task.sleep(nanoseconds: 250_000_000)
                if Task.isCancelled { return }
                arrive(o.results, completed: o.completed)
                ascend()
            }
        case .all:
            script = Task {
                guard await wait(0.4) else { return }
                openNext()
            }
        case .scanned(let k):
            Task {
                if let out = await session.buyScan(k) {
                    arrive(out.results, completed: out.completed)
                    phase = .cardBack
                    cardStart = Date()
                    chestGone = true
                    script = Task { await playCard(from: 0) }
                } else {
                    fail(session.problem)
                }
            }
        default:
            break
        }
    }

    func commit() {
        guard phase == .holding || phase == .ready else { return }
        if isScan, opened > 0 {
            leaveRequested = true
            return
        }
        phase = .waiting
        problem = nil
        slow = false
        driver.pause()
        let asked: BoxKind = kind
        let n: Int = count
        let started: Date = Date()
        watch?.cancel()
        watch = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(LootTiming.waitCaption * 1_000_000_000))
            guard !Task.isCancelled, let self, self.phase == .waiting else { return }
            withAnimation(MBMotion.fade) { self.slow = true }
        }
        Task {
            let timeout: Task<Void, Never> = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(LootTiming.timeout * 1_000_000_000))
                guard !Task.isCancelled, let self, self.phase == .waiting, self.results.isEmpty else { return }
                self.fail("No answer from the Store. Nothing was taken.")
            }
            let out: BoxOpening? = await opening(asked, count: n)
            timeout.cancel()
            watch?.cancel()
            guard phase == .waiting, !skipping, Date().timeIntervalSince(started) < LootTiming.timeout else { return }
            if let out {
                arrive(out.results, completed: out.completed)
                ascend()
            } else if kind.isPaid && session.available < plan.cost {
                needsGold = true
            } else {
                fail(session.problem)
            }
        }
    }

    private func opening(_ asked: BoxKind, count n: Int) async -> BoxOpening? {
        if let late = session.pendingOpening { return late }
        if sequenced, session.state.count(asked) < n {
            session.problem = "That box is no longer in your stock."
            return nil
        }
        return await session.openBoxes(asked, count: n, paidBoxesAllowed: StoreGate.paidBoxesAllowed)
    }

    func arrive(_ list: [BoxResult], completed done: [ArtifactCollection], banking: Bool = true) {
        session.acknowledgeOpening()
        if banking {
            banked.append(contentsOf: list)
            bankedDone.append(contentsOf: done)
        }
        results = list
        completed = done
        let order: [BoxResult] = list.enumerated().sorted { (a: (offset: Int, element: BoxResult), b: (offset: Int, element: BoxResult)) -> Bool in
            if a.element.rarity.rank != b.element.rarity.rank { return a.element.rarity.rank < b.element.rarity.rank }
            return a.offset < b.offset
        }.map(\.element)
        let shown: [BoxResult] = Array(order.suffix(10))
        entries = shown.compactMap { (r: BoxResult) -> HaulEntry? in HaulEntry.group([r]).first }
        rest = HaulEntry.group(Array(order.dropLast(10)))
        pieces = list.compactMap { (r: BoxResult) -> ArtifactItem? in
            if case .artifact(let item) = r.content { return item } else { return nil }
        }
        summary = Self.summary(list)
        climbRarity = nil
        if sequenced, banking { withAnimation(MBMotion.exit) { queue.advance(by: list.count) } }
        count = list.count
        revealed = false
        goldShown = 0
        if list.count == 1, case .gold(let g, _) = list[0].content { goldTotal = g } else { goldTotal = 0 }
        withAnimation(MBMotion.fade) { pick = list.count > 1 ? entries.last?.id : nil }
    }

    var goldTotal = 0

    static func summary(_ list: [BoxResult]) -> String {
        let h: BoxHaul = BoxHaul(list)
        var parts: [String] = []
        if !h.artifacts.isEmpty { parts.append(h.artifacts.count == 1 ? "1 artifact" : "\(h.artifacts.count) artifacts") }
        if !h.cosmetics.isEmpty { parts.append(h.cosmetics.count == 1 ? "1 cosmetic" : "\(h.cosmetics.count) cosmetics") }
        if h.gold > 0 { parts.append(StoreText.gold(h.gold)) }
        let cash: Int = list.filter { (r: BoxResult) -> Bool in if case .money = r.content { return true } else { return false } }.count
        if cash > 0 { parts.append(cash == 1 ? "1 cash prize" : "\(cash) cash prizes") }
        return parts.joined(separator: ", ") + "."
    }

    private func ascend() {
        climb?.cancel()
        climb = Task { [weak self] in
            guard let self else { return }
            let steps: [BoxRarity] = BoxClimb.steps(to: self.bestRarity)
            let length: Double = self.short ? LootTiming.climbShort : LootTiming.climbFull
            if !self.reduce {
                for (i, rarity) in steps.enumerated() {
                    self.climbRarity = rarity
                    if i > 0 {
                        MBHaptics.play(.step)
                        MBSound.play(.select)
                    }
                    guard await self.wait(length) else { return }
                }
            }
            self.climbRarity = self.bestRarity
            self.burst()
        }
    }

    func burst() {
        burstStart = Date()
        burstLength = short ? LootTiming.burstShort : LootTiming.burstFull
        phase = .burst
        if let clip, !short {
            let rate: Float = Float(min(2.5, max(0.5, (clip.peak - clip.lead) / LootTiming.burstFull)))
            driver.setRate(rate)
            driver.play(rate: rate)
        }
        script?.cancel()
        script = Task { await playOpening() }
    }

    private func wait(_ s: Double) async -> Bool {
        try? await Task.sleep(nanoseconds: UInt64(max(0, s) * 1_000_000_000))
        return !Task.isCancelled
    }

    private func playOpening() async {
        if reduce {
            await playReduced()
            return
        }
        let full: Bool = !short
        let lid: Double = full ? 0.55 : 0.2
        let back: Double = full ? 1.0 : 0.4
        guard await wait(lid) else { return }
        MBHaptics.play(.boxBurst(MBRarity(bestRarity)))
        MBSound.play(.boxBurst)
        guard await wait(back - lid) else { return }
        withAnimation(MBMotion.timed(.easeOut, 0.15)) { chestGone = true }
        if count > 1 {
            await playFan()
            return
        }
        phase = .cardBack
        cardStart = Date()
        withAnimation(MBMotion.reward) { cardIn = true }
        flashBrass += 1
        await playCard(from: back)
    }

    private func playCard(from back: Double) async {
        let full: Bool = !short
        let flipAt: Double = full ? 1.45 : 0.55
        let flipDur: Double = full ? LootTiming.flipFull : LootTiming.flipShort
        if isScan {
            withAnimation(MBMotion.reward) { cardIn = true }
            guard await wait(LootTiming.faceDownFull) else { return }
        } else {
            guard await wait(flipAt - back) else { return }
        }
        phase = .faceUp
        flipped = 1
        guard await wait(flipDur) else { return }
        await land(full: full || isScan)
    }

    private func openNext() {
        let length: Double = holdLength
        holdPhase(.began(at: Date(), duration: length))
        script = Task {
            guard await wait(length) else { return }
            commit()
        }
    }

    private func advanceSequence() async {
        guard auto else { return }
        guard await wait(queue.isEmpty ? LootTiming.beforeSummary : LootTiming.betweenBoxes) else { return }
        if queue.isEmpty { summarize() } else { openNext() }
    }

    private func summarize() {
        script?.cancel()
        guard banked.count > 1 else {
            finished = true
            return
        }
        withAnimation(MBMotion.exit) {
            detailsOn = false
            footerOn = false
            cardIn = false
            bestLifted = false
        }
        let all: [BoxResult] = banked
        arrive(all, completed: bankedDone, banking: false)
        flipped = 0
        script = Task {
            if reduce { await playReduced() } else { await playFan() }
        }
    }

    private func land(full: Bool) async {
        withAnimation(MBMotion.enter) {
            phase = .details
            detailsOn = true
            if !full { footerOn = true }
        }
        if full {
            guard await wait(0.15) else { return }
            figureOn = true
            if goldTotal > 0 { withAnimation(MBMotion.timed(.easeOut, 0.7)) { goldShown = goldTotal } }
            guard await wait(0.25) else { return }
            withAnimation(MBMotion.enter) { footerOn = true }
        } else {
            figureOn = true
            if goldTotal > 0 { withAnimation(MBMotion.timed(.easeOut, 0.7)) { goldShown = goldTotal } }
        }
        await advanceSequence()
    }

    private func playFan() async {
        phase = .fan
        flipped = 0
        cardStart = Date()
        MBHaptics.play(.cardLand)
        guard await wait(0.6) else { return }
        for i in 0..<max(0, entries.count - 1) {
            flipped = i + 1
            guard await wait(LootTiming.fanStep) else { return }
        }
        guard await wait(0.27) else { return }
        withAnimation(MBMotion.enter) { bestLifted = true }
        for _ in 0..<LootTiming.drumTicks {
            MBHaptics.play(.step)
            guard await wait(LootTiming.drumTick) else { return }
        }
        flipped = entries.count
        guard await wait(LootTiming.flipFull) else { return }
        await landFan()
    }

    private func landFan() async {
        withAnimation(MBMotion.enter) {
            phase = .details
            detailsOn = true
            footerOn = true
        }
        pick = entries.last?.id
        finished = true
    }

    private func playReduced() async {
        MBHaptics.play(.boxBurst(MBRarity(bestRarity)))
        MBSound.play(.boxBurst)
        guard await wait(0.15) else { return }
        withAnimation(MBMotion.fade) { chestGone = true; cardIn = true }
        if count > 1 {
            phase = .fan
            flipped = entries.count
            bestLifted = true
            guard await wait(0.2) else { return }
            await landFan()
            return
        }
        phase = .faceUp
        flipped = 1
        guard await wait(0.3) else { return }
        goldShown = goldTotal
        figureOn = true
        withAnimation(MBMotion.fade) {
            phase = .details
            detailsOn = true
            footerOn = true
        }
        await advanceSequence()
    }

    func skipAhead() {
        guard !reduce else { return }
        switch phase {
        case .cardBack where count == 1:
            script?.cancel()
            phase = .faceUp
            flipped = 1
            script = Task {
                guard await wait(0.3) else { return }
                await land(full: true)
            }
        case .fan:
            script?.cancel()
            script = Task {
                flipped = max(0, entries.count - 1)
                withAnimation(MBMotion.enter) { bestLifted = true }
                guard await wait(0.4) else { return }
                flipped = entries.count
                guard await wait(LootTiming.flipFull) else { return }
                await landFan()
            }
        default:
            break
        }
    }

    func faceShown(_ index: Int?) {
        let best: Bool = index == nil
        let r: BoxRarity = best ? (entries.last?.rarity ?? bestRarity) : (entries[safe: index ?? 0]?.rarity ?? .common)
        if !best {
            if r == .common { MBHaptics.play(.tick) } else { MBHaptics.play(.boxBurst(MBRarity(r))) }
            return
        }
        guard !revealed else { return }
        revealed = true
        session.acknowledgeOpening()
        lit = true
        flashRarity += 1
        sparkStart = Date()
        switch r {
        case .common: sparkCount = 0
        case .rare: sparkCount = 20
        case .epic: sparkCount = 28
        case .legendary: sparkCount = 36
        }
        if r == .common { MBHaptics.play(.cardLand) } else { MBHaptics.play(.boxBurst(MBRarity(r))) }
        switch r {
        case .common:
            MBSound.play(.toast)
        case .rare:
            MBSound.play(.reward)
        case .epic:
            MBSound.play(.reward)
            later(0.15) { MBSound.play(.figureLand) }
        case .legendary:
            MBSound.play(.reward)
            later(0.15) { MBSound.play(.momentRise) }
        }
    }

    private func later(_ s: Double, _ work: @escaping @MainActor () -> Void) {
        Task {
            try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000))
            work()
        }
    }

    func fail(_ text: String?) {
        problem = text ?? "The box did not open. Nothing was taken."
        phase = .failed
        driver.pause()
        MBHaptics.play(.refuse)
        MBSound.play(.refuse)
    }

    func retry() {
        problem = nil
        phase = .ready
        driver.rewind(over: 0.2)
        if auto { openNext() }
    }

    private func prepareNext() {
        script?.cancel()
        opened += 1
        results = []
        entries = []
        rest = []
        pieces = []
        pick = nil
        flipped = 0
        burstStart = nil
        cardStart = nil
        revealed = false
        problem = nil
        withAnimation(MBMotion.exit) {
            cardIn = false
            lit = false
            detailsOn = false
            footerOn = false
            bestLifted = false
            chestGone = false
        }
        figureOn = false
        goldShown = 0
        sparkStart = nil
        climbRarity = nil
        climb?.cancel()
        if let next = queue.current { kind = next }
        if sequenced || count == 10 { count = sequenced ? 1 : 10 }
    }

    func skipToEnd() {
        guard sequenced, !queue.isEmpty, !skipping else { return }
        skipping = true
        script?.cancel()
        climb?.cancel()
        withAnimation(MBMotion.exit) {
            detailsOn = false
            footerOn = false
            cardIn = false
        }
        phase = .waiting
        Task {
            while session.isOpening { try? await Task.sleep(nanoseconds: 50_000_000) }
            var more: [BoxResult] = []
            var done: [ArtifactCollection] = bankedDone
            if let late = session.pendingOpening {
                session.acknowledgeOpening()
                more.append(contentsOf: late.results)
                done.append(contentsOf: late.completed)
                queue.advance(by: late.results.count)
            }
            while let lot = queue.batch(limit: 10) {
                let n: Int = min(lot.count, session.state.count(lot.kind))
                guard n > 0, let out = await session.openBoxes(lot.kind, count: n, paidBoxesAllowed: StoreGate.paidBoxesAllowed) else { break }
                session.acknowledgeOpening()
                more.append(contentsOf: out.results)
                done.append(contentsOf: out.completed)
                queue.advance(by: out.results.count)
            }
            queue.advance(by: queue.remaining)
            skipping = false
            guard !more.isEmpty else {
                fail(session.problem)
                return
            }
            banked.append(contentsOf: more)
            bankedDone = done
            arrive(banked, completed: done, banking: false)
            count = banked.count
            flipped = 0
            bestLifted = false
            withAnimation(MBMotion.timed(.easeOut, 0.15)) { chestGone = true }
            script = Task {
                if reduce { await playReduced() } else { await playFan() }
            }
        }
    }

    func claim(_ c: ArtifactCollection) {
        guard !claimed.contains(c.id) else { return }
        claimed.insert(c.id)
        SeasonModel.shared.grantOwned(c.rewardID)
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

struct BoxStage: View {
    var request: BoxStageRequest
    var close: () -> Void
    @State private var model: BoxStageModel
    @State private var opacity: Double = 0
    @State private var showShort = false
    @State private var showPacks = false
    @Environment(GameStore.self) private var store
    @Environment(\.mbMotion) private var motion
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    private let session = StoreSession.shared

    init(request: BoxStageRequest, close: @escaping () -> Void) {
        self.request = request
        self.close = close
        _model = State(initialValue: BoxStageModel(request: request))
    }

    private var fade: Double { reduceMotion ? 0.15 : 0.25 }
    private var calm: Bool { motion.reduceMotion || motion.lowPower }
    private var canClose: Bool { !model.running && (model.phase == .ready || model.phase == .details || model.phase == .failed) }

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            let side: CGFloat = min(g.size.width - 64, 300)
            ZStack {
                MB.groundDeep.ignoresSafeArea()
                if !calm { MBGoldDust(layer: .far).ignoresSafeArea() }
                VStack(spacing: 0) {
                    header
                    Spacer(minLength: 0)
                }
                pallet(side: side)
                    .position(x: 36 + MB.Space.page, y: g.size.height * 0.42 - side / 2 + 20)
                area(g, side: side)
                    .position(x: g.size.width / 2, y: g.size.height * (model.entries.count > 1 ? 0.40 : 0.42))
                caption
                    .position(x: g.size.width / 2, y: g.size.height * 0.42 + side / 2 + 28)
                details(g, side: side)
                VStack { Spacer(); footer.padding(.horizontal, MB.Space.stageSide).padding(.bottom, MB.Space.stageFoot) }
            }
            .contentShape(Rectangle())
            .onTapGesture { model.skipAhead() }
        }
        .opacity(opacity)
        .onAppear {
            model.calm = calm
            model.reduce = motion.reduceMotion
            store.events.beginTask("boxStage")
            withAnimation(MBMotion.timed(.easeOut, fade)) { opacity = 1 }
            model.begin()
        }
        .onDisappear {
            model.cancelAll()
            store.events.endTask("boxStage")
        }
        .onChange(of: model.needsGold) { _, short in
            guard short else { return }
            model.needsGold = false
            leave { }
        }
        .onChange(of: model.leaveRequested) { _, now in
            guard now else { return }
            leave { }
        }
        .mbSheet(isPresented: $showShort, title: "Not enough gold", detent: .fit) {
            ShortOfGoldCard(needed: model.plan.cost, onPacks: { showShort = false; showPacks = true })
        }
        .environment(\.rewardPlaceOpener, { (place: RewardPlace) in
            leave {
                switch place {
                case .cabinet: store.push(.cabinet)
                case .wardrobe: store.push(.customise)
                case .wallet, .bank, .pass: store.open(place)
                }
            }
        })
    }

    private func leave(_ then: @escaping () -> Void) {
        withAnimation(MBMotion.timed(.easeOut, fade)) { opacity = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + fade) {
            close()
            then()
        }
    }

    private var header: some View {
        HStack {
            MBRoundButton(icon: .close, label: "Close") { leave { } }
                .opacity(canClose ? 1 : 0)
                .allowsHitTesting(canClose)
            Spacer()
            Text(headerLine).mbText(.micro, color: MB.inkFaint)
            Spacer()
            MBGoldPill(id: "box", showsPlus: false)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.snug)
    }

    private var headerLine: String {
        if model.sequenced, model.finished { return model.queue.total == 1 ? "1 box" : "\(model.queue.total) boxes" }
        if model.sequenced { return "Box \(min(model.queue.total, model.opened + 1)) of \(model.queue.total)" }
        return model.kind.title
    }

    @ViewBuilder private func pallet(side: CGFloat) -> some View {
        if model.sequenced {
            let copies: Int = min(5, model.queue.remaining)
            ZStack(alignment: .topTrailing) {
                ForEach(0..<copies, id: \.self) { (i: Int) in
                    BoxPicture(kind: model.kind, size: 36)
                        .offset(y: CGFloat(i) * -4)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                if copies > 0 {
                    MBBadge(count: model.queue.remaining).offset(x: 8, y: CGFloat(copies - 1) * -4 - 8)
                }
            }
            .frame(width: 44, height: 60, alignment: .bottom)
            .animation(MBMotion.exit, value: copies)
            .accessibilityLabel("\(model.queue.remaining) boxes left")
        }
    }

    @ViewBuilder private func area(_ g: GeometryProxy, side: CGFloat) -> some View {
        ZStack {
            if model.chestActive {
                TimelineView(.animation(minimumInterval: 1.0 / 120.0, paused: !model.chestActive)) { (tl: TimelineViewDefaultContext) in
                    BoxShake(kind: model.kind, pulse: model.pulse(at: tl.date), tone: model.burstTone, glow: model.glow, t: tl.date.timeIntervalSince(model.appeared),
                             clip: model.clip, driver: model.driver, calm: calm, side: side)
                }
                .transition(.opacity)
            }
            if model.entries.count > 1, model.phase == .fan || model.phase == .details {
                BoxFan(entries: model.entries, flipped: model.flipped, bestLifted: model.bestLifted, pick: $model.pick,
                       onBestFace: { model.faceShown(nil) }, onFace: { (i: Int) in model.faceShown(i) })
                    .frame(width: g.size.width, height: 220)
            } else if model.single, model.phase == .cardBack || model.phase == .faceUp || model.phase == .details, let e = model.entries.first {
                card(e, side: side)
            }
        }
        .frame(width: model.entries.count > 1 ? g.size.width : side, height: model.entries.count > 1 ? 220 : side)
    }

    private func card(_ e: HaulEntry, side: CGFloat) -> some View {
        let width: CGFloat = min(side * 0.6, 180)
        let rarity: MBRarity = MBRarity(e.rarity)
        let tint: Color = model.lit ? rarity.vivid : MB.brassHi
        return ZStack {
            LootMist(color: tint, amount: 0.9, side: side)
            if model.lit, rarity >= .epic, !calm {
                MBRays().frame(width: side, height: side).opacity(0.8).transition(.opacity)
            }
            LootFlipCard(entry: e, faceUp: model.flipped > 0, width: width, duration: model.short ? LootTiming.flipShort : LootTiming.flipFull,
                         onFace: { model.faceShown(nil) })
                .scaleEffect(model.cardIn ? 1 : 0.3)
                .opacity(model.cardIn ? 1 : 0)
            if !calm {
                ForEach([model.flashBrass], id: \.self) { (n: Int) in
                    if n > 0 { LootFlash(color: MB.brassHi).id("b\(n)") }
                }
                ForEach([model.flashRarity], id: \.self) { (n: Int) in
                    if n > 0 { LootFlash(color: rarity.vivid).id("r\(n)") }
                }
                if let at = model.sparkStart, model.sparkCount > 0 {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { (tl: TimelineViewDefaultContext) in
                        let t: Double = tl.date.timeIntervalSince(at)
                        LootSparks(t: t, rise: max(0, 1 - t / 0.5), color: rarity.vivid, count: model.sparkCount,
                                   center: CGPoint(x: side / 2, y: side / 2), reach: side * 0.5)
                    }
                    .frame(width: side, height: side)
                }
            }
        }
        .frame(width: side, height: side)
    }

    @ViewBuilder private var caption: some View {
        switch model.phase {
        case .ready: Text("Hold to open").mbText(.caption, color: MB.inkSoft)
        case .waiting where model.slow: Text("Opening").mbText(.caption, color: MB.inkSoft).transition(.opacity)
        case .failed: Text(model.problem ?? "").mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center).padding(.horizontal, MB.Space.page)
        default: EmptyView()
        }
    }

    @ViewBuilder private func details(_ g: GeometryProxy, side: CGFloat) -> some View {
        if model.detailsOn, model.phase == .details {
            if model.single, let r = model.results.first, let entry = model.entries.first {
                single(r, entry)
                    .frame(maxWidth: .infinity)
                    .position(x: g.size.width / 2, y: g.size.height * 0.42 + side / 2 + 130)
                    .transition(.opacity.combined(with: .offset(y: 10)))
            } else if model.entries.count > 1 {
                let top: CGFloat = g.size.height * 0.40 + 120
                let room: CGFloat = max(120, g.size.height - top - 190)
                ScrollView {
                    VStack(spacing: MB.Space.s) {
                        BoxHaulPanel(entry: model.entries.first { (e: HaulEntry) -> Bool in e.id == model.pick }, summary: model.summary,
                                     rest: model.rest, pieces: model.pieces, desk: model.desk)
                        collections
                    }
                    .padding(.horizontal, MB.Space.page)
                }
                .frame(height: room)
                .position(x: g.size.width / 2, y: top + room / 2)
                .transition(.opacity.combined(with: .offset(y: 10)))
            }
        }
    }

    private func single(_ r: BoxResult, _ entry: HaulEntry) -> some View {
        let rarity: MBRarity = MBRarity(r.rarity)
        return VStack(spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.xs) {
                Text(r.rarity.title)
                    .mbText(.pill, color: rarity.ink)
                    .padding(.horizontal, MB.Space.s)
                    .padding(.vertical, MB.Space.xxs)
                    .background(Capsule().fill(rarity.vivid))
                if !extra(r).isEmpty { Text(extra(r)).mbText(.caption, color: MB.inkSoft) }
            }
            Text(entry.title).mbText(.screenTitle)
            Text(Unlockable(r).kindLine).mbText(.caption, color: MB.inkSoft)
            figure(r)
            prizeActions(r)
            if r.guaranteed { Text("This was your guaranteed rare.").mbText(.caption, color: MB.brass) }
            collections
        }
        .padding(.horizontal, MB.Space.page)
    }

    @ViewBuilder private func figure(_ r: BoxResult) -> some View {
        switch r.content {
        case .gold:
            HStack(spacing: MB.Space.xs) {
                MBIconView(.coin, size: 18, color: MB.brass)
                Text(model.goldShown.formatted()).mbText(.cardFigure).contentTransition(.numericText())
            }
        case .money(let amount):
            VStack(spacing: MB.Space.xxs) {
                if model.figureOn {
                    MBRollingFigure(value: Double(amount), format: { (v: Double) -> String in session.money(Int(v)) }, start: .zero, duration: 0.7)
                        .mbText(.cardFigure)
                }
                Text("Paid into your personal account.").mbText(.caption, color: MB.inkSoft)
            }
        default:
            EmptyView()
        }
    }

    private func extra(_ r: BoxResult) -> String {
        switch r.content {
        case .artifact(let item): return ArtifactCatalog.label(item)
        case .cosmetic: return "New"
        case .gold(_, let doubled): return doubled ? "Doubled" : ""
        case .money: return ""
        }
    }

    private func prizeActions(_ r: BoxResult) -> some View {
        VStack(spacing: MB.Space.xs) {
            if case .artifact(let piece) = r.content {
                if model.desk.fates[piece.id] == nil { RewardUseBar(item: Unlockable(r)) }
                PieceActions(item: piece, desk: model.desk)
            } else {
                RewardUseBar(item: Unlockable(r))
            }
        }
        .frame(maxWidth: 320)
    }

    @ViewBuilder private var collections: some View {
        ForEach(model.completed, id: \.id) { (c: ArtifactCollection) in
            HStack {
                Text("Collection complete: \(c.name)").mbText(.caption, color: MB.gain)
                Button { model.claim(c) } label: { Text(model.claimed.contains(c.id) ? "Claimed" : "Claim") }
                    .buttonStyle(MBQuietButtonStyle())
                    .disabled(model.claimed.contains(c.id))
            }
        }
    }

    private var showHold: Bool {
        switch model.phase {
        case .ready, .holding, .waiting: return !(model.sequenced && model.queue.remaining == 0 && model.opened > 0)
        case .details: return model.footerOn && !(model.sequenced && model.queue.remaining == 0)
        default: return false
        }
    }

    @ViewBuilder private var footer: some View {
        VStack(spacing: MB.Space.s) {
            if model.phase == .failed {
                Button { model.retry() } label: { Text("Try again").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                Button { leave { } } label: { Text("Close") }
                    .buttonStyle(MBQuietButtonStyle())
            } else if model.running {
                if model.queue.remaining > 0, !model.skipping {
                    Button { model.skipToEnd() } label: { Text("Skip to the summary").frame(maxWidth: .infinity) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .accessibilityIdentifier("box-skip")
                }
            } else if model.phase == .details, model.footerOn, model.plan.needsGold, !model.sequenced {
                Button { showShort = true } label: { Text("Get gold").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                Button { leave { } } label: { Text("Done") }
                    .buttonStyle(MBQuietButtonStyle())
            } else {
                if showHold {
                    MBHoldButton(title: holdTitle, doneTitle: "Opening", tone: .gold, duration: model.holdLength, identifier: "box-hold",
                                 riseSound: .boxBuild, landSound: nil, onPhase: model.holdPhase, action: model.commit)
                }
                if model.phase == .details, model.footerOn {
                    if model.sequenced, model.queue.remaining == 0 {
                        let stock: Int = session.state.count(model.kind)
                        if stock > 0 { Text("\(stock) left in your stock.").mbText(.caption, color: MB.inkSoft) }
                    }
                    Button { leave { } } label: { Text("Done") }
                        .buttonStyle(MBQuietButtonStyle())
                    if model.sequenced, model.queue.remaining > 0 {
                        Button { model.skipToEnd() } label: { Text("Skip to the end (\(model.queue.remaining) more)") }
                            .buttonStyle(MBQuietButtonStyle())
                    }
                }
            }
        }
    }

    private var holdTitle: String {
        if model.opened == 0 && model.phase != .details { return "Hold to open" + priceSuffix }
        let stock: Int = session.state.count(model.kind)
        if model.isScan { return "Hold to scan the next box" }
        if model.sequenced { return "Hold to open the next box (\(model.queue.remaining) left)" }
        if model.count == 10 { return "Hold to open 10 more · " + StoreText.gold(model.kind.price * 10) }
        if stock > 0 { return "Hold to open another (\(stock) in stock)" }
        return "Hold to open another · " + StoreText.gold(model.kind.price)
    }

    private var priceSuffix: String {
        let cost: Int = model.plan.cost
        return cost > 0 ? " · " + StoreText.gold(cost) : ""
    }
}
