import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct LuxuryVaultSummary: ScreenSummary {
    struct Niche: Equatable, Sendable, Identifiable {
        let id: Int
        let name: String
        let value: Double
        let change: Double
        let percent: String
        let photo: ArtSource?
    }

    let worth: Double
    let paid: Double
    let change: Double
    let count: Int
    let upkeep: Double
    let pieces: [Niche]

    static func make(_ e: GameEngine) -> LuxuryVaultSummary {
        let list: [Luxury.Piece] = e.luxuryPieces
        let worth: Double = list.reduce(0) { $0 + $1.value }
        let paid: Double = list.reduce(0) { $0 + $1.paid }
        let niches: [Niche] = list.map { (p: Luxury.Piece) -> Niche in
            Niche(id: p.id, name: p.item.name, value: p.value, change: p.value - p.paid, percent: LuxuryFacts.percent(p.gain),
                  photo: ArtLibrary.luxurySource(itemID: p.item.id))
        }
        return LuxuryVaultSummary(worth: worth, paid: paid, change: worth - paid, count: list.count, upkeep: Luxury.upkeepPerMonth(e.state), pieces: niches)
    }
}

@MainActor enum LuxuryVaultSeen {
    static var ids: Set<Int> = []

    static func arrivals(_ now: [Int]) -> Set<Int> {
        let fresh: Set<Int> = Set(now).subtracting(ids)
        ids = Set(now)
        return fresh
    }
}

struct LuxuryNiche: View, Equatable {
    var piece: LuxuryVaultSummary.Niche
    var isNew: Bool
    var currency: Currency

    static func == (a: LuxuryNiche, b: LuxuryNiche) -> Bool { a.piece == b.piece && a.isNew == b.isNew }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            LuxuryPicture(source: piece.photo, fit: true)
                .padding(MB.Space.xs)
                .frame(height: 96)
                .background(RadialGradient(colors: [MB.brassHi.opacity(0.12), .clear], center: .top, startRadius: 0, endRadius: 90))
                .mbWell(radius: MB.Radius.well)
            Text(piece.name).mbText(.name).lineLimit(2).multilineTextAlignment(.leading)
            MBRollingFigure(value: piece.value, currency: currency, role: .rowFigure, kind: .amount, feedback: false)
            MBPill(text: piece.percent, direction: piece.change >= 0 ? .up : .down)
        }
        .padding(MB.Space.s)
        .frame(maxWidth: .infinity, minHeight: 168, maxHeight: 168, alignment: .topLeading)
        .mbCard(lift: .flat)
        .overlay(alignment: .topTrailing) { if isNew { MBNewDot().padding(MB.Space.s) } }
    }
}

struct LuxuryVaultTab: View {
    @Environment(GameStore.self) var store
    var onInspect: (Int) -> Void
    var onShowroom: () -> Void
    @State private var arrivals: Set<Int> = []

    var body: some View {
        if let e = store.engine, let s = store.summary("luxury.vault", { (e: GameEngine) -> LuxuryVaultSummary in LuxuryVaultSummary.make(e) }) {
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    header(s, e.homeCurrency)
                    if s.pieces.isEmpty {
                        MBEmptyState(drawing: .glyph(.emptyVault), title: "What you buy in the showroom is kept here.",
                                     actionTitle: "Open the showroom", action: onShowroom)
                            .frame(maxWidth: .infinity, minHeight: 360)
                            .padding(.top, MB.Space.xxl)
                            .accessibilityIdentifier("empty-vault")
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.m), GridItem(.flexible(), spacing: MB.Space.m)], spacing: MB.Space.m) {
                            ForEach(s.pieces) { (p: LuxuryVaultSummary.Niche) in
                                Button { MBHaptics.play(.tick); onInspect(p.id) } label: {
                                    LuxuryNiche(piece: p, isNew: arrivals.contains(p.id), currency: e.homeCurrency).equatable()
                                }
                                .buttonStyle(MBPressStyle())
                                .accessibilityIdentifier("luxury-inspect-\(p.id)")
                                .transition(.mbCard)
                            }
                        }
                        .animation(MBMotion.exit, value: s.pieces.map { $0.id })
                    }
                }
                .padding(.horizontal, MB.Space.page).padding(.top, MB.Space.s).padding(.bottom, MB.Space.xl)
            }
            .scrollIndicators(.hidden)
            .onAppear { arrivals = LuxuryVaultSeen.arrivals(s.pieces.map { $0.id }) }
        }
    }

    private func header(_ s: LuxuryVaultSummary, _ currency: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBHeroFigure(label: "Collection worth", amount: s.worth, currency: currency, delta: s.count > 0 ? s.change : nil, deltaCaption: "on what you paid")
            Text((s.count == 1 ? "1 piece" : "\(s.count) pieces") + " \u{00B7} " + currency.short(s.upkeep).tidyMoney + " a month to keep")
                .mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .mbCard()
    }
}

struct LuxuryInspectSummary: ScreenSummary {
    struct Fact: Equatable, Sendable, Identifiable {
        let label: String
        let value: String
        var id: String { label }
    }

    let piece: Luxury.Piece
    let name: String
    let category: String
    let photo: ArtSource?
    let useLine: String
    let facts: [Fact]
    let uses: [Luxury.Use]
    let showUse: Bool
    let useDetail: String?
    let isCastle: Bool
    let castleOpen: Bool
    let museumUntil: String?
    let sellQuote: Double?
    let sellFeePercent: Int
    let dinner: DinnerQuote?
    let isIsland: Bool

    struct DinnerQuote: Equatable, Sendable {
        let cost: Double
        let waitWeeks: Int
    }

    static func make(_ e: GameEngine, piece p: Luxury.Piece) -> LuxuryInspectSummary {
        let cur: Currency = e.homeCurrency
        func short(_ v: Double) -> String { cur.short(v).tidyMoney }
        let rec: JSONValue? = e.state.rest["lux"]?.array.first { $0["id"].int == p.id }
        let vintage: String = rec.flatMap { r in r["vint"].isNull ? nil : Luxury.vintageWord(r["vint"].double) } ?? "A normal year until the harvest"
        let castleOpen: Bool = (rec?["mode"].string ?? "open") != "private"

        var parts: [String] = ["Bought for " + short(p.paid)]
        if p.companyID != 0, let c = e.state.company(p.companyID) { parts.append("owned by " + c.name) }
        switch p.use {
        case "charter": parts.append("chartered out")
        case "rent": parts.append("rented out")
        case "museum": parts.append("at the museum until " + GameCalendar.monthString(week: p.until))
        default: break
        }
        if p.weeklyIncome > 0 { parts.append(short(p.weeklyIncome * 52 / 12) + " a month") }

        var facts: [Fact] = [
            Fact(label: "Bought", value: GameCalendar.monthString(week: p.week) + " for " + short(p.paid)),
            Fact(label: "Upkeep and insurance", value: short(p.item.upkeep * p.paid / 12) + " a month")
        ]
        if p.companyID != 0 {
            facts.append(Fact(label: "In the company's books", value: short(p.bookValue)))
            facts.append(Fact(label: "Benefit tax on your salary", value: short(Luxury.benefitPerYear(p, e.state)) + " a year"))
        }
        if let est = Luxury.estateInfo(p.item.id) {
            facts.append(Fact(label: est.what, value: "about " + short(p.value * est.yearly / 12) + " a month"))
            if p.item.id == "e1" { facts.append(Fact(label: "This year", value: vintage)) }
        }
        let uses: [Luxury.Use] = Luxury.uses(for: p.item.category)
        let dinner: DinnerQuote? = p.item.category == "yachts" && p.companyID == 0 ? e.yachtDinnerQuote().map { DinnerQuote(cost: $0.cost, waitWeeks: $0.waitWeeks) } : nil
        let museum: String? = p.use == "museum" && p.until > e.state.week ? GameCalendar.monthString(week: p.until) : nil
        return LuxuryInspectSummary(
            piece: p, name: p.item.name, category: LuxuryFacts.categoryName(p.item), photo: ArtLibrary.luxurySource(itemID: p.item.id),
            useLine: parts.joined(separator: " \u{00B7} "), facts: facts, uses: uses, showUse: !uses.isEmpty && p.use != "museum",
            useDetail: uses.first { $0.id == p.use }?.detail.tidyMoney, isCastle: p.item.id == "e5", castleOpen: castleOpen, museumUntil: museum,
            sellQuote: e.luxurySellQuote(pieceID: p.id), sellFeePercent: Int(saturating: (Luxury.sellFee * 100).rounded()), dinner: dinner,
            isIsland: p.item.id == "e2")
    }
}

struct LuxuryInspectSheet: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    @Environment(\.mbMotion) private var motion
    var pieceID: Int
    @State private var pending: PendingAction? = nil
    @State private var useChoice: String? = nil
    @State private var castleChoice: Bool? = nil
    @State private var frozen: LuxuryInspectSummary? = nil
    @State private var sealed = false
    @State private var grey = false

    private func summary(_ e: GameEngine) -> LuxuryInspectSummary? {
        if let frozen { return frozen }
        guard let p = e.luxuryPieces.first(where: { $0.id == pieceID }) else { return nil }
        return store.summary("luxury.inspect.\(pieceID)", { (e: GameEngine) -> LuxuryInspectSummary in LuxuryInspectSummary.make(e, piece: p) })
    }

    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }

    var body: some View {
        if let e = store.engine, let s = summary(e) {
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    photo(s)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(s.category).mbText(.caption, color: MB.inkSoft)
                        Text(s.name).mbText(.screenTitle).accessibilityAddTraits(.isHeader)
                    }
                    Text(s.useLine).mbText(.caption, color: MB.inkSoft)
                    MBRowStack {
                        ForEach(s.facts) { (f: LuxuryInspectSummary.Fact) in
                            MBRow(title: f.label) { Text(f.value).mbText(.body).multilineTextAlignment(.trailing) }
                        }
                    }
                    if s.showUse { useBlock(s) }
                    if s.isCastle { castleBlock(s) }
                    LendPieceSection(engine: e, piece: s.piece)
                    actions(s, e)
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.l)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) { footer(s) }
            .mbConfirm($pending)
            .onChange(of: useChoice) { _, v in
                guard let v, v != s.piece.use else { return }
                _ = store.act { $0.setLuxuryUse(pieceID: s.piece.id, use: v.isEmpty ? nil : v) }
                store.saved(v.isEmpty ? "\(s.name) is kept for yourself." : "\(s.name): \(s.uses.first { $0.id == v }?.name.lowercased() ?? v).")
            }
            .onChange(of: castleChoice) { _, v in
                guard let v, v != s.castleOpen else { return }
                _ = store.act { $0.setCastleOpen(pieceID: s.piece.id, open: v) }
                store.saved(v ? "the castle is open for events." : "the castle is private.")
            }
            .accessibilityIdentifier("luxury-inspect-sheet")
        }
    }

    private func photo(_ s: LuxuryInspectSummary) -> some View {
        LuxuryPicture(source: s.photo)
            .aspectRatio(1 / 0.62, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            .saturation(grey ? 0 : 1)
            .overlay(alignment: .bottom) {
                MBSeal(text: "Sold", feel: nil, cue: nil).mbSealLand(sealed).padding(.bottom, MB.Space.m)
            }
    }

    private func useBlock(_ s: LuxuryInspectSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Use").mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: Binding<String>(get: { useChoice ?? s.piece.use }, set: { useChoice = $0 }), items: [""] + s.uses.map { $0.id },
                        title: { (id: String) -> String in id.isEmpty ? "Keep it" : (s.uses.first { $0.id == id }?.name ?? id) }, style: .tabs, label: "Use")
            if let d = s.useDetail { Text(d).mbText(.caption, color: MB.inkSoft) }
        }
    }

    private func castleBlock(_ s: LuxuryInspectSummary) -> some View {
        MBSegmented(selection: Binding<Bool>(get: { castleChoice ?? s.castleOpen }, set: { castleChoice = $0 }), items: [true, false],
                    title: { (open: Bool) -> String in open ? "Open for events" : "Keep it private" }, style: .tabs, label: "Castle")
    }

    @ViewBuilder private func actions(_ s: LuxuryInspectSummary, _ e: GameEngine) -> some View {
        HStack(spacing: MB.Space.s) {
            if let q = s.dinner {
                Button(q.waitWeeks > 0 ? "Dinner in \(q.waitWeeks) wk" : "Host a dinner") { askDinner(q, e) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small)).disabled(q.waitWeeks > 0)
            }
            if s.isIsland {
                Button("Host a retreat") { askRetreat(e) }.buttonStyle(MBSecondaryButtonStyle(size: .small))
                Button("A week off") { askWeekOff() }.buttonStyle(MBSecondaryButtonStyle(size: .small))
            }
            if let until = s.museumUntil { Text("At the museum until " + until).mbText(.caption, color: MB.inkSoft) }
        }
    }

    private func askDinner(_ q: LuxuryInspectSummary.DinnerQuote, _ e: GameEngine) {
        pending = PendingAction(title: "Host a dinner on board?",
                                message: "Costs \(store.short(q.cost)) from your cash. Warms the three suppliers you know least. Possible once every four weeks.",
                                button: "Host for \(store.short(q.cost))", amount: q.cost, currency: e.homeCurrency, tone: .prestige, icon: "wineglass") {
            switch store.act({ $0.hostYachtDinner() }) {
            case .ok(let guests)?: store.show(guests.isEmpty ? "A quiet evening on board: you know nobody to invite yet." : "Aboard: " + guests.joined(separator: ", ") + ".", tone: "good")
            case .wait?: store.show("Your last dinner was less than four weeks ago.", tone: "warn")
            case .notEnoughCash?: store.show("Not enough cash for the dinner.", tone: "warn")
            default: store.show("Not possible.", tone: "warn")
            }
        }
    }

    private func askRetreat(_ e: GameEngine) {
        pending = PendingAction(title: "Host a retreat on the island?", message: "Paid from your cash. Possible once every three months.", button: "Host",
                                amount: Luxury.retreatCost(e.homeCurrency), currency: e.homeCurrency, tone: .prestige, icon: "sun.max") {
            switch store.act({ $0.hostIslandRetreat() }) {
            case .ok?: store.show("A retreat on the island.", tone: "good")
            case .wait?: store.show("Your last retreat was less than three months ago.", tone: "warn")
            case .notEnoughCash?: store.show("Not enough cash for the retreat.", tone: "warn")
            default: store.show("Not possible right now.", tone: "warn")
            }
        }
    }

    private func askWeekOff() {
        pending = PendingAction(title: "Take next week off?", message: "You spend next week on the island. Your companies run without you for the week.", button: "Take the week") {
            switch store.act({ $0.takeWeekOffOnIsland() }) {
            case .ok?: store.show("You are away next week.", tone: "good")
            default: store.show("You are already taking next week off.", tone: "warn")
            }
        }
    }

    @ViewBuilder private func footer(_ s: LuxuryInspectSummary) -> some View {
        VStack(spacing: MB.Space.s) {
            if let quote = s.sellQuote {
                MBHoldButton(title: "Hold to sell for " + store.short(quote), doneTitle: "Sold", tone: .danger, identifier: "luxury-sell", action: { sell(s) })
            } else {
                Text("Not for sale now.").mbText(.caption, color: MB.inkFaint)
            }
        }
        .padding(.horizontal, MB.Space.page).padding(.top, MB.Space.m).padding(.bottom, MB.Space.m)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [MB.ground.opacity(0), MB.ground], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3)))
    }

    private func sell(_ s: LuxuryInspectSummary) {
        frozen = s
        let v: Double = store.act { $0.sellLuxury(pieceID: s.piece.id) } ?? 0
        guard v > 0 else {
            frozen = nil
            store.show("It cannot be sold right now.", tone: "bad")
            return
        }
        sealed = true
        withAnimation(motion.reduceMotion ? MBMotion.fade : .easeInOut(duration: 0.4 / MBMotion.speed)) { grey = true }
        store.show("Sold for \(store.money(v)).", tone: "good")
        Task { @MainActor in
            await Motion.sleep(0.9)
            dismiss()
        }
    }
}
