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
    var asksFirst: Bool { cost > 0 && GoldConfirmRule.asks(price: cost, shownOnButton: true) }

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
    private let session = StoreSession.shared
    @State private var stageRequest: BoxStageRequest?
    @State private var shortOfGold = false
    @State private var shortNeed = 0
    @State private var pending: PendingAction?
    @State private var showInfo = false
    @State private var working = false
    @State private var summary: BoxCounterSummary?
    @State private var scanSweep = false

    private var paidAllowed: Bool { StoreGate.paidBoxesAllowed }
    private var xray: Bool { kind.isPaid && !paidAllowed }
    private var scan: XRayScan? { session.scans[kind.rawValue] }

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
        .mbScreen(title: kind.title, subtitle: subtitle, accent: MBAccent.store) {
            HStack(spacing: MB.Space.s) {
                MBRoundButton(icon: .info, label: "Odds and rules") { showInfo = true }
                MBGoldPill(id: "boxScreen", showsPlus: false)
            }
        }
        .task {
            Analytics.shared.track(.storeView, ["screen": .text("box")])
            await session.load()
            if xray { await session.loadScans() }
            if let unseen = session.pendingOpening { present(.resume(unseen)) }
        }
        .task(id: [stock, session.available]) {
            summary = BoxCounterSummary(stock: stock, gold: session.available, one: one, ten: ten, status: statusLine(stock))
        }
        .boxStage($stageRequest)
        .mbConfirm($pending)
        .mbSheet(isPresented: $showInfo, title: "Odds and rules", detent: .full) { LootBoxInfoSheet(kind: kind) }
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .fit) {
            ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false; StorePurchase.afterPopup { store.openStoreGold() } })
        }
        .environment(\.rewardPlaceOpener, { (place: RewardPlace) in show(place) })
    }

    private func counter(stock: Int) -> some View {
        let height: CGFloat = scan != nil && xray ? 120 : 190
        return VStack(spacing: MB.Space.m) {
            ZStack {
                RadialGradient(colors: [MB.brassHi.opacity(0.14), .clear], center: .center, startRadius: 0, endRadius: 130)
                    .frame(width: 260, height: 200)
                    .offset(y: -40)
                Ellipse().fill(MB.shadowInk.opacity(0.45)).frame(width: 150, height: 18).offset(y: height / 2 + 4)
                BoxPicture(kind: kind, size: height)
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
            .mbGlow(MB.glowHot, radius: 6)
            .offset(y: scanSweep ? height / 2 : -height / 2)
            .onAppear { if MBAmbient.shared.loops { withAnimation(MBMotion.breathe(MBMotion.pulseFast)) { scanSweep = true } } }
            .onDisappear { scanSweep = false }
    }

    @ViewBuilder private func buttons(one: BoxPlan, ten: BoxPlan, stock: Int) -> some View {
        if xray {
            if scan != nil {
                MBConfirmButton(title: "Buy · \(StoreText.gold(kind.price))", doneTitle: "Bought", tone: .gold) {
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
                if !one.needsGold {
                    Button { tap(ten) } label: { Text(tenTitle(ten)).frame(maxWidth: .infinity) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                        .disabled(!kind.isPaid && !ten.possible)
                        .accessibilityIdentifier("box-open-ten")
                }
            }
        }
    }

    private func primaryTitle(_ plan: BoxPlan, stock: Int) -> String {
        if plan.needsGold { return "Get gold" }
        return stock > 0 || !kind.isPaid ? "Open box" : "Open box · \(StoreText.gold(kind.price))"
    }

    private func tenTitle(_ plan: BoxPlan) -> String {
        plan.cost > 0 ? "Open 10 · \(StoreText.gold(plan.cost))" : "Open 10"
    }

    private func tap(_ plan: BoxPlan) {
        if plan.needsGold { ask(gold: plan.cost); return }
        guard plan.possible else { return }
        guard plan.asksFirst else { present(.open(kind, count: plan.count)); return }
        let offer: GoldOffer = GoldOffer(title: "Open \(plan.count) \(kind.title)es?",
                                         effect: plan.stock > 0 ? "Uses your \(plan.stock) in stock and buys \(plan.toPay) more." : "Buys and opens \(plan.count) boxes one by one now.",
                                         price: plan.cost, icon: "art:" + BoxPicture.name(kind))
        StorePurchase.ask(offer: offer, pending: $pending, priceShown: true, onShort: { ask(gold: $0) }) {
            StorePurchase.afterPopup { present(.open(kind, count: plan.count)) }
        }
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
            case .shelf: s.openProfile()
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
