import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct UsedCarPageSummary: Equatable {
    struct Figure: Identifiable {
        var id: String { label }
        var label: String
        var value: String
        var sub: String
    }

    struct Offer {
        var who: String
        var price: Double
        var weeks: Int
        var note: String
        var contact: Persona?
    }

    var title: String
    var family: String
    var status: String
    var statusState: MBStatusPill.State
    var weeksText: String
    var reserved: Bool
    var stuck: Bool
    var carStatus: String
    var figures: [Figure]
    var asking: Double
    var fair: Double
    var breakEven: Double
    var lo: Double
    var hi: Double
    var step: Double
    var cur: Currency
    var repairQuote: Double
    var repairsKnownNow: Bool
    var garageName: String
    var garageDue: String
    var repairOffer: Offer?
    var reservedNote: String
    var offerID: Int?
    var offerPrice: Double
    var offerDiff: Double
    var costBasis: Double
    var signature: String

    static func == (a: UsedCarPageSummary, b: UsedCarPageSummary) -> Bool { a.signature == b.signature }

    static func make(engine e: GameEngine, companyID: Int, carID: Int) -> UsedCarPageSummary? {
        guard let co = e.state.company(companyID),
              let car = e.usedCarStock(companyID: companyID).first(where: { (c: UsedCarStockItem) -> Bool in c.id == carID }) else { return nil }
        let cur: Currency = e.currency(for: co)
        let q: UsedCarQuote? = e.usedCarQuote(companyID: companyID, carID: carID, price: car.askingPrice)
        let known: Bool = q?.repairsKnown ?? car.inspected
        let repairs: String = !known ? "Not known" : (car.repairs <= 0 && car.repairQuote <= 0 ? "None" : usedCarMoney(max(car.repairs, car.repairQuote), cur))
        let repairSub: String = !known ? "not inspected" : (car.status == "repair" ? "ordered" : (car.status == "quoted" ? "quoted" : (car.repairs > 0 ? "paid" : "")))
        let ahead: String = q.map { (x: UsedCarQuote) -> String in "+ " + usedCarMoney(x.holdingAhead, cur) + " ahead" } ?? ""
        let figures: [Figure] = [
            Figure(label: "Bought for", value: usedCarMoney(car.purchasePrice, cur), sub: ""),
            Figure(label: "Repairs", value: repairs, sub: repairSub),
            Figure(label: "Holding so far", value: usedCarMoney(car.holdingSoFar, cur), sub: ahead),
            Figure(label: "Fair value", value: usedCarMoney(car.fairValue, cur), sub: ""),
        ]
        var state: MBStatusPill.State = .ok
        switch car.status {
        case "repair": state = .tight
        case "quoted", "new": state = .live
        default: break
        }
        let fair: Double = max(car.fairValue, 1)
        let offerMessage: Message? = e.state.inbox.first { (m: Message) -> Bool in
            m.status == "open" && m.actionID == UsedCarDealer.offerAction && m.companyID == companyID && m.value("data")["car"].int == carID
        }
        let offerPrice: Double = offerMessage?.value("data")["price"].double ?? 0
        var repairOffer: Offer?
        if car.status == "quoted" {
            let o: UsedCarRepairOffer? = e.usedCarRepairOffer(companyID: companyID, carID: carID)
            let weeks: Int = o?.weeks ?? 1
            let own: String = (o?.isOwn ?? false) ? "Your own company, at the group price." : "An independent garage at the market price."
            repairOffer = Offer(who: o?.supplierName ?? "A garage", price: o?.price ?? car.repairQuote, weeks: weeks,
                                note: own + " About \(weeks) \(weeks == 1 ? "week" : "weeks").", contact: o?.contact)
        }
        let reservedNote: String = car.reserved ? "A customer reserved it at " + usedCarMoney(car.reservedPrice, cur) + ". It sells to them at that price when the repair is done." : ""
        let due: String = car.repairWeeksLeft <= 1 ? "this week or next" : "\(car.repairWeeksLeft) weeks"
        let signature: String = [car.status, "\(car.askingPrice)", "\(car.repairs)", "\(car.repairQuote)", "\(car.repairWeeksLeft)", "\(car.holdingSoFar)",
                                 "\(car.reserved)", "\(car.stuck)", "\(offerMessage?.id ?? -1)", "\(car.inspected)"].joined(separator: "|")
        return UsedCarPageSummary(
            title: car.title, family: car.family, status: usedCarStatusText(car), statusState: state,
            weeksText: "\(car.weeksInStock) \(car.weeksInStock == 1 ? "week" : "weeks") in the yard", reserved: car.reserved, stuck: car.stuck,
            carStatus: car.status, figures: figures, asking: car.askingPrice, fair: fair, breakEven: car.purchasePrice + car.repairs,
            lo: fair * 0.7, hi: fair * 1.4, step: max(1, cur.scaledPrice(50)), cur: cur, repairQuote: car.repairQuote, repairsKnownNow: known,
            garageName: car.repairSupplierName.isEmpty ? "Garage" : car.repairSupplierName, garageDue: due, repairOffer: repairOffer,
            reservedNote: reservedNote, offerID: offerMessage?.id, offerPrice: offerPrice, offerDiff: offerPrice - car.costBasis,
            costBasis: car.costBasis, signature: signature)
    }
}

struct UsedCarLiveQuote {
    var odds: Double
    var weeks: Double
    var profit: Double
    var repairsKnown: Bool

    static func from(_ q: UsedCarQuote) -> UsedCarLiveQuote {
        UsedCarLiveQuote(odds: q.weeklyOdds, weeks: q.expectedWeeks, profit: q.profit, repairsKnown: q.repairsKnown)
    }

    static func interpolated(_ samples: [UsedCarQuote], at price: Double) -> UsedCarLiveQuote? {
        guard let first = samples.first, let last = samples.last else { return nil }
        if price <= first.price { return from(first) }
        if price >= last.price { return from(last) }
        guard let i = samples.firstIndex(where: { (s: UsedCarQuote) -> Bool in s.price >= price }), i > 0 else { return from(last) }
        let a: UsedCarQuote = samples[i - 1]
        let b: UsedCarQuote = samples[i]
        let t: Double = (price - a.price) / max(b.price - a.price, .leastNonzeroMagnitude)
        func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
        return UsedCarLiveQuote(odds: mix(a.weeklyOdds, b.weeklyOdds), weeks: mix(a.expectedWeeks, b.expectedWeeks),
                                profit: a.profit + (price - a.price), repairsKnown: a.repairsKnown)
    }
}

struct UsedCarPageView: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbMotion) private var motion
    var companyID: Int
    var carID: Int
    @State private var draft: Double?
    @State private var typed = ""
    @State private var pending: PendingAction?
    @State private var samples: [UsedCarQuote] = []
    @State private var exact: UsedCarQuote?
    @State private var lastRefine: Double = 0
    @State private var commitTask: Task<Void, Never>?
    @State private var lastSeen: UsedCarPageSummary?
    @State private var sold = false
    @State private var wholesalerPending = false

    var body: some View {
        let current: UsedCarPageSummary? = (store.memo("usedcar-page-\(companyID)-\(carID)") { (e: GameEngine) -> UsedCarPageSummary? in
            UsedCarPageSummary.make(engine: e, companyID: companyID, carID: carID)
        }) ?? nil
        let shown: UsedCarPageSummary? = current ?? (sold ? lastSeen : nil)
        Group {
            if let s = shown {
                content(s)
            } else {
                MBEmptyState.nothingFound(title: "This car is no longer in your yard", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .mbScreen(title: shown?.title ?? "Car", subtitle: shown?.status ?? "")
        .mbConfirm($pending)
        .onAppear {
            lastSeen = current
            refreshSamples()
        }
        .onChange(of: current) { _, new in
            if let new {
                lastSeen = new
                refreshSamples()
            } else if lastSeen != nil && !sold {
                land()
            }
        }
        .onChange(of: draft) { _, new in
            guard let new else { return }
            refine(new, force: false)
            scheduleCommit(new)
        }
    }

    private func content(_ s: UsedCarPageSummary) -> some View {
        let price: Double = min(max(draft ?? s.asking, s.lo), s.hi)
        let live: UsedCarLiveQuote? = liveQuote(price)
        return MBScroll {
            hero(s)
            figureGrid(s)
            priceCard(s, price, live)
            repairBlock(s)
            offerBlock(s)
        }
    }

    private func hero(_ s: UsedCarPageSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBPictureBand(art: .file(UsedCarPhotos.name(family: s.family, title: s.title)), kind: s.weeksText, status: (s.status, s.statusState), height: 120)
                .padding(.horizontal, -MB.Space.l)
                .padding(.top, -MB.Space.l)
                .overlay(alignment: .center) {
                    if sold {
                        MBSeal(text: "Sold", feel: .sealThud, cue: .stamp)
                            .transition(motion.reduceMotion ? .opacity : .scale(scale: 1.6).combined(with: .opacity))
                    }
                }
            Text(s.title).mbText(.screenTitle, color: MB.ink)
            HStack(spacing: MB.Space.s) {
                if s.reserved { MBStatusPill(text: "Reserved", state: .live) }
                if s.stuck { MBStatusPill(text: "Stuck", state: .bad) }
            }
            if s.stuck { Text("Stuck: losing value faster.").mbText(.caption, color: MB.inkSoft) }
            if !s.reservedNote.isEmpty { Text(s.reservedNote).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func figureGrid(_ s: UsedCarPageSummary) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)], spacing: MB.Space.gutter) {
            ForEach(s.figures) { (f: UsedCarPageSummary.Figure) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(f.label).mbText(.caption, color: MB.inkSoft)
                    Text(f.value).mbText(.cardFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                    if !f.sub.isEmpty { Text(f.sub).mbText(.micro, color: MB.inkFaint) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func priceCard(_ s: UsedCarPageSummary, _ price: Double, _ live: UsedCarLiveQuote?) -> some View {
        let binding: Binding<Double> = Binding<Double>(get: { price }, set: { (v: Double) in
            draft = v
            typed = PriceInput.text(v, currency: s.cur)
        })
        let marks: [MBSliderMark] = [MBSliderMark(value: min(max(s.breakEven, s.lo), s.hi), label: "Break-even"), MBSliderMark(value: s.fair, label: "Fair")]
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack {
                Text("Asking price").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(s.cur.short(price)).mbText(.rowFigure, color: MB.inkSoft)
            }
            MBSlider(value: binding, range: s.lo...s.hi, step: s.step, marks: marks, label: "Asking price")
            MBField(text: $typed, suffix: "per car", isAmount: true)
                .onSubmit { applyTyped(s) }
                .onAppear { typed = PriceInput.text(price, currency: s.cur) }
            if let live {
                HStack(alignment: .center, spacing: MB.Space.l) {
                    MBRingGauge(value: live.odds, label: "Sells this week", tone: live.odds < 0.2 ? .caution : .brass, size: .s64,
                                centre: "\(Int((min(max(live.odds, 0), 1) * 100).rounded()))%")
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Sells this week").mbText(.name, color: MB.ink)
                        Text(waitText(live.weeks)).mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                        Text(live.profit >= 0 ? "Profit" : "Loss").mbText(.caption, color: MB.inkSoft)
                        MBRollingFigure(value: live.profit, currency: s.cur, role: .bigFigure, kind: .change)
                    }
                }
                if !live.repairsKnown { Text("Repairs not known yet.").mbText(.caption, color: MB.inkFaint) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func liveQuote(_ price: Double) -> UsedCarLiveQuote? {
        if let exact, abs(exact.price - price) < 0.5 { return .from(exact) }
        return UsedCarLiveQuote.interpolated(samples, at: price)
    }

    private func waitText(_ w: Double) -> String {
        if w > 52 { return "over a year" }
        if w < 1.5 { return "about a week" }
        return "about \(Int(saturating: w.rounded())) weeks"
    }

    private func refreshSamples() {
        guard let snap = store.engine, let s = lastSeen else { return }
        let cid: Int = companyID, id: Int = carID
        let lo: Double = s.lo, hi: Double = s.hi
        Task {
            let quotes: [UsedCarQuote] = await Task.detached(priority: .userInitiated) { () -> [UsedCarQuote] in
                (0..<16).compactMap { (i: Int) -> UsedCarQuote? in
                    snap.usedCarQuote(companyID: cid, carID: id, price: lo + (hi - lo) * Double(i) / 15)
                }
            }.value
            samples = quotes
            exact = nil
        }
    }

    private func refine(_ price: Double, force: Bool) {
        let now: Double = Date.timeIntervalSinceReferenceDate
        guard force || now - lastRefine >= 0.05, let snap = store.engine else { return }
        lastRefine = now
        let cid: Int = companyID, id: Int = carID
        Task {
            let q: UsedCarQuote? = await Task.detached(priority: .userInitiated) { () -> UsedCarQuote? in
                snap.usedCarQuote(companyID: cid, carID: id, price: price)
            }.value
            if let q { exact = q }
        }
    }

    private func scheduleCommit(_ price: Double) {
        commitTask?.cancel()
        commitTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if Task.isCancelled { return }
            refine(price, force: true)
            commit(price)
        }
    }

    private func applyTyped(_ s: UsedCarPageSummary) {
        guard let t = PriceInput.parse(typed, currency: s.cur, range: s.lo...s.hi) else { return }
        typed = PriceInput.text(t.value, currency: s.cur)
        draft = t.value
    }

    private func commit(_ price: Double) {
        let r: SettingResult? = store.act { (e: inout GameEngine) -> SettingResult in e.setUsedCarPrice(companyID: companyID, carID: carID, price: price) }
        if let why = r?.reason { MBHaptics.play(.refuse); store.show(why, tone: "warn") }
        draft = nil
    }

    @ViewBuilder private func repairBlock(_ s: UsedCarPageSummary) -> some View {
        if s.carStatus == "quoted", let o = s.repairOffer {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Repair").mbText(.cardTitle, color: MB.ink)
                MBRow(title: "Repair quote", subtitle: "What the faults cost at market price.", leading: {
                    MBIconView(.wrench, size: 20, color: MB.brass)
                }, trailing: {
                    Text(usedCarMoney(s.repairQuote, s.cur)).mbText(.rowFigure, color: MB.ink)
                })
                MBRow(title: o.who, subtitle: o.note, leading: {
                    MBIconView(.building, size: 20, color: MB.brass)
                }, trailing: {
                    Text(usedCarMoney(o.price, s.cur)).mbText(.rowFigure, color: MB.ink)
                })
                if let p = o.contact { PersonaCard(persona: p, role: "Garage") }
                Button("Send to repair") { askRepair(o, s.cur) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                Button("Sell as it is") { askAsIs() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        } else if s.carStatus == "repair" {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("At the garage").mbText(.cardTitle, color: MB.ink)
                MBRow(title: s.garageName, subtitle: "Paid when it is done", leading: {
                    MBIconView(.wrench, size: 20, color: MB.brass)
                }, trailing: {
                    Text(usedCarMoney(s.repairQuote, s.cur)).mbText(.rowFigure, color: MB.ink)
                })
                MBRow(title: "Back in", subtitle: "Customers can still reserve it meanwhile.", leading: {
                    MBIconView(.hourglass, size: 20, color: MB.brass)
                }, trailing: {
                    Text(s.garageDue).mbText(.rowFigure, color: MB.ink)
                })
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        } else if s.carStatus == "new" {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Inspection").mbText(.cardTitle, color: MB.ink)
                Text("Inspected next week, with a repair quote.").mbText(.body, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func askRepair(_ o: UsedCarPageSummary.Offer, _ cur: Currency) {
        let id: Int = carID, cid: Int = companyID
        pending = PendingAction(title: "Send to repair?", message: o.who + " repairs it for " + usedCarMoney(o.price, cur) + " in about \(o.weeks) \(o.weeks == 1 ? "week" : "weeks"). Customers can still reserve it meanwhile.",
                                button: "Send", amount: o.price, currency: cur, tone: .info, icon: "wrench.and.screwdriver") {
            let r: SettingResult? = store.act { (e: inout GameEngine) -> SettingResult in e.sendUsedCarToRepair(companyID: cid, carID: id) }
            if store.settle(r, "Sent to the garage.", tone: "good") { MBHaptics.play(.outcomeGood) }
        }
    }

    private func askAsIs() {
        let id: Int = carID, cid: Int = companyID
        pending = PendingAction(title: "Sell as it is?", message: "No repair is paid. Customers see the faults, so the car looks worth less and sells at a lower price.",
                                button: "Sell as it is", risk: "You cannot send it to repair afterwards.", tone: .info, icon: "tag") {
            let r: SettingResult? = store.act { (e: inout GameEngine) -> SettingResult in e.sellUsedCarAsIs(companyID: cid, carID: id) }
            store.settle(r, "It is for sale as it is.")
        }
    }

    @ViewBuilder private func offerBlock(_ s: UsedCarPageSummary) -> some View {
        if let offerID = s.offerID, !sold {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Wholesaler offer").mbText(.cardTitle, color: MB.ink)
                MBRow(title: "A wholesaler offers", subtitle: usedCarMoney(s.offerDiff, s.cur) + (s.offerDiff >= 0 ? " over what it cost you" : " under what it cost you"), leading: {
                    MBIconView(.handshake, size: 20, color: MB.brass)
                }, trailing: {
                    Text(usedCarMoney(s.offerPrice, s.cur)).mbText(.rowFigure, color: s.offerDiff >= 0 ? MB.gain : MB.loss)
                })
                Button("Sell to the wholesaler") { accept(offerID) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                Button("Keep the car") { keep(offerID) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func message(_ id: Int) -> Message? {
        store.engine?.state.inbox.first { (m: Message) -> Bool in m.id == id }
    }

    private func keep(_ id: Int) {
        guard let m = message(id) else { return }
        store.answer(m, option: 1)
    }

    private func accept(_ id: Int) {
        guard let m = message(id) else { return }
        wholesalerPending = true
        store.answer(m, option: 0)
        let stillHere: Bool = store.engine?.usedCarStock(companyID: companyID).contains { (c: UsedCarStockItem) -> Bool in c.id == carID } ?? true
        if stillHere {
            wholesalerPending = false
            store.show("The wholesaler's answer is in your inbox.", tone: "n")
        } else {
            land()
        }
    }

    private func land() {
        guard !sold else { return }
        withAnimation(MBMotion.reward) { sold = true }
        if wholesalerPending { store.show("Sold to the wholesaler.", tone: "good") }
        wholesalerPending = false
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            MBHaptics.play(.close)
            dismiss()
        }
    }
}
