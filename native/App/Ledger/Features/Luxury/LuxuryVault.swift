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
        let use: String
        let weekly: Double
        var monthly: Double { weekly * 52 / 12 }
    }

    let worth: Double
    let paid: Double
    let change: Double
    let count: Int
    let upkeep: Double
    let pieces: [Niche]
    var earned: Double { pieces.reduce(0) { $0 + $1.monthly } }

    static func make(_ e: GameEngine) -> LuxuryVaultSummary {
        let list: [Luxury.Piece] = e.luxuryPieces
        let worth: Double = list.reduce(0) { $0 + $1.value }
        let paid: Double = list.reduce(0) { $0 + $1.paid }
        let niches: [Niche] = list.map { (p: Luxury.Piece) -> Niche in
            Niche(id: p.id, name: p.item.name, value: p.value, change: p.value - p.paid, percent: LuxuryFacts.percent(p.gain),
                  photo: ArtLibrary.luxurySource(itemID: p.item.id), use: p.use, weekly: p.weeklyIncome)
        }
        return LuxuryVaultSummary(worth: worth, paid: paid, change: worth - paid, count: list.count, upkeep: Luxury.upkeepPerMonth(e.state), pieces: niches)
    }
}

extension LuxuryVaultSummary {
    static var emptyPicture: ArtSource? {
        Luxury.categories.lazy.flatMap { $0.items }.compactMap { ArtLibrary.luxurySource(itemID: $0.id) }.first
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

struct LuxuryVaultTab: View {
    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbTabTopTap) private var topTap
    @State private var position = ScrollPosition(edge: .top)
    var top: CGFloat
    var onInspect: (Int) -> Void
    var onShowroom: () -> Void
    @State private var arrivals: Set<Int> = []

    var body: some View {
        if let e = store.engine, let s = store.summary("luxury.vault", { (e: GameEngine) -> LuxuryVaultSummary in LuxuryVaultSummary.make(e) }) {
            ScrollView {
                LazyVStack(spacing: MB.Space.xl) {
                LuxurySections(pieces: LuxurySections.total, tab: .vault, show: { (t: LuxuryView.Tab) in if t == .showroom { onShowroom() } })
                header(s, e.homeCurrency)
                MuseumEntryRow()
                if s.pieces.isEmpty {
                    VStack(spacing: MB.Space.l) {
                        LuxuryPhotoHeader(source: LuxuryVaultSummary.emptyPicture)
                            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
                            .accessibilityHidden(true)
                        Text("What you buy in the showroom is kept here.").mbText(.body, color: MB.inkSoft)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Open the showroom", action: onShowroom)
                            .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("empty-vault")
                } else {
                    MBFigureGrid(items: [
                        MBFigureItem(label: "Pieces", value: "\(s.count)"),
                        MBFigureItem(label: "Upkeep a month", value: e.homeCurrency.compact(s.upkeep)),
                        MBFigureItem(label: "Earned a month", value: e.homeCurrency.compact(s.earned), tint: s.earned > 0 ? MB.gain : MB.ink)
                    ])
                    .padding(.vertical, MB.Space.l)
                    .overlay(alignment: .top) { MBHairline() }
                    .overlay(alignment: .bottom) { MBHairline() }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("luxury-vault-figures")
                    piece(s.pieces[0]) { plate(s.pieces[0], e.homeCurrency) }
                    ForEach(LuxuryShelf.rows(count: s.pieces.count, wides: false)) { (row: LuxuryShelf.Row) in
                        pair(row, s, e.homeCurrency)
                    }
                }
                }
                .padding(.horizontal, MB.Space.xl)
                .padding(.top, top + MB.Space.l)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollPosition($position)
            .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
            .onChange(of: topTap) { _, _ in withAnimation(MBMotion.enter) { position.scrollTo(edge: .top) } }
            .animation(MBMotion.exit, value: s.pieces.map { $0.id })
            .onAppear { arrivals = LuxuryVaultSeen.arrivals(s.pieces.map { $0.id }) }
        }
    }

    private func header(_ s: LuxuryVaultSummary, _ currency: Currency) -> some View {
        VStack(spacing: MB.Space.s) {
            Text("Your collection").mbText(.overline, color: MB.brass)
            MBMoney(amount: s.worth, currency: currency, role: .dashFigure, countsUp: true)
            if s.count > 0 {
                Text(currency.change(s.change, compact: true) + " on what you paid").mbText(.caption, color: MB.change(s.change))
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("luxury-vault-worth")
    }

    private func line(_ p: LuxuryVaultSummary.Niche, _ currency: Currency) -> String {
        LuxuryShelf.useLine(use: p.use, earnsText: p.weekly > 0 ? currency.compact(p.monthly) : nil)
    }

    private func plate(_ p: LuxuryVaultSummary.Niche, _ currency: Currency) -> some View {
        LuxuryHeroPlate(source: p.photo, title: p.name, line: line(p, currency) + " \u{00B7} " + p.percent + " on what you paid",
                        price: currency.compact(p.value), tag: arrivals.contains(p.id) ? "New" : nil, height: 220)
    }

    private func pair(_ row: LuxuryShelf.Row, _ s: LuxuryVaultSummary, _ currency: Currency) -> some View {
        let stacks: Bool = type.isAccessibilitySize
        let layout: AnyLayout = stacks ? AnyLayout(VStackLayout(spacing: MB.Space.page)) : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.l))
        return layout {
            ForEach(row.indices, id: \.self) { (i: Int) in
                let p: LuxuryVaultSummary.Niche = s.pieces[i]
                piece(p) {
                    LuxuryTile(source: p.photo, title: p.name, price: currency.compact(p.value),
                               lines: [p.percent + " on what you paid", line(p, currency)], tag: nil, isNew: arrivals.contains(p.id))
                }
            }
            if row.indices.count == 1 && !stacks { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
        }
    }

    private func piece<Face: View>(_ p: LuxuryVaultSummary.Niche, @ViewBuilder face: () -> Face) -> some View {
        Button { MBHaptics.play(.tick); onInspect(p.id) } label: { face() }
            .buttonStyle(MBScalePressStyle())
            .accessibilityIdentifier("luxury-inspect-\(p.id)")
            .transition(.mbCard)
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
        func short(_ v: Double) -> String { cur.compact(v) }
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
            useDetail: uses.first { $0.id == p.use }?.detail, isCastle: p.item.id == "e5", castleOpen: castleOpen, museumUntil: museum,
            sellQuote: e.luxurySellQuote(pieceID: p.id), sellFeePercent: Int(saturating: (Luxury.sellFee * 100).rounded()), dinner: dinner,
            isIsland: p.item.id == "e2")
    }
}

struct LuxuryInspectSheet: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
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
            VStack(alignment: .leading, spacing: MB.Space.l) {
                photo(s)
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        LuxuryPieceTitle(category: s.category, name: s.name)
                        Text(s.useLine).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    MBFigureGrid(items: [
                        MBFigureItem(label: "Value now", value: e.homeCurrency.compact(s.piece.value), tint: MB.brass),
                        MBFigureItem(label: "Value change", value: LuxuryFacts.percent(s.piece.gain), tint: MB.change(s.piece.value - s.piece.paid))
                    ], columns: 2)
                    LuxuryRuled(title: "Details") {
                        MBRowStack(inset: 0) {
                            ForEach(s.facts) { (f: LuxuryInspectSummary.Fact) in
                                MBRow(title: f.label) { Text(f.value).mbText(.body).multilineTextAlignment(.trailing) }
                            }
                        }
                    }
                    if s.showUse { useBlock(s) }
                    if s.isCastle { castleBlock(s) }
                    LendPieceSection(engine: e, piece: s.piece)
                    actions(s, e)
                }
                .padding(.horizontal, MB.Space.page)
            }
            .mbSheetFooter { footer(s) }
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
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("luxury-inspect-sheet")
        }
    }

    private func photo(_ s: LuxuryInspectSummary) -> some View {
        LuxuryPhotoHeader(source: s.photo)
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
                                message: "Costs \(store.compact(q.cost)) from your cash. Warms the three suppliers you know least. Possible once every four weeks.",
                                button: "Host for \(store.compact(q.cost))", amount: q.cost, currency: e.homeCurrency, tone: .prestige, icon: "wineglass") {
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
        if let quote = s.sellQuote {
            MBConfirmButton(title: "Sell for " + store.compact(quote), doneTitle: "Sold", tone: .danger, identifier: "luxury-sell", action: { sell(s) })
        } else {
            Text("Not for sale now.").mbText(.caption, color: MB.inkFaint)
        }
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
        withAnimation(MBMotion.dim) { grey = true }
        store.show("Sold for \(store.amount(v)).", tone: "good")
        Task { @MainActor in
            await MBMotion.sleep(0.9)
            dismiss()
        }
    }
}
