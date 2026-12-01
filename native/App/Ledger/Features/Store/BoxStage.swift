import SwiftUI
import Businesses
import Simulation

enum BoxStageRequest: Identifiable, Equatable {
    case open(BoxKind, count: Int)
    case resume(BoxOpening)
    case scanned(BoxKind)
    case bundle(BoxKind, total: Int)

    var id: String {
        switch self {
        case .open(let k, let n): return "open.\(k.rawValue).\(n)"
        case .resume: return "resume"
        case .scanned(let k): return "scanned.\(k.rawValue)"
        case .bundle(let k, let n): return "bundle.\(k.rawValue).\(n)"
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
    var opening: BoxOpening?
    var opened = 0
    var holdStart: Date?
    var holdDuration = LootTiming.holdFull
    var burstStart: Date?
    var cardStart: Date?
    var flipped = 0
    var pick: String?
    var problem: String?
    var bundleLeft = 0
    var needsGold = false
    private let session = StoreSession.shared

    init(request: BoxStageRequest) {
        self.request = request
        switch request {
        case .open(let k, let n): kind = k; count = n
        case .resume(let o): kind = o.kind; count = o.results.count
        case .scanned(let k): kind = k; count = 1
        case .bundle(let k, let n): kind = k; count = 1; bundleLeft = n
        }
    }

    var short: Bool { opened >= 1 && count == 1 }

    var plan: BoxPlan { BoxPlan(kind: kind, count: count, stock: session.state.count(kind), gold: session.available) }

    func holdPhase(_ p: MBHoldPhase) {
        switch p {
        case .began(let at, let duration):
            holdStart = at
            holdDuration = duration
            phase = .holding
        case .cancelled:
            holdStart = nil
            phase = .ready
        case .landed:
            break
        }
    }

    func begin() {
        switch request {
        case .resume(let o):
            opening = o
            Task {
                try? await Task.sleep(nanoseconds: 250_000_000)
                burst()
            }
        case .scanned(let k):
            Task {
                if let out = await session.buyScan(k) {
                    opening = out
                    cardStart = Date()
                    phase = .cardBack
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
        phase = .waiting
        problem = nil
        let asked: BoxKind = kind
        let n: Int = count
        let started: Date = Date()
        Task {
            let timeout: Task<Void, Never> = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(LootTiming.timeout * 1_000_000_000))
                guard !Task.isCancelled, let self, self.phase == .waiting, self.opening == nil else { return }
                self.fail("No answer from the Store. Nothing was taken.")
            }
            let out: BoxOpening? = await session.openBoxes(asked, count: n, paidBoxesAllowed: bundleLeft > 0 ? false : StoreGate.paidBoxesAllowed)
            timeout.cancel()
            guard phase == .waiting, Date().timeIntervalSince(started) < LootTiming.timeout else { return }
            if let out {
                opening = out
                burst()
            } else if kind.isPaid && session.available < plan.cost {
                needsGold = true
            } else {
                fail(session.problem)
            }
        }
    }

    func burst() {
        burstStart = Date()
        phase = .burst
        MBHaptics.play(.boxBurst(.common))
        MBSound.play(.boxBurst)
    }

    func fail(_ text: String?) {
        problem = text ?? "The box did not open. Nothing was taken."
        phase = .failed
        MBHaptics.play(.refuse)
        MBSound.play(.refuse)
    }

    func retry() {
        problem = nil
        phase = .ready
    }

    func startAgain() {
        opened += 1
        opening = nil
        pick = nil
        flipped = 0
        burstStart = nil
        cardStart = nil
        holdDuration = short ? LootTiming.holdRepeat : LootTiming.holdFull
        commit()
    }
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
    private var canClose: Bool { model.phase == .ready || model.phase == .details || model.phase == .failed }

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            ZStack {
                MB.groundDeep.ignoresSafeArea()
                if !calm { MBGoldDust(layer: .far).ignoresSafeArea() }
                VStack(spacing: 0) {
                    header
                    Spacer(minLength: 0)
                }
                chestArea(g)
                    .position(x: g.size.width / 2, y: g.size.height * 0.42)
                caption(g)
                    .position(x: g.size.width / 2, y: g.size.height * 0.42 + min(g.size.width - 64, 300) / 2 + 28)
                details
                    .frame(maxWidth: .infinity)
                    .position(x: g.size.width / 2, y: g.size.height * 0.42 + min(g.size.width - 64, 300) / 2 + 120)
                VStack { Spacer(); footer.padding(.horizontal, 26).padding(.bottom, 50) }
            }
        }
        .opacity(opacity)
        .onAppear {
            store.events.beginTask("boxStage")
            withAnimation(.easeOut(duration: fade)) { opacity = 1 }
            model.begin()
        }
        .onDisappear { store.events.endTask("boxStage") }
        .onChange(of: model.needsGold) { _, short in
            guard short else { return }
            model.needsGold = false
            leave { }
        }
        .mbSheet(isPresented: $showShort, title: "Not enough gold", detent: .fit) {
            ShortOfGoldCard(needed: model.plan.cost, onPacks: { showShort = false; showPacks = true })
        }
    }

    private func leave(_ then: @escaping () -> Void) {
        withAnimation(.easeOut(duration: fade)) { opacity = 0 }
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
        .padding(.top, 6)
    }

    private var headerLine: String {
        if case .bundle(_, let total) = request { return "Box \(min(total, model.opened + 1)) of \(total)" }
        return model.kind.title
    }

    @ViewBuilder private func chestArea(_ g: GeometryProxy) -> some View {
        let side: CGFloat = min(g.size.width - 64, 300)
        ZStack {
            switch model.phase {
            case .ready, .holding, .waiting, .burst, .failed:
                BoxPicture(kind: model.kind, size: side)
            default:
                if let r = model.opening?.results.first, model.count == 1 {
                    LootFlipCard(entry: HaulEntry.group([r]).first ?? placeholderEntry, faceUp: model.phase != .cardBack, width: min(side * 0.6, 180))
                }
            }
        }
        .frame(width: side, height: side)
    }

    private var placeholderEntry: HaulEntry {
        HaulEntry(id: "g|common", kind: .gold, title: "Gold", rarity: .common)
    }

    @ViewBuilder private func caption(_ g: GeometryProxy) -> some View {
        switch model.phase {
        case .ready: Text("Hold to open").mbText(.caption, color: MB.inkSoft)
        case .failed: Text(model.problem ?? "").mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center).padding(.horizontal, MB.Space.page)
        default: EmptyView()
        }
    }

    @ViewBuilder private var details: some View {
        if model.phase == .details, let r = model.opening?.results.first, model.count == 1 {
            let rarity: MBRarity = MBRarity(r.rarity)
            let entry: HaulEntry = HaulEntry.group([r]).first ?? placeholderEntry
            VStack(spacing: MB.Space.xs) {
                Text(r.rarity.title)
                    .mbText(.pill, color: rarity.ink)
                    .padding(.horizontal, MB.Space.s)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(rarity.vivid))
                Text(entry.title).mbText(.screenTitle)
                Text(entry.detail).mbText(.caption, color: MB.inkSoft)
                if r.guaranteed { Text("This was your guaranteed rare.").mbText(.caption, color: MB.brass) }
                ForEach(model.opening?.completed ?? [], id: \.id) { (c: ArtifactCollection) in
                    Text("Collection complete: \(c.name)").mbText(.caption, color: MB.gain)
                }
            }
            .transition(.opacity.combined(with: .offset(y: 10)))
        }
    }

    @ViewBuilder private var footer: some View {
        switch model.phase {
        case .ready:
            MBHoldButton(title: "Hold to open" + priceSuffix, doneTitle: "Opening", tone: .gold, duration: model.short ? LootTiming.holdRepeat : LootTiming.holdFull,
                         riseSound: .boxBuild, landSound: nil, onPhase: model.holdPhase, action: model.commit)
        case .details, .failed:
            VStack(spacing: MB.Space.s) {
                if model.phase == .failed {
                    Button { model.retry() } label: { Text("Try again").frame(maxWidth: .infinity) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                } else if model.plan.needsGold {
                    Button { showShort = true } label: { Text("Get gold").frame(maxWidth: .infinity) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                } else {
                    MBHoldButton(title: againTitle, doneTitle: "Opening", tone: .gold, duration: LootTiming.holdRepeat,
                                 riseSound: .boxBuild, landSound: nil, onPhase: model.holdPhase, action: model.startAgain)
                }
                Button { leave { } } label: { Text(model.phase == .failed ? "Close" : "Done") }
                    .buttonStyle(MBQuietButtonStyle())
            }
        default:
            EmptyView()
        }
    }

    private var priceSuffix: String {
        let cost: Int = model.plan.cost
        return cost > 0 ? " · " + StoreText.gold(cost) : ""
    }

    private var againTitle: String {
        let stock: Int = session.state.count(model.kind)
        if case .scanned = request { return "Hold to scan the next box" }
        if model.count == 10 { return "Hold to open 10 more · " + StoreText.gold(model.kind.price * 10) }
        if stock > 0 { return "Hold to open another (\(stock) in stock)" }
        return "Hold to open another · " + StoreText.gold(model.kind.price)
    }
}
