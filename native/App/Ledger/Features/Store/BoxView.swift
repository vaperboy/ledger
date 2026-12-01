import SwiftUI
import Businesses
import Simulation

extension BoxRarity {
    var suspense: Double { LootTiming.buildUp(self) }
}

struct BoxPlan {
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

struct BoxView: View {
    var kind: BoxKind
    var paidBoxesAllowed: Bool
    @Environment(GameStore.self) var store
    private let session = StoreSession.shared
    @State private var opened: OpenedBox?
    @State private var showCabinet = false
    @State private var showWardrobe = false
    @State private var revealedID: UUID?
    @State private var shortOfGold = false
    @State private var shortNeed = 0
    @State private var showPacks = false
    @State private var showInfo = false
    @State private var working = false
    @State private var pending: PendingAction?

    private var paidAllowed: Bool { paidBoxesAllowed }
    private var locked: Bool { working || opened != nil }
    /// Where paid boxes are closed they are sold as X-ray: the player sees the item first and buys that item.
    private var xray: Bool { kind.isPaid && !paidAllowed }

    var body: some View {
        let stock: Int = session.state.count(kind)
        let one: BoxPlan = BoxPlan(kind: kind, count: 1, stock: stock, gold: session.available)
        let ten: BoxPlan = BoxPlan(kind: kind, count: 10, stock: stock, gold: session.available)
        VStack(spacing: Theme.Space.l) {
            Spacer(minLength: 0)
            BoxPicture(kind: kind, size: xray && scan != nil ? 120 : 190)
            VStack(spacing: Theme.Space.s) {
                Text(kind.blurb).textStyle(.body).multilineTextAlignment(.center).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                if xray { xrayPanel }
                if kind.isPaid && stock == 0 { HStack(spacing: MB.Space.xs) {
                    MBCoin(size: 16)
                    Text(kind.price.formatted()).mbText(.cardFigure).monospacedDigit()
                    Text("gold").mbText(.caption)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(StoreText.gold(kind.price)) }
                Text(statusLine(stock)).textStyle(.caption).multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                if xray, let why = session.problem { Text(why).textStyle(.caption, tint: Theme.loss).multilineTextAlignment(.center) }
            }
            Spacer(minLength: 0)
            if xray { xrayButtons } else { VStack(spacing: Theme.Space.s) {
                Button { open(1) } label: { Text(one.title).frame(maxWidth: .infinity) }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true))
                    .disabled(locked || (!kind.isPaid && stock == 0) || (kind.isPaid && !paidAllowed))
                    .accessibilityIdentifier("box-open")
                Button { open(10) } label: { Text(ten.title).frame(maxWidth: .infinity) }
                    .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                    .disabled(locked || (!kind.isPaid && !ten.possible) || (kind.isPaid && !paidAllowed))
                    .accessibilityIdentifier("box-open-ten")
            } }
        }
        .padding(.horizontal, Theme.Space.page).padding(.bottom, Theme.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ledgerBackground()
        .appScreen(title: kind.title, subtitle: xray ? "X-ray: see it, then buy it" : kind.isPaid ? "Paid with gold" : "A gift from the Season Pass") {
            LootInfoButton { showInfo = true }
        }
        .task {
            await session.load()
            if xray { await session.loadScans() }
            if opened == nil, let unseen = session.pendingOpening { opened = OpenedBox(opening: unseen) }
        }
        .mbConfirm($pending)
        .mbSheet(isPresented: $showInfo, title: "Odds and rules", detent: .full, bleed: true) { LootBoxInfoSheet(kind: kind) }
        .mbSheet(item: sheet(batch: false), title: xray ? "Your item" : "You opened a box", detent: .fit) { (o: OpenedBox) in
            BoxResultCard(opened: o, paidBoxesAllowed: paidAllowed, onShort: { short(for: 1) }, onNew: { opened = $0 }, onRevealed: seen,
                          known: xray, onNext: { Task { await scanBox() } })
                .environment(\.rewardPlaceOpener, { (place: RewardPlace) in show(place) })
        }
        .mbSheet(item: sheet(batch: true), title: "You opened 10 boxes", detent: .full) { (o: OpenedBox) in
            BoxBatchCard(opened: o, paidBoxesAllowed: paidAllowed, onShort: { short(for: 10) }, onNew: { opened = $0 }, onRevealed: seen)
                .environment(\.rewardPlaceOpener, { (place: RewardPlace) in show(place) })
        }
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .fit) {
            ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false; showPacks = true })
        }
        .navigationDestination(isPresented: $showPacks) { StoreApp() }
        .navigationDestination(isPresented: $showCabinet) { CabinetView() }
        .navigationDestination(isPresented: $showWardrobe) { CustomiseView() }
    }

    /// "Show me" on a prize: the result closes first, then the screen that holds the prize opens.
    private func show(_ place: RewardPlace) {
        opened = nil
        let s: GameStore = store
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            switch place {
            case .cabinet: showCabinet = true
            case .wardrobe: showWardrobe = true
            case .wallet, .bank, .pass: s.open(place)
            }
        }
    }

    private func sheet(batch: Bool) -> Binding<OpenedBox?> {
        Binding<OpenedBox?>(
            get: {
                guard let o = opened else { return nil }
                return (o.opening.results.count > 1) == batch ? o : nil
            },
            set: { (new: OpenedBox?) in
                if let new { opened = new; return }
                if let o = opened, revealedID != o.id { return }
                opened = nil
            })
    }

    private func seen(_ id: UUID) {
        revealedID = id
        session.acknowledgeOpening()
    }

    private func short(for count: Int) {
        shortNeed = BoxPlan(kind: kind, count: count, stock: session.state.count(kind), gold: session.available).cost
        shortOfGold = true
    }

    private func statusLine(_ stock: Int) -> String {
        if xray { return scan == nil ? "\(StoreText.gold(session.available)) available." : "Buy this to scan the next one." }
        if stock > 0 { return stock == 1 ? "You have 1 box in stock." : "You have \(stock) boxes in stock." }
        if kind.isPaid { return "\(StoreText.gold(session.available)) available." }
        return "You have no Season boxes right now."
    }

    private func open(_ count: Int) {
        guard !working, opened == nil, paidAllowed || !kind.isPaid else { return }
        let plan = BoxPlan(kind: kind, count: count, stock: session.state.count(kind), gold: session.available)
        guard plan.possible else {
            if plan.needsGold { shortNeed = plan.cost; shortOfGold = true }
            return
        }
        guard plan.cost > 0 else { start(count, plan); return }
        let what: String = count == 1 ? "a \(kind.title.lowercased())" : "\(count) \(kind.title.lowercased())es"
        let from: Int = min(count, plan.stock)
        let effect: String = from > 0 ? "you open \(what) now, \(from) from your stock and the rest bought." : "you open \(what) now."
        let offer = GoldOffer(title: "Open \(count == 1 ? "a box" : "\(count) boxes")?", effect: effect, price: plan.cost, icon: "art:" + BoxPicture.name(kind))
        StorePurchase.ask(offer: offer, pending: $pending, onShort: { (_: Int) in shortNeed = plan.cost; shortOfGold = true }) { start(count, plan) }
    }

    private var scan: XRayScan? { session.scans[kind.rawValue] }

    /// The scanned item with its rarity, shown before anything is paid; an artifact's number is only drawn when it is bought.
    @ViewBuilder private var xrayPanel: some View {
        if let scan, let entry = xrayEntry(scan.result) {
            VStack(spacing: Theme.Space.xs) {
                LootFlipCard(entry: entry, faceUp: true, width: 110)
                RewardFacts(item: entry.unlockable, rarity: scan.result.rarity)
                if scan.result.guaranteed { Text("A guaranteed rare.").textStyle(.caption) }
            }
        } else {
            Text("X-ray shows the item inside this box before you pay. It is free.").textStyle(.caption).multilineTextAlignment(.center)
        }
    }

    private func xrayEntry(_ r: BoxResult) -> HaulEntry? {
        var entry: HaulEntry? = HaulEntry.group([r]).first
        entry?.item = nil
        entry?.detail = ""
        return entry
    }

    private var xrayButtons: some View {
        VStack(spacing: Theme.Space.s) {
            if let scan {
                Button { buyScanned(scan) } label: { Text("Buy for \(StoreText.gold(kind.price))").frame(maxWidth: .infinity) }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true))
                    .disabled(locked)
                    .accessibilityIdentifier("box-xray-buy")
            } else {
                Button { Task { await scanBox() } } label: { Text("X-ray the box").frame(maxWidth: .infinity) }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true))
                    .disabled(locked)
                    .accessibilityIdentifier("box-xray")
            }
        }
    }

    private func scanBox() async {
        guard !working else { return }
        working = true
        await session.scan(kind)
        working = false
    }

    private func buyScanned(_ scan: XRayScan) {
        guard !working, opened == nil else { return }
        let name: String = HaulEntry.group([scan.result]).first?.title ?? "this item"
        let offer = GoldOffer(title: "Buy \(name)?", effect: "you get exactly \(name), the item the X-ray showed. Then you can scan the next box.",
                              price: kind.price, icon: "art:" + BoxPicture.name(kind))
        StorePurchase.ask(offer: offer, pending: $pending, onShort: { (_: Int) in shortNeed = kind.price; shortOfGold = true }) {
            working = true
            Task {
                let out = await session.buyScan(kind)
                if let out { opened = OpenedBox(opening: out) }
                else if session.available < kind.price { shortNeed = kind.price; shortOfGold = true }
                working = false
            }
        }
    }

    private func start(_ count: Int, _ plan: BoxPlan) {
        working = true
        Task {
            let out = await session.openBoxes(kind, count: count, paidBoxesAllowed: paidAllowed)
            if let out { opened = OpenedBox(opening: out) }
            else if plan.needsGold || (kind.isPaid && session.available < plan.cost) { shortNeed = plan.cost; shortOfGold = true }
            working = false
        }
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
        let tint: Color = MBRarity(r.rarity).color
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

enum PieceFate: Equatable {
    case sold(Int)
    case listed
}

@MainActor @Observable
final class PieceDesk {
    private(set) var fates: [String: PieceFate] = [:]
    private(set) var busy = false
    @ObservationIgnored private let session = StoreSession.shared

    func open(_ items: [ArtifactItem]) -> [ArtifactItem] {
        items.filter { fates[$0.id] == nil && session.state.cabinet.contains($0.id) }
    }

    func sell(_ items: [ArtifactItem]) async {
        let todo: [ArtifactItem] = open(items)
        guard !busy, !todo.isEmpty else { return }
        busy = true
        let prices: [String: Int] = Dictionary(uniqueKeysWithValues: todo.map { ($0.id, session.quickPrice($0)) })
        if await session.quickSell(todo) != nil {
            for item in todo where !session.state.cabinet.contains(item.id) { fates[item.id] = .sold(prices[item.id] ?? 0) }
            MBHaptics.play(.rewardRise)
        }
        busy = false
    }

    func markListed(_ item: ArtifactItem) { fates[item.id] = .listed }
}

struct PieceActions: View {
    var item: ArtifactItem
    var desk: PieceDesk
    @Environment(GameStore.self) var store
    private let session = StoreSession.shared
    @State private var listing: ArtifactItem?

    var body: some View {
        if let fate = desk.fates[item.id] {
            switch fate {
            case .sold(let price): Text("Sold for \(session.money(price)). The cash is in your account.").textStyle(.caption, tint: Theme.gain).multilineTextAlignment(.center)
            case .listed: Text("Up for auction. Follow it in the Auctions app.").textStyle(.caption, tint: Theme.gain).multilineTextAlignment(.center)
            }
        } else if item.isBound {
            LockNote(text: "Bound to your account: it cannot be sold or traded.")
        } else if session.canSellForCash && StoreGate.access(countryCode: nil) != .hidden {
            HStack(spacing: Theme.Space.s) {
                sell
                auction
            }
            // The listing opens right here, over the prize, so it never depends on another screen being reached.
            .mbSheet(item: $listing, title: "Put it up for auction", detent: .fit) { (piece: ArtifactItem) in
                ListingCard(item: piece) { (listed: Bool) in
                    listing = nil
                    if listed { desk.markListed(piece) }
                }
            }
        } else {
            Text("Open a game to sell it for cash.").textStyle(.caption).multilineTextAlignment(.center)
        }
    }

    /// Selling is the main action for a collection piece; a card has "Use now" above it, so its Sell is the quieter button.
    @ViewBuilder private var sell: some View {
        let label = Text("Sell for \(session.money(session.quickPrice(item)))").lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
        if CardCatalog.def(forItem: item.id) != nil {
            Button { Task { await desk.sell([item]) } } label: { label }
                .buttonStyle(SecondaryButtonStyle(size: .compact, fullWidth: true))
                .disabled(desk.busy)
                .accessibilityIdentifier("piece-sell")
        } else {
            Button { Task { await desk.sell([item]) } } label: { label }
                .buttonStyle(PrimaryButtonStyle(size: .compact, fullWidth: true))
                .disabled(desk.busy)
                .accessibilityIdentifier("piece-sell")
        }
    }

    /// Auction opens the listing. While the auction house is shut or still locked by level, the button says so instead.
    @ViewBuilder private var auction: some View {
        if !session.auctionsOpen {
            off("Auctions closed")
        } else if !store.levelOpen(.auctions) {
            off("Auction at level \(FeatureUnlocks.unlockLevel(.auctions))")
        } else {
            Button { MBHaptics.play(.tick); listing = item } label: { Text("Auction").frame(maxWidth: .infinity) }
                .buttonStyle(SecondaryButtonStyle(size: .compact, fullWidth: true))
                .disabled(desk.busy)
                .accessibilityIdentifier("piece-auction")
        }
    }

    private func off(_ text: String) -> some View {
        Button {} label: { Text(text).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity) }
            .buttonStyle(SecondaryButtonStyle(size: .compact, fullWidth: true, passive: true))
            .disabled(true)
            .accessibilityIdentifier("piece-auction-off")
    }
}

struct HaulEntry: Identifiable {
    enum Kind { case cosmetic, artifact, gold, cash }
    var id: String
    var kind: Kind
    var title: String
    var rarity: BoxRarity
    var count = 1
    var detail = ""
    var goldTotal = 0
    var cosmetic: GoldCosmetic?
    var artifact: ArtifactDef?
    var item: ArtifactItem?

    static func group(_ results: [BoxResult]) -> [HaulEntry] {
        var order: [String] = []
        var map: [String: HaulEntry] = [:]
        for r in results {
            var entry: HaulEntry
            switch r.content {
            case .cosmetic(let id):
                let c: GoldCosmetic? = GoldCosmetics.cosmetic(id)
                entry = HaulEntry(id: "c|" + id, kind: .cosmetic, title: c?.item.title ?? "Cosmetic", rarity: r.rarity, detail: c?.kindLabel ?? "Cosmetic", cosmetic: c)
            case .artifact(let item):
                let def: ArtifactDef? = ArtifactCatalog.def(item.defID)
                entry = HaulEntry(id: "a|" + item.id, kind: .artifact, title: def?.name ?? "Artifact", rarity: r.rarity, detail: ArtifactCatalog.label(item), artifact: def, item: item)
            case .gold(let g, _):
                entry = HaulEntry(id: "g|" + r.rarity.rawValue, kind: .gold, title: "Gold", rarity: r.rarity, goldTotal: g)
            case .money:
                entry = HaulEntry(id: "m|" + r.rarity.rawValue, kind: .cash, title: "Cash prize", rarity: r.rarity, detail: "To your account")
            }
            if var old = map[entry.id] {
                old.count += 1
                old.goldTotal += entry.goldTotal
                map[entry.id] = old
            } else {
                order.append(entry.id)
                map[entry.id] = entry
            }
        }
        return order.compactMap { map[$0] }.sorted { (a: HaulEntry, b: HaulEntry) -> Bool in
            if a.rarity.rank != b.rarity.rank { return a.rarity.rank > b.rarity.rank }
            return a.title != b.title ? a.title < b.title : a.id < b.id
        }
    }

    /// The entry as the shared reward type, for its picture and its "Use now".
    var unlockable: Unlockable {
        switch kind {
        case .cosmetic:
            return cosmetic.map { (c: GoldCosmetic) -> Unlockable in Unlockable(c) } ?? .other(title)
        case .artifact:
            if let item { return .piece(item) }
            return artifact.map { (d: ArtifactDef) -> Unlockable in .pieceDef(d) } ?? .other(title)
        case .gold: return .gold(goldTotal)
        case .cash: return .cash("Cash prize")
        }
    }

    var line: String {
        if kind == .gold { return rarity.title + ", +" + goldTotal.formatted() }
        if count == 1 && !detail.isEmpty { return rarity.title + ", " + detail }
        return rarity.title
    }
}

struct BoxBatchCard: View {
    var opened: OpenedBox
    var paidBoxesAllowed: Bool
    var onShort: () -> Void
    var onNew: (OpenedBox) -> Void
    var onRevealed: (UUID) -> Void
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    private let session = StoreSession.shared
    @State private var revealed = false
    @State private var working = false
    @State private var showInfo = false
    @State private var start = Date()
    @State private var desk = PieceDesk()
    @State private var pick: String?
    @State private var flipped = 0
    @State private var haulOpen = false

    private var kind: BoxKind { opened.opening.kind }
    private var shown: Bool { revealed || reduceMotion }
    private func close() { if let c = popupClose { c() } else { systemDismiss() } }

    var body: some View {
        Group {
            main
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .mbSheetLocked(!shown)
        .task(id: opened.id) { await play() }
    }

    private var main: some View {
        Group {
            if showInfo { info } else if shown && haulOpen { results } else if shown { cards } else { shaking }
        }
        .mbSheetFooter {
            PopupFooter(cancel: "Done", action: againTitle, onCancel: { if shown { close() } else { reveal() } }, onAction: { again() },
                        actionEnabled: canAgain && !working && shown && haulOpen && !showInfo)
        }
    }

    private var shaking: some View {
        let top: BoxRarity = opened.opening.results.map(\.rarity).max() ?? .common
        return VStack(spacing: Theme.Space.s) {
            Spacer(minLength: 0)
            BoxShake(kind: kind, rarity: top, start: start).frame(maxWidth: .infinity).frame(maxHeight: 340)
            Text("Opening 10 boxes. Tap to skip").textStyle(.caption)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .onTapGesture { reveal() }
    }

    private var bestRarity: BoxRarity { opened.opening.results.map(\.rarity).max() ?? .common }

    /// Every reward as a face-down card that turns over one after another.
    private var cards: some View {
        let singles: [HaulEntry] = opened.opening.results.compactMap { (r: BoxResult) -> HaulEntry? in HaulEntry.group([r]).first }
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: Theme.Space.s), count: 5)
        let done: Bool = flipped >= singles.count
        return VStack(spacing: Theme.Space.m) {
            Spacer(minLength: 0)
            LazyVGrid(columns: columns, spacing: Theme.Space.s) {
                ForEach(Array(singles.enumerated()), id: \.offset) { (i: Int, e: HaulEntry) in
                    LootFlipCard(entry: e, faceUp: i < flipped, width: 52)
                }
            }
            Text(done ? "Here is what you got." : "Tap to turn them all.").textStyle(.caption)
            Button { MBHaptics.play(.tick); Motion.animate(.easeInOut(duration: 0.2)) { haulOpen = true } } label: { Text("See the haul").frame(maxWidth: .infinity) }
                .buttonStyle(PrimaryButtonStyle(fullWidth: true))
                .disabled(!done)
                .accessibilityIdentifier("box-see-haul")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PopupLayout.inset)
        .contentShape(Rectangle())
        .onTapGesture { flipAll() }
        .transition(.opacity)
    }

    private func flipAll() {
        let n: Int = opened.opening.results.count
        guard flipped < n else { return }
        flipped = n
        let best: BoxRarity = bestRarity
        Task { await LootHaptics.flip(best) }
    }

    private func startFlips() {
        let n: Int = opened.opening.results.count
        let id: UUID = opened.id
        flipped = 0
        haulOpen = false
        Task {
            try? await Task.sleep(nanoseconds: UInt64((reduceMotion ? 0.3 : LootTiming.hold(bestRarity)) * 1_000_000_000))
            if reduceMotion { flipped = n; return }
            for i in 0..<n {
                if flipped >= n || opened.id != id { return }
                flipped = i + 1
                if opened.opening.results[i].rarity >= .rare { MBHaptics.play(.rewardRise) } else { MBHaptics.play(.tick) }
                try? await Task.sleep(nanoseconds: 230_000_000)
            }
            if bestRarity >= .epic { await LootHaptics.flip(bestRarity) }
        }
    }

    private var info: some View {
        VStack(spacing: Theme.Space.m) {
            LootBoxInfoSheet(kind: kind)
            Button { Motion.animate(.easeInOut(duration: 0.2)) { showInfo = false } } label: { Text("Back to the results").frame(maxWidth: .infinity) }
                .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                .padding(.horizontal, PopupLayout.inset)
        }
    }

    private var haulPieces: [ArtifactItem] {
        opened.opening.results.compactMap { (r: BoxResult) -> ArtifactItem? in
            if case .artifact(let item) = r.content { return item } else { return nil }
        }
    }

    private var duplicates: [ArtifactItem] { desk.open(session.state.cabinet.duplicates(among: haulPieces)) }

    private var results: some View {
        let haul: BoxHaul = BoxHaul(opened.opening.results)
        let entries: [HaulEntry] = HaulEntry.group(opened.opening.results)
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: Theme.Space.s), count: 3)
        let chosen: HaulEntry? = entries.first { $0.id == pick } ?? entries.first { $0.kind == .artifact || $0.kind == .cosmetic } ?? entries.first
        return VStack(spacing: Theme.Space.s) {
            HStack(alignment: .top) {
                Text(summary(haul)).textStyle(.caption).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                LootInfoButton { Motion.animate(.easeInOut(duration: 0.2)) { showInfo = true } }.offset(x: 8, y: -10)
            }
            LazyVGrid(columns: columns, spacing: Theme.Space.s) {
                ForEach(entries) { (e: HaulEntry) in tile(e, chosen: e.id == chosen?.id) }
            }
            ForEach(opened.opening.completed, id: \.id) { (c: ArtifactCollection) in
                Text("Collection complete: \(c.name). Reward: \(GoldCosmetics.cosmetic(c.rewardID)?.item.title ?? "a cosmetic").")
                    .textStyle(.caption, tint: Theme.gain).multilineTextAlignment(.center)
            }
            if let chosen { panel(chosen) }
            duplicatesRow
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PopupLayout.inset)
        .transition(.opacity)
    }

    @ViewBuilder private var duplicatesRow: some View {
        let dupes: [ArtifactItem] = duplicates
        if !dupes.isEmpty && session.canSellForCash {
            let total: Int = dupes.reduce(0) { $0 + session.quickPrice($1) }
            Button { Task { await desk.sell(dupes) } } label: {
                Text("Sell all duplicates (\(dupes.count)) for \(session.money(total))").lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle(size: .compact, fullWidth: true))
            .disabled(desk.busy)
            .accessibilityIdentifier("sell-duplicates")
        }
    }

    private func panel(_ e: HaulEntry) -> some View {
        let tint: Color = MBRarity(e.rarity).color
        return VStack(spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                RewardThumb(item: e.unlockable, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.title).textStyle(.headline).lineLimit(1).minimumScaleFactor(0.8)
                    Text(e.unlockable.kindLine).textStyle(.caption, tint: Theme.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                    Text(panelNote(e)).textStyle(.caption, tint: tint).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            if sold(e) == nil { RewardUseBar(item: e.unlockable, showsPlace: e.kind == .artifact).id(e.id) }
            if let item = e.item { PieceActions(item: item, desk: desk) }
        }
        .padding(Theme.Space.s)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous).fill(Theme.inset))
    }

    /// What became of a piece that was sold or listed from this haul.
    private func sold(_ e: HaulEntry) -> PieceFate? {
        guard let item = e.item else { return nil }
        return desk.fates[item.id]
    }

    private func panelNote(_ e: HaulEntry) -> String {
        switch e.kind {
        case .artifact:
            guard let item = e.item else { return e.line }
            return e.rarity.title + ", " + ArtifactCatalog.label(item) + ". Market " + session.money(AuctionMarket.suggestedStart(e.rarity, priceLevel: session.priceLevel))
        case .cosmetic: return e.rarity.title + ". In your wardrobe."
        case .gold: return "Added to your gold."
        case .cash: return "Paid into your personal account."
        }
    }

    private func summary(_ h: BoxHaul) -> String {
        var parts: [String] = []
        if !h.artifacts.isEmpty { parts.append(h.artifacts.count == 1 ? "1 artifact" : "\(h.artifacts.count) artifacts") }
        if !h.cosmetics.isEmpty { parts.append(h.cosmetics.count == 1 ? "1 cosmetic" : "\(h.cosmetics.count) cosmetics") }
        if h.gold > 0 { parts.append(StoreText.gold(h.gold)) }
        let cash: Int = opened.opening.results.filter { if case .money = $0.content { return true } else { return false } }.count
        if cash > 0 { parts.append(cash == 1 ? "1 cash prize" : "\(cash) cash prizes") }
        return parts.joined(separator: ", ") + ". Tap one to use, sell or auction it."
    }

    private func tile(_ e: HaulEntry, chosen: Bool) -> some View {
        let tint: Color = MBRarity(e.rarity).color
        let fate: PieceFate? = sold(e)
        return Button { MBHaptics.play(.select); pick = e.id } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Theme.Space.xs) {
                    RewardThumb(item: e.unlockable, size: 34, opensPreview: false)
                    Spacer(minLength: 0)
                    if e.count > 1 { Text("x\(e.count)").textStyle(.headline, tint: tint, numeric: true) }
                }
                Text(e.title).textStyle(.caption, weight: .semibold).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                Text(fateLine(fate) ?? e.line).textStyle(.caption, tint: fate == nil ? tint : Theme.gain).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(Theme.Space.s)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous).fill(tint.opacity(0.14)))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous).strokeBorder(chosen ? Theme.ink : tint.opacity(0.7), lineWidth: chosen ? 2 : 1))
            .opacity(fate == nil ? 1 : 0.7)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func fateLine(_ fate: PieceFate?) -> String? {
        switch fate {
        case .sold(let price): return "Sold, " + session.money(price)
        case .listed: return "At auction"
        case nil: return nil
        }
    }

    private func play() async {
        flipped = 0
        haulOpen = false
        if reduceMotion { revealed = true; onRevealed(opened.id); startFlips(); return }
        revealed = false
        showInfo = false
        let began: Date = Date()
        start = began
        if await LootHaptics.buildUp(bestRarity, from: began, stopped: { revealed }) { reveal() }
    }

    private func reveal() {
        if revealed { return }
        Motion.animate(.spring(response: 0.5, dampingFraction: 0.8)) { revealed = true }
        onRevealed(opened.id)
        startFlips()
    }

    private var canAgain: Bool {
        if kind.isPaid { return paidBoxesAllowed }
        return BoxPlan(kind: kind, count: 10, stock: session.state.count(kind), gold: session.available).possible
    }

    private var againTitle: String {
        let plan = BoxPlan(kind: kind, count: 10, stock: session.state.count(kind), gold: session.available)
        if plan.toPay == 0 { return "Open 10 more" }
        return kind.isPaid ? "Open 10 more for \(StoreText.gold(plan.cost))" : "No more boxes"
    }

    private func again() {
        guard !working, shown else { return }
        let plan = BoxPlan(kind: kind, count: 10, stock: session.state.count(kind), gold: session.available)
        if plan.needsGold { close(); onShort(); return }
        guard plan.possible else { return }
        working = true
        Task {
            let out = await session.openBoxes(kind, count: 10, paidBoxesAllowed: paidBoxesAllowed)
            working = false
            if let out { onNew(OpenedBox(opening: out)) }
            else if session.problem != nil { close(); onShort() }
        }
    }
}

struct ShortOfGoldCard: View {
    var needed: Int = 0
    var onPacks: () -> Void
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func close() { if let c = popupClose { c() } else { systemDismiss() } }

    var body: some View {
        let session: StoreSession = StoreSession.shared
        let have: Int = session.available
        let short: Int = max(0, needed - have)
        let first: Bool = !session.state.firstPurchaseDone
        VStack(spacing: Theme.Space.s) {
            Text(short > 0 ? "You need \(StoreText.gold(short)) more. You have \(StoreText.gold(have)) available." : "You have \(StoreText.gold(have)) available, which is not enough for this.")
                .textStyle(.body).multilineTextAlignment(.center)
            Text("Value deals").capsLabel(Theme.inkFaint).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(deals(short: short, first: first)) { (p: GoldPack) in
                HStack(spacing: Theme.Space.m) {
                    StoreCoinHeap(tier: (GoldStore.packs.firstIndex(where: { $0.id == p.id }) ?? 0) + 1).scaleEffect(0.8)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: Theme.Space.s) {
                            Text(p.name).textStyle(.headline)
                            if p.id == StorePurchase.bestPack?.id { MBStatusPill(text: "Best value", state: .live) }
                        }
                        Text("\(StoreText.gold(GoldStore.totalGold(p, firstPurchase: first)))\(short > 0 && GoldStore.totalGold(p, firstPurchase: first) >= short ? ", covers it" : "")")
                            .textStyle(.caption, tint: Theme.ink)
                    }
                    Spacer(minLength: Theme.Space.s)
                    PurchaseButton(item: .goldPack(p.id), minHeight: 36, leave: { close() })
                }
                .padding(Theme.Space.m)
                .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.well))
                .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brass.opacity(p.id == StorePurchase.bestPack?.id ? 0.75 : 0.3), lineWidth: 1))
                .accessibilityElement(children: .contain)
            }
            Text("Gold from the Season Pass counts too. You confirm the price before anything is bought.").textStyle(.caption).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .mbSheetFooter {
            PopupFooter(cancel: "Not now", action: "See all packs", onCancel: { close() }, onAction: { onPacks() })
        }
    }

    private func deals(short: Int, first: Bool) -> [GoldPack] {
        var out: [GoldPack] = Array(GoldStore.packs.filter { GoldStore.totalGold($0, firstPurchase: first) >= short }.sorted { $0.priceCents < $1.priceCents }.prefix(2))
        if let best = StorePurchase.bestPack, !out.contains(where: { $0.id == best.id }) { out.append(best) }
        return out
    }
}
