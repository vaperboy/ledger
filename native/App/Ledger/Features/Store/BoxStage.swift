import SwiftUI
import Countries
import Businesses
import Simulation

enum BoxStageRequest: Identifiable, Equatable {
    static func == (a: BoxStageRequest, b: BoxStageRequest) -> Bool { a.id == b.id }

    case open(BoxKind, count: Int)
    case resume(BoxOpening)
    case scanned(BoxKind)
    case all(BoxQueue)

    var id: String {
        switch self {
        case .open(let k, let n): return "open.\(k.rawValue).\(n)"
        case .resume: return "resume"
        case .scanned(let k): return "scanned.\(k.rawValue)"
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
            .purchasePages(inCover: true)
            .accountPage(inCover: true)
            .presentationBackground(MBStoreTone.revealGround)
        }
        .modifier(PurchaseCoverCount(up: request.wrappedValue != nil))
    }
}

@MainActor @Observable
final class BoxStageModel {
    enum Phase: Equatable { case waiting, reveal, shown, failed }

    static let answerLimit: Double = 12

    let request: BoxStageRequest
    private(set) var kind: BoxKind
    private(set) var count: Int
    private(set) var phase: Phase = .waiting
    private(set) var waitStart: Date?
    private(set) var revealStart: Date?
    private(set) var cinema = BoxCinema(rarity: .common)
    private(set) var results: [BoxResult] = []
    private(set) var completed: [ArtifactCollection] = []
    private(set) var entries: [HaulEntry] = []
    private(set) var grouped: [HaulEntry] = []
    private(set) var pieces: [ArtifactItem] = []
    private(set) var summary = ""
    private(set) var flipped = 0
    private(set) var bestLifted = false
    private(set) var fanOn = false
    private(set) var problem: String?
    private(set) var claimed: Set<String> = []
    private(set) var openings = 0
    private(set) var rounds = 0
    private var filmReady = false
    private(set) var answerAt: Date?
    var pick: String?
    var reduce = false
    let desk = PieceDesk()
    private var script: Task<Void, Never>?
    private var watchdog: Task<Void, Never>?
    private var skipAsked = false
    private var landed = false
    private var fetch: (@MainActor () async -> BoxOpening?)?
    private let session = StoreSession.shared

    init(request: BoxStageRequest) {
        self.request = request
        switch request {
        case .open(let k, let n): kind = k; count = n
        case .resume(let o): kind = o.kind; count = o.results.count
        case .scanned(let k): kind = k; count = 1
        case .all(let q): kind = q.current ?? .free; count = q.total
        }
    }

    var filmURL: URL? { BoxOpenFilmFile.url(kind) }
    var filmStill: String? { BoxOpenFilmFile.still(kind) }
    var filmProfile: BoxFilmProfile? { BoxFilmProfile.of(BoxPicture.name(kind)) }
    var filming: Bool { !reduce && filmURL != nil && filmStill != nil && filmProfile != nil }
    var filmPlan: BoxFilmPlan { BoxFilmPlan(price: kind.price, lid: filmProfile?.lid ?? 1) }
    var lead: Double { filming ? filmPlan.lead : 0.55 }

    var multi: Bool { entries.count > 1 }
    var single: Bool { results.count == 1 }
    var best: BoxRarity { results.map(\.rarity).max() ?? .common }
    var moving: Bool { phase == .reveal || (phase == .waiting && waitStart != nil) }
    var canClose: Bool { phase == .shown || phase == .failed }
    var showsHeader: Bool { canClose }
    var isAll: Bool { if case .all = request { return true } else { return false } }

    var again: BoxAgain {
        switch request {
        case .scanned, .all: return .none
        case .open, .resume:
            return Self.again(kind: kind, count: count, stock: session.state.count(kind), gold: session.available, paidAllowed: StoreGate.paidBoxesAllowed)
        }
    }

    static func again(kind: BoxKind, count: Int, stock: Int, gold: Int, paidAllowed: Bool) -> BoxAgain {
        if kind.isPaid && !paidAllowed { return .none }
        return BoxAgain.next(after: count, stock: stock, gold: gold, price: kind.price)
    }

    func frame(at date: Date) -> BoxCinema.Frame {
        switch phase {
        case .waiting:
            let w: Double = waitStart.map { (s: Date) -> Double in MBMotion.elapsed(date, since: s) } ?? 0
            let calming: Double = answerAt.map { (a: Date) -> Double in max(0, MBMotion.elapsed(date, since: a)) / BoxCinema.settle } ?? 0
            return BoxCinema.waiting(w, reduced: reduce, lead: lead, calming: calming)
        case .reveal: return cinema.frame(revealStart.map { (s: Date) -> Double in MBMotion.elapsed(date, since: s) } ?? 0)
        case .shown: return cinema.frame(.greatestFiniteMagnitude / 4)
        case .failed: return BoxCinema.Frame()
        }
    }

    func begin() {
        switch request {
        case .resume(let o):
            reveal(o.results, completed: o.completed)
        case .scanned(let k):
            start { [session] in await session.buyScan(k) }
        case .open(let k, let n):
            start { [weak self] in await self?.opening(k, count: n) }
        case .all(let q):
            start { [weak self] in await self?.openAll(q) }
        }
    }

    func cancelAll() {
        script?.cancel()
        watchdog?.cancel()
    }

    private func start(_ work: @escaping @MainActor () async -> BoxOpening?) {
        fetch = work
        script?.cancel()
        watchdog?.cancel()
        phase = .waiting
        problem = nil
        skipAsked = false
        answerAt = nil
        rounds += 1
        waitStart = Date()
        MBSound.play(.boxBuild)
        MBHaptics.play(.step)
        let began: Date = Date()
        let half: Double = lead * 0.5
        Task { [weak self] in
            await MBMotion.sleep(half)
            guard let self, self.phase == .waiting, !self.reduce else { return }
            MBHaptics.play(.tick)
        }
        watchdog = Task { [weak self] in
            await MBMotion.sleep(Self.answerLimit)
            guard !Task.isCancelled, let self, self.phase == .waiting else { return }
            self.fail("No answer from the Store yet. If the box opened, it shows the next time you visit this box.")
        }
        script = Task { [weak self] in
            let out: BoxOpening? = await work()
            guard !Task.isCancelled, let self, self.phase == .waiting else { return }
            self.watchdog?.cancel()
            guard let out, !out.results.isEmpty else {
                self.fail(self.session.problem)
                return
            }
            let rest: Double = self.lead - MBMotion.elapsed(Date(), since: began)
            if rest > 0, !self.reduce, !self.skipAsked { await MBMotion.sleep(rest) }
            guard !Task.isCancelled, self.phase == .waiting else { return }
            if self.filming, !self.skipAsked {
                self.answerAt = Date()
                await MBMotion.sleep(BoxCinema.settle)
                guard !Task.isCancelled, self.phase == .waiting else { return }
            }
            self.reveal(out.results, completed: out.completed)
        }
    }

    private func opening(_ asked: BoxKind, count n: Int) async -> BoxOpening? {
        if let late = session.pendingOpening { return late }
        return await session.openBoxes(asked, count: n, paidBoxesAllowed: StoreGate.paidBoxesAllowed)
    }

    private func openAll(_ start: BoxQueue) async -> BoxOpening? {
        var queue: BoxQueue = start
        var found: [BoxResult] = []
        var done: [ArtifactCollection] = []
        if let late = session.pendingOpening {
            session.acknowledgeOpening()
            found += late.results
            done += late.completed
            queue.advance(by: late.results.count)
        }
        while let lot = queue.batch(limit: 10) {
            let n: Int = min(lot.count, session.state.count(lot.kind))
            guard n > 0 else {
                queue.advance(by: lot.count)
                continue
            }
            guard let out = await session.openBoxes(lot.kind, count: n, paidBoxesAllowed: StoreGate.paidBoxesAllowed) else { break }
            session.acknowledgeOpening()
            found += out.results
            done += out.completed
            queue.advance(by: lot.count)
        }
        guard !found.isEmpty else { return nil }
        return BoxOpening(kind: start.current ?? kind, results: found, state: session.state, completed: done)
    }

    func reveal(_ list: [BoxResult], completed done: [ArtifactCollection]) {
        session.acknowledgeOpening()
        script?.cancel()
        watchdog?.cancel()
        results = list
        completed = done
        let order: [BoxResult] = list.enumerated().sorted { (a: (offset: Int, element: BoxResult), b: (offset: Int, element: BoxResult)) -> Bool in
            if a.element.rarity.rank != b.element.rarity.rank { return a.element.rarity.rank < b.element.rarity.rank }
            return a.offset < b.offset
        }.map(\.element)
        entries = Array(order.suffix(10)).compactMap { (r: BoxResult) -> HaulEntry? in HaulEntry.group([r]).first }
        grouped = HaulEntry.group(list)
        pieces = list.compactMap { (r: BoxResult) -> ArtifactItem? in
            if case .artifact(let item) = r.content { return item } else { return nil }
        }
        summary = Self.summary(list)
        if !isAll { count = list.count }
        pick = nil
        flipped = 0
        bestLifted = false
        fanOn = false
        landed = false
        openings += 1
        cinema = BoxCinema(rarity: best, reduced: reduce, filmLead: filming ? filmPlan.filmLead : nil)
        let waitsForFilm: Bool = filming && !skipAsked
        revealStart = waitsForFilm ? nil : Date()
        filmReady = false
        phase = .reveal
        if skipAsked {
            skip()
            return
        }
        script = Task { [weak self] in
            if waitsForFilm {
                var waited: Double = 0
                while let me = self, !me.filmReady, waited < 1.5 {
                    await MBMotion.sleep(0.03)
                    waited += 0.03
                }
                guard !Task.isCancelled, let me = self else { return }
                me.revealStart = Date()
            }
            await self?.play()
        }
    }

    private func play() async {
        let c: BoxCinema = cinema
        if c.reduced {
            burstCue()
            await MBMotion.sleep(c.length)
            guard !Task.isCancelled else { return }
            land()
            return
        }
        if best >= .epic || c.filmLead != nil {
            await MBMotion.sleep(c.burstAt * 0.5)
            guard !Task.isCancelled else { return }
            MBHaptics.play(.step)
            await MBMotion.sleep(c.burstAt * 0.5)
        } else {
            await MBMotion.sleep(c.burstAt)
        }
        guard !Task.isCancelled else { return }
        burstCue()
        if multi {
            await MBMotion.sleep(0.35)
            guard !Task.isCancelled else { return }
            withAnimation(MBMotion.enter) { fanOn = true }
            await MBMotion.sleep(0.3)
            for i in 0..<max(0, entries.count - 1) {
                guard !Task.isCancelled else { return }
                flipped = i + 1
                let r: BoxRarity = entries[i].rarity
                MBHaptics.play(r == .common ? .tick : .boxBurst(MBRarity(r)))
                await MBMotion.sleep(0.12)
            }
            guard !Task.isCancelled else { return }
            withAnimation(MBMotion.enter) { bestLifted = true }
            await MBMotion.sleep(0.35)
            guard !Task.isCancelled else { return }
            flipped = entries.count
            await MBMotion.sleep(0.5)
        } else {
            await MBMotion.sleep(c.landAt - c.burstAt)
        }
        guard !Task.isCancelled else { return }
        land()
    }

    private func burstCue() {
        MBHaptics.play(.boxBurst(MBRarity(best)))
        MBSound.play(.boxBurst)
    }

    func filmArrived() { filmReady = true }

    func skip() {
        switch phase {
        case .waiting:
            skipAsked = true
        case .reveal:
            script?.cancel()
            revealStart = .distantPast
            if multi { fanOn = true }
            land()
        case .shown, .failed:
            break
        }
    }

    private func land() {
        guard !landed else { return }
        landed = true
        flipped = entries.count
        bestLifted = true
        if multi {
            fanOn = true
            pick = entries.last?.id
        }
        phase = .shown
        let r: BoxRarity = best
        MBHaptics.play(r == .common ? .cardLand : .boxBurst(MBRarity(r)))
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
            await MBMotion.sleep(s)
            work()
        }
    }

    func openAgain() {
        let offer: BoxAgain = again
        guard offer.canOpen else { return }
        let k: BoxKind = kind
        let n: Int = offer.count
        count = n
        results = []
        entries = []
        grouped = []
        pieces = []
        pick = nil
        revealStart = nil
        start { [weak self] in await self?.opening(k, count: n) }
    }

    func retry() {
        guard let fetch else { return }
        start(fetch)
    }

    func fail(_ text: String?) {
        script?.cancel()
        watchdog?.cancel()
        problem = text ?? "The box did not open. Nothing was taken."
        phase = .failed
        MBHaptics.play(.refuse)
        MBSound.play(.refuse)
    }

    func claim(_ c: ArtifactCollection) {
        guard !claimed.contains(c.id) else { return }
        claimed.insert(c.id)
        SeasonModel.shared.own(c.rewardID)
    }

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
}

struct BoxStage: View {
    var request: BoxStageRequest
    var close: () -> Void
    @State private var model: BoxStageModel
    @State private var opacity: Double = 0
    @State private var showShort = false
    @State private var prizeAt = 0
    @State private var showsAll = false
    @Environment(GameStore.self) private var store
    @Environment(\.mbMotion) private var motion
    private let session = StoreSession.shared

    init(request: BoxStageRequest, close: @escaping () -> Void) {
        self.request = request
        self.close = close
        _model = State(initialValue: BoxStageModel(request: request))
    }

    private var calm: Bool { motion.reduceMotion || motion.lowPower }
    private var fade: Double { motion.reduceMotion ? 0.15 : 0.25 }

    private var filmPlayback: BoxFilmPlayback? {
        guard model.filming, model.phase == .reveal, let url = model.filmURL, let profile = model.filmProfile else { return nil }
        return BoxFilmPlayback(url: url, rate: model.filmPlan.rate, lid: profile.lid, back: profile.back, tint: BoxFilmGrade.tint(model.best))
    }

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            let side: CGFloat = min(g.size.width - MB.Space.page * 2, 300, g.size.height * 0.38)
            ZStack {
                MBStoreTone.revealGround.ignoresSafeArea()
                if !calm { MBGoldDust(layer: .far).ignoresSafeArea().allowsHitTesting(false) }
                VStack(spacing: 0) {
                    header
                    stage(width: g.size.width, side: side)
                    details
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    footer
                        .padding(.horizontal, MB.Space.stageSide)
                        .padding(.bottom, MB.Space.l)
                }
            }
        }
        .opacity(opacity)
        .onAppear {
            model.reduce = calm
            store.events.beginTask("boxStage")
            withAnimation(MBMotion.reveal) { opacity = 1 }
            model.begin()
        }
        .onDisappear {
            model.cancelAll()
            store.events.endTask("boxStage")
        }
        .onChange(of: model.openings) { _, _ in
            prizeAt = 0
            showsAll = false
        }
        .onChange(of: model.phase) { _, now in
            if now == .shown, !model.single, let first = model.grouped.first { model.pick = first.id }
        }
        .mbSheet(isPresented: $showShort, title: "Not enough gold", detent: .page) {
            ShortOfGoldCard(needed: model.again.cost, art: BoxPicture.name(model.kind), what: model.kind.title, onPacks: { showShort = false; leave { store.openStoreGold() } })
        }
        .mbPopupHost()
        .environment(\.rewardPlaceOpener, { (place: RewardPlace) in
            leave {
                switch place {
                case .shelf: store.openProfile()
                case .wardrobe: store.push(.customise)
                case .wallet, .bank, .pass: store.open(place)
                }
            }
        })
    }

    private func leave(_ then: @escaping () -> Void) {
        withAnimation(MBMotion.reveal) { opacity = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + fade) {
            close()
            then()
        }
    }

    private var header: some View {
        HStack {
            MBRoundButton(icon: .close, label: "Close") { leave { } }
                .opacity(crossShown ? 1 : 0)
                .allowsHitTesting(crossShown)
                .accessibilityHidden(true, isEnabled: !crossShown)
            Spacer()
            Text(headerLine).storeText(model.phase == .shown ? .section : .note, model.phase == .shown ? MBStoreTone.ink : MBStoreTone.faint)
                .lineLimit(1).minimumScaleFactor(0.7)
                .opacity(model.showsHeader ? 1 : 0)
            Spacer()
            MBGoldPill(id: "box", showsPlus: false)
                .opacity(pillShown ? 1 : 0)
                .allowsHitTesting(pillShown)
                .accessibilityHidden(true, isEnabled: !pillShown)
        }
        .animation(MBMotion.timed(.easeOut, MBMotion.short), value: model.showsHeader)
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.snug)
    }

    private var crossShown: Bool { model.canClose && model.phase != .shown }

    private var pillShown: Bool { model.showsHeader && model.phase != .shown }

    private var headerLine: String {
        if model.phase == .shown { return BoxWords.opened(model.count, model.kind, mixed: model.isAll) }
        if model.isAll { return model.count == 1 ? "1 box" : "\(model.count) boxes" }
        if model.count > 1 { return "\(model.count) × " + model.kind.title }
        return model.kind.title
    }

    private func stage(width: CGFloat, side: CGFloat) -> some View {
        let tone: Color = model.phase == .waiting ? MB.brass : MBRarity(model.best).vivid
        let worn: SeasonReward? = revealed
        return ZStack {
            if model.phase == .shown {
                burst(tone, width: width, side: side)
            }
            scene(tone, width: width, side: side, entry: model.multi || worn != nil ? nil : model.entries.first)
                .offset(y: worn == nil ? 0 : side * 0.3)
            if let worn {
                wearing(worn, width: width, side: side)
                    .transition(.opacity)
            }
            if model.multi, model.fanOn {
                BoxFan(entries: model.entries, flipped: model.flipped, bestLifted: model.bestLifted, pick: $model.pick)
                    .frame(width: width, height: 220)
                    .allowsHitTesting(model.phase == .shown)
                    .transition(.opacity)
            }
        }
        .frame(width: width, height: side * 1.3)
        .contentShape(Rectangle())
        .onTapGesture { model.skip() }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Skip") { model.skip() }
    }

    private func burst(_ tone: Color, width: CGFloat, side: CGFloat) -> some View {
        ZStack {
            MBStoreRays(color: tone, size: side * 3, strength: 0.6)
            RadialGradient(colors: [tone.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: side * 0.95)
        }
        .frame(width: width, height: side * 1.3)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func scene(_ tone: Color, width: CGFloat, side: CGFloat, entry: HaulEntry?) -> some View {
        let square: CGFloat = min(width, side * 1.3)
        let playback: BoxFilmPlayback? = filmPlayback
        return TimelineView(.animation(paused: !model.moving)) { (tl: TimelineViewDefaultContext) in
            BoxScene(kind: model.kind, frame: model.frame(at: tl.date), cinema: model.cinema, tone: tone,
                     entry: entry, side: side, calm: calm,
                     arrived: { model.filmArrived() }, still: model.filmStill, fit: model.filmProfile, square: square, playback: playback, rounds: model.rounds)
        }
        .frame(width: width, height: side * 1.3)
        .allowsHitTesting(false)
    }

    private func wearing(_ worn: SeasonReward, width: CGFloat, side: CGFloat) -> some View {
        let figure: CGFloat = min(side, width - MB.Space.xxl) * 0.9
        return VStack(spacing: MB.Space.xs) {
            Text(MBRarity(model.best).title).storeText(.title, MBRarity(model.best).color)
                .accessibilityAddTraits(.isHeader)
            prize(worn, figure: figure)
            Spacer(minLength: 0)
        }
        .frame(width: width, height: side * 1.3)
        .allowsHitTesting(false)
    }

    @ViewBuilder private func prize(_ reward: SeasonReward, figure: CGFloat) -> some View {
        if reward.isWearable {
            StorePrizeArt(reward: reward, width: figure, height: figure * AvatarArt.aspect)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.66), .init(color: .clear, location: 0.94)],
                                     startPoint: .top, endPoint: .bottom))
        } else if reward.kind == .bankCard {
            let figures: (balance: String, digits: String) = store.homeCardFigures
            BankCardFace(cardID: reward.id, balance: figures.balance, digits: figures.digits, width: min(figure, 240))
                .padding(.vertical, MB.Space.xl)
        } else if reward.kind == .screenBackground {
            StoreHomeFrame(backgroundID: reward.id, width: figure * 0.55, height: figure * 0.94, ring: MBStoreTone.gold)
        } else {
            StorePrizeArt(reward: reward, width: figure * 0.8, height: figure * 0.8)
        }
    }

    private var revealed: SeasonReward? {
        guard model.phase == .shown, model.single else { return nil }
        return model.entries.first?.cosmetic?.item
    }

    private func wonLine(_ r: BoxResult) -> String {
        if case .cosmetic(let id) = r.content, let set = EventBoxes.currentSet(), set.items.contains(id) {
            return "Yours. It can only be won in " + set.title
        }
        return [Unlockable(r).kindLine, extra(r)].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private var haulTitle: some View {
        VStack(spacing: MB.Space.xxs) {
            Text(BoxWords.got(model.count)).storeText(.title).accessibilityAddTraits(.isHeader)
            Text("The best is " + MBRarity(model.best).title.lowercased() + ".").storeText(.name, MBRarity(model.best).color)
        }
    }

    @ViewBuilder private var details: some View {
        Group {
            switch model.phase {
            case .shown:
                ScrollView {
                    VStack(spacing: MB.Space.s) {
                        if model.single, let r = model.results.first, let entry = model.entries.first {
                            single(r, entry)
                        } else if let entry = current {
                            onePrize(entry)
                        } else {
                            haulTitle
                            BoxHaulPanel(entry: model.entries.first { (e: HaulEntry) -> Bool in e.id == model.pick }, summary: model.summary,
                                         all: model.grouped, pieces: model.pieces, desk: model.desk)
                        }
                        collections
                    }
                    .padding(.horizontal, MB.Space.page)
                    .padding(.top, MB.Space.s)
                }
                .scrollIndicators(.hidden)
                .transition(.opacity.combined(with: .offset(y: 12)))
            case .failed:
                Text(model.problem ?? "")
                    .mbText(.body, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, MB.Space.page)
                    .transition(.opacity)
            case .waiting, .reveal:
                Color.clear
            }
        }
        .animation(MBMotion.enter, value: model.phase)
    }

    private var current: HaulEntry? {
        guard model.phase == .shown, !model.single, !showsAll, prizeAt < model.grouped.count else { return nil }
        return model.grouped[prizeAt]
    }

    private func onePrize(_ e: HaulEntry) -> some View {
        let rarity: MBRarity = MBRarity(e.rarity)
        let total: Int = model.grouped.count
        return VStack(spacing: MB.Space.xs) {
            Text(prizeTitle(e)).storeText(.title).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Text(e.line).storeText(.body, rarity.color).multilineTextAlignment(.center)
            Text(prizeAt == 0 ? "Your best: prize 1 of \(total)." : "Prize \(prizeAt + 1) of \(total).")
                .storeText(.note, MBStoreTone.soft)
            if e.item.map({ model.desk.fates[$0.id] == nil }) ?? true {
                RewardUseBar(item: e.unlockable, showsPlace: e.kind == .artifact).id(e.id)
            }
            if let item = e.item { PieceActions(item: item, desk: model.desk) }
        }
        .frame(maxWidth: 350)
    }

    private func prizeTitle(_ e: HaulEntry) -> String {
        switch e.kind {
        case .gold: return BoxWords.won(StoreText.gold(e.goldTotal))
        case .cash: return BoxWords.won(e.count == 1 ? "a cash prize" : "\(e.count) cash prizes")
        case .cosmetic, .artifact: return BoxWords.yours(e.title)
        }
    }

    private func nextPrize() {
        MBHaptics.play(.tick)
        if prizeAt + 1 < model.grouped.count {
            prizeAt += 1
            model.pick = model.grouped[prizeAt].id
        } else {
            showsAll = true
        }
    }

    private func single(_ r: BoxResult, _ entry: HaulEntry) -> some View {
        let rarity: MBRarity = MBRarity(r.rarity)
        return VStack(spacing: MB.Space.xs) {
            if revealed == nil { Text(rarity.title).storeText(.section, rarity.color) }
            Text(headline(r, entry)).storeText(.title).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
            Text(wonLine(r))
                .storeText(.body, MBStoreTone.soft)
                .multilineTextAlignment(.center)
            figure(r)
            BoxPrizeBar(item: Unlockable(r), piece: entry.item, desk: model.desk, sellLook: revealed?.id, leave: { leave {} })
                .padding(.top, MB.Space.xs)
            if r.guaranteed { Text("This was your guaranteed rare.").mbText(.caption, color: MB.brass) }
        }
    }

    private func headline(_ r: BoxResult, _ entry: HaulEntry) -> String {
        switch r.content {
        case .gold(let g, _): return BoxWords.won(StoreText.gold(g))
        case .money(let amount): return BoxWords.won(session.money(amount))
        case .artifact, .cosmetic: return BoxWords.yours(entry.title)
        }
    }

    @ViewBuilder private func figure(_ r: BoxResult) -> some View {
        switch r.content {
        case .gold(let g, _):
            HStack(spacing: MB.Space.xs) {
                MBIconView(.coin, size: 18, color: MB.brass)
                BoxCountUp(value: g, calm: calm, format: { (v: Int) -> String in v.whole })
                    .mbText(.cardFigure)
            }
        case .money(let amount):
            VStack(spacing: MB.Space.xxs) {
                BoxCountUp(value: amount, calm: calm, format: { (v: Int) -> String in session.money(v) })
                    .mbText(.cardFigure)
                Text("Paid into your account.").mbText(.caption, color: MB.inkSoft)
            }
        case .artifact, .cosmetic:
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

    @ViewBuilder private var footer: some View {
        VStack(spacing: MB.Space.s) {
            switch model.phase {
            case .waiting, .reveal:
                if !model.reduce {
                    Button { model.skip() } label: { Text("Skip") }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("box-skip")
                }
            case .shown:
                if current != nil {
                    Button { nextPrize() } label: { Text(prizeAt + 1 < model.grouped.count ? "Next prize" : "See them all") }
                        .buttonStyle(MBStoreGoldButtonStyle(wide: true))
                        .accessibilityIdentifier("box-next-prize")
                    Button { MBHaptics.play(.tick); showsAll = true } label: { Text("Skip to the end") }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("box-skip-end")
                } else {
                    againButton
                    Button { leave { } } label: { Text("Done") }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("box-done")
                }
            case .failed:
                Button { model.retry() } label: { Text("Try again").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("box-retry")
                Button { leave { } } label: { Text("Close") }
                    .buttonStyle(MBQuietButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .bottom)
    }

    @ViewBuilder private var againButton: some View {
        let offer: BoxAgain = model.again
        switch offer {
        case .fromStock(let n, let left):
            Button { model.openAgain() } label: { Text(n == 1 ? "Open another (\(left) in stock)" : "Open \(n) more (\(left) in stock)").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("box-again")
        case .forGold(let n, let cost):
            Button { model.openAgain() } label: { Text((n == 1 ? "Open another · " : "Open \(n) more · ") + StoreText.gold(cost)).frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("box-again")
        case .needsGold:
            Button { showShort = true } label: { Text("Get gold").frame(maxWidth: .infinity) }
                .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                .accessibilityIdentifier("box-get-gold")
        case .none:
            EmptyView()
        }
    }
}

struct BoxScene: View {
    var kind: BoxKind
    var frame: BoxCinema.Frame
    var cinema: BoxCinema
    var tone: Color
    var entry: HaulEntry?
    var side: CGFloat
    var calm: Bool
    var arrived: () -> Void = {}
    var still: String?
    var fit: BoxFilmProfile?
    var square: CGFloat
    var playback: BoxFilmPlayback?
    var rounds: Int

    private static let cut: CGFloat = 0.44

    var body: some View {
        let f: BoxCinema.Frame = frame
        let art: CGFloat = side * 0.66
        ZStack {
            if cinema.screenFlash, f.flare > 0 {
                RadialGradient(colors: [tone.opacity(0.45 * f.flare), tone.opacity(0)], center: .center, startRadius: 0, endRadius: side * 1.4)
                    .blendMode(.plusLighter)
            }
            RadialGradient(colors: [tone.opacity(0.5 * f.charge), tone.opacity(0)], center: .center, startRadius: 0, endRadius: side * 0.55)
                .frame(width: side * 1.1, height: side * 1.1)
            if cinema.rays, f.burst >= 0 {
                MBRays(turning: !calm)
                    .frame(width: side * 1.3, height: side * 1.3)
                    .opacity(0.8 * BoxCinema.smooth(f.burst / 0.3))
            }
            chest(f, art: art)
            if f.flare > 0.001 {
                RadialGradient(colors: [MB.glint.opacity(0.95 * f.flare), tone.opacity(0.75 * f.flare), tone.opacity(0)],
                               center: .center, startRadius: 0, endRadius: side * 0.5 * CGFloat(f.flareSize))
                    .frame(width: side * 2, height: side * 2)
                    .blendMode(.plusLighter)
                    .offset(y: -art * 0.12)
            }
            if !calm, f.burst >= 0, f.burst < 1.2 {
                LootSparks(t: f.burst, rise: max(0, 1 - f.burst / 1.2), color: tone, count: cinema.sparks,
                           center: CGPoint(x: side * 0.6, y: side * 0.6 - art * 0.12), reach: side * 0.6)
                    .frame(width: side * 1.2, height: side * 1.2)
            }
            if let entry {
                LootCardFront(entry: entry, width: min(side * 0.6, 180), lit: f.landed)
                    .scaleEffect(f.itemScale)
                    .offset(y: side * CGFloat(f.itemY))
                    .opacity(f.item)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func chest(_ f: BoxCinema.Frame, art: CGFloat) -> some View {
        if let still {
            filmChest(f, still: still)
        } else {
            lidChest(f, art: art)
        }
    }

    private func filmChest(_ f: BoxCinema.Frame, still: String) -> some View {
        let filming: Bool = playback != nil
        let gone: Double = filming ? 1 - BoxCinema.smooth((f.burst - 0.7) / 0.5) : 1 - f.boxGone
        let fitScale: CGFloat = CGFloat(fit?.fit ?? 1)
        let shift: CGSize = CGSize(width: -CGFloat((fit?.centre.x ?? 0.5) - 0.5) * fitScale * square, height: -CGFloat((fit?.centre.y ?? 0.5) - 0.5) * fitScale * square)
        return BoxFilmFrame(still: still, square: square, playback: playback, arrived: arrived)
            .id(rounds)
            .scaleEffect(fitScale)
            .offset(shift)
            .rotationEffect(.degrees(filming ? 0 : f.tilt), anchor: .bottom)
            .offset(x: filming ? 0 : CGFloat(f.sway), y: filming ? 0 : -CGFloat(f.hop))
            .opacity(gone)
    }

    private func lidChest(_ f: BoxCinema.Frame, art: CGFloat) -> some View {
        ZStack {
            BoxPicture(kind: kind, size: art)
                .frame(width: art, height: art)
                .mask(alignment: .bottom) { Rectangle().frame(height: art * (1 - Self.cut)) }
            BoxPicture(kind: kind, size: art)
                .frame(width: art, height: art)
                .mask(alignment: .top) { Rectangle().frame(height: art * Self.cut) }
                .rotationEffect(.degrees(-24 * f.lid), anchor: .bottomLeading)
                .offset(x: art * 0.18 * CGFloat(f.lid), y: -art * 0.9 * CGFloat(f.lid))
                .opacity(1 - f.lid * f.lid)
        }
        .scaleEffect(x: 1 + 0.6 * f.squash + f.pop, y: 1 - f.squash + f.pop, anchor: .bottom)
        .rotationEffect(.degrees(f.tilt), anchor: .bottom)
        .offset(x: CGFloat(f.sway), y: -CGFloat(f.hop) + art * 0.15 * CGFloat(f.boxGone))
        .opacity(1 - f.boxGone)
    }
}

struct BoxCountUp: View {
    var value: Int
    var calm: Bool
    var format: (Int) -> String
    @State private var began = Date()
    @State private var finished = false

    private static let duration: Double = 0.7

    static func shown(_ value: Int, elapsed: Double) -> Int {
        if value <= 1 { return value }
        let p: Double = min(1, max(0, elapsed / duration))
        let eased: Double = 1 - (1 - p) * (1 - p) * (1 - p)
        return Int((Double(value) * eased).rounded())
    }

    var body: some View {
        Group {
            if calm || value <= 1 || finished {
                Text(format(value))
            } else {
                TimelineView(.animation(paused: finished)) { (tl: TimelineViewDefaultContext) in
                    Text(format(Self.shown(value, elapsed: tl.date.timeIntervalSince(began))))
                }
            }
        }
        .monospacedDigit()
        .contentTransition(.identity)
        .transaction { (t: inout Transaction) in t.animation = nil }
        .accessibilityLabel(format(value))
        .task {
            began = Date()
            try? await Task.sleep(for: .seconds(Self.duration + 0.05))
            finished = true
        }
    }
}

enum BoxWords {
    static func opened(_ count: Int, _ kind: BoxKind, mixed: Bool) -> String {
        if count > 1 { return "You opened \(count) boxes" }
        if mixed { return "You opened 1 box" }
        let name: String = kind.title
        let article: String = "AEIOU".contains(name.prefix(1)) ? "an" : "a"
        return "You opened \(article) \(name)"
    }

    static func got(_ count: Int) -> String { count == 1 ? "You got 1 prize" : "You got \(count) prizes" }

    static func yours(_ title: String) -> String {
        title.lowercased().hasPrefix("the ") ? title + " is yours" : "The " + title + " is yours"
    }

    static func won(_ amount: String) -> String { "You won " + amount }
}
