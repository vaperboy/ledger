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
    @State private var picked: BoxKind?
    @State private var tryOn: TryOnRequest?
    @Environment(\.dynamicTypeSize) private var type

    private var current: BoxKind { picked ?? kind }

    private var paidAllowed: Bool { StoreGate.paidBoxesAllowed }
    private var xray: Bool { current.isPaid && !paidAllowed }
    private var scan: XRayScan? { session.scans[current.rawValue] }

    private var event: EventBox? { EventBoxes.box(current) }

    private var heading: String { event?.setTitle ?? current.title }

    private var subtitle: String {
        if xray { return "X-ray: see it, then buy it" }
        if event != nil { return StoreOdds.tierTitle(current) + " box" }
        return current.isPaid ? "Paid with gold" : "A gift from the Season Pass"
    }

    var body: some View {
        let stock: Int = session.state.count(current)
        let one: BoxPlan = BoxPlan(kind: current, count: 1, stock: stock, gold: session.available)
        let ten: BoxPlan = BoxPlan(kind: current, count: 10, stock: stock, gold: session.available)
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: MB.Space.m) {
                    counter(stock: stock)
                    tiers
                    odds
                    prizes
                    if showsBlurbLast { story(stock: stock) }
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.vertical, MB.Space.s)
            }
            .scrollIndicators(.hidden)
            buttons(one: one, ten: ten, stock: stock)
                .padding(.horizontal, MB.Space.page)
                .padding(.vertical, MB.Space.s)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MBStoreTone.navy.ignoresSafeArea())
        .mbScreen(title: heading, subtitle: subtitle, accent: MBAccent.store) {
            HStack(spacing: MB.Space.s) {
                MBRoundButton(icon: .info, label: "Odds and rules") { showInfo = true }
                    .accessibilityIdentifier("box-info")
                MBGoldPill(id: "boxScreen", showsPlus: false)
            }
        }
        .environment(\.mbPlaceGround, .plain(MBStoreTone.navy))
        .cosmeticTryOn($tryOn, onShort: { (need: Int) in ask(gold: need) })
        .task {
            Analytics.shared.track(.storeView, ["screen": .text("box")])
            await session.load()
            if xray { await session.loadScans() }
            if let unseen = session.pendingOpening { present(.resume(unseen)) }
        }
        .task(id: [stock, session.available, current.price]) {
            summary = BoxCounterSummary(stock: stock, gold: session.available, one: one, ten: ten, status: statusLine(stock))
        }
        .boxStage($stageRequest)
        .mbConfirm($pending)
        .mbSheet(isPresented: $showInfo, title: "Odds and rules", detent: .page) { LootBoxInfoSheet(kind: current) }
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .card) {
            ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false; StorePurchase.afterPopup { store.openStoreGold() } })
        }
        .environment(\.rewardPlaceOpener, { (place: RewardPlace) in show(place) })
    }

    @ViewBuilder private var tiers: some View {
        let family: [BoxKind] = StoreOdds.family(current).filter { (k: BoxKind) -> Bool in EventBoxes.box(k) != nil || !StoreOdds.family(.eventBasic).contains(k) }
        if family.count > 1 {
            StoreTierPicker(kinds: family, selected: current, pick: { (k: BoxKind) in picked = k }, identifier: "box-tier-")
        }
    }

    private var odds: some View {
        let shares: [(rarity: BoxRarity, percent: Double)] = StoreOdds.shares(current)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            GeometryReader { (g: GeometryProxy) in
                HStack(spacing: 0) {
                    ForEach(0..<shares.count, id: \.self) { (i: Int) in
                        MBRarity(shares[i].rarity).vivid.frame(width: g.size.width * CGFloat(shares[i].percent / 100))
                    }
                }
            }
            .frame(height: 12)
            .clipShape(Capsule())
            .accessibilityHidden(true)
            Text(StoreOdds.line(current))
                .storeText(.body, MBStoreTone.soft)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("box-chances")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func items(_ rarity: BoxRarity) -> [GoldCosmetic] {
        let ids: [String] = EventBoxes.box(current)?.items ?? []
        return ids.compactMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) }
            .filter { $0.rarity == rarity }
    }

    @ViewBuilder private var prizes: some View {
        if EventBoxes.box(current) != nil {
            let rarities: [BoxRarity] = StoreOdds.shares(current).map { $0.rarity }.reversed()
            let all: [GoldCosmetic] = rarities.flatMap { (rarity: BoxRarity) -> [GoldCosmetic] in items(rarity) }
            let rest: [GoldCosmetic] = Array(all.dropFirst())
            VStack(alignment: .leading, spacing: MBStoreTone.gap) {
                if let lead = all.first { prizeTile(lead, height: 160, width: 150) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MBStoreTone.gap, alignment: .top), count: type.isAccessibilitySize ? 1 : 2), spacing: MBStoreTone.gap) {
                    ForEach(rest) { (c: GoldCosmetic) in prizeTile(c, height: 152, width: 116) }
                }
                if rarities.contains(where: { (rarity: BoxRarity) -> Bool in items(rarity).isEmpty }) {
                    Text("Other rarities give cosmetics and pieces from the everyday boxes.").storeText(.note, MBStoreTone.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            BoxOddsTable(kind: current)
        }
    }

    private func prizeTile(_ c: GoldCosmetic, height: CGFloat, width: CGFloat) -> some View {
        let tone: MBRarity = MBRarity(c.rarity)
        return Button { MBHaptics.play(.tick); tryOn = TryOnRequest(c.item, rarity: tone) } label: {
            ZStack(alignment: .bottomLeading) {
                RadialGradient(colors: [tone.vivid.opacity(0.45), MBStoreTone.shelf], center: .center, startRadius: 0, endRadius: 140)
                StorePrizeArt(reward: c.item, width: width, height: height)
                    .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 0) {
                    Text(c.item.title).storeText(.note).lineLimit(2).multilineTextAlignment(.leading)
                    Text(tone.title).storeText(.note, tone.color)
                }
                .padding(MB.Space.s)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [.clear, MBStoreTone.navy.opacity(0.92)], startPoint: .top, endPoint: .bottom))
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .storeTile(edge: tone.vivid.opacity(0.7))
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(c.item.title + ", " + tone.title)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("box-prize-" + c.id)
    }

    private func counter(stock: Int) -> some View {
        let height: CGFloat = scan != nil && xray ? 96 : 120
        return VStack(spacing: MB.Space.m) {
            ZStack {
                MBStoreRays(color: MBStoreTone.gold, size: 300, strength: 0.25)
                BoxPicture(kind: current, size: height)
                    .overlay { if working && xray && scan == nil { sweep(height: height) } }
                    .animation(MBMotion.enter, value: height)
            }
            .frame(height: height + MB.Space.s)
            .clipped()
            if xray, let scan, let entry = xrayEntry(scan.result) {
                VStack(spacing: MB.Space.xs) {
                    LootFlipCard(entry: entry, faceUp: true, width: 110)
                        .transition(.opacity.combined(with: .offset(y: 10)))
                    RewardFacts(item: Unlockable(scan.result), rarity: scan.result.rarity)
                    if scan.result.guaranteed { Text("A guaranteed rare.").storeText(.note, MBStoreTone.gold) }
                }
            } else if !showsBlurbLast {
                story(stock: stock)
            }
            if xray, let why = session.problem { Text(why).storeText(.note, MBStoreTone.urgent).multilineTextAlignment(.center) }
        }
    }

    private var showsBlurbLast: Bool { event != nil && !xray }

    private func story(stock: Int) -> some View {
        VStack(spacing: MB.Space.m) {
            Text(xray ? "X-ray shows the item inside this box before you pay. It is free." : current.blurb)
                .storeText(.body, MBStoreTone.soft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(statusLine(stock)).storeText(.note, MBStoreTone.faint).multilineTextAlignment(.center)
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
                MBConfirmButton(title: "Buy · \(StoreText.gold(current.price))", doneTitle: "Bought", tone: .gold) {
                    if session.available < current.price { ask(gold: current.price) } else { present(.scanned(current)) }
                }
                .accessibilityIdentifier("box-xray-buy")
            } else {
                Button { Task { await scanBox() } } label: { Text("X-ray the box") }
                    .buttonStyle(MBStoreGoldButtonStyle(wide: true))
                    .disabled(working)
                    .accessibilityIdentifier("box-xray")
            }
        } else {
            VStack(spacing: MB.Space.s) {
                Button { tap(one) } label: { primaryLabel(one, stock: stock) }
                    .buttonStyle(MBStoreGoldButtonStyle(wide: true))
                    .disabled(!current.isPaid && stock == 0)
                    .accessibilityHint(!current.isPaid && stock == 0 ? "You have no Season boxes right now." : "")
                    .accessibilityIdentifier("box-open")
                if !one.needsGold {
                    Button { tap(ten) } label: { Text(tenTitle(ten)) }
                        .buttonStyle(MBStoreQuietButtonStyle(wide: true))
                        .disabled(!current.isPaid && !ten.possible)
                        .accessibilityIdentifier("box-open-ten")
                }
            }
        }
    }

    @ViewBuilder private func primaryLabel(_ plan: BoxPlan, stock: Int) -> some View {
        if plan.needsGold {
            Text("Get gold")
        } else if stock > 0 || !current.isPaid {
            Text("Open box")
        } else {
            StoreCoinLabel(lead: "Open for", amount: current.price)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Open box for " + StoreText.gold(current.price))
        }
    }

    private func tenTitle(_ plan: BoxPlan) -> String {
        plan.cost > 0 ? "Open 10 · \(StoreText.gold(plan.cost))" : "Open 10"
    }

    private func tap(_ plan: BoxPlan) {
        if plan.needsGold { ask(gold: plan.cost); return }
        guard plan.possible else { return }
        guard plan.asksFirst else { present(.open(current, count: plan.count)); return }
        let offer: GoldOffer = GoldOffer(title: "Open \(plan.count) \(current.title)es?",
                                         effect: plan.stock > 0 ? "Uses your \(plan.stock) in stock and buys \(plan.toPay) more." : "Buys and opens \(plan.count) boxes one by one now.",
                                         price: plan.cost, icon: "art:" + BoxPicture.name(current))
        StorePurchase.ask(offer: offer, pending: $pending, priceShown: true, onShort: { ask(gold: $0) }) {
            StorePurchase.afterPopup { present(.open(current, count: plan.count)) }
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
        if current.isPaid { return "\(StoreText.gold(session.available)) available." }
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
        await session.scan(current)
        working = false
    }
}
