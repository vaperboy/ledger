import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum SupplierSubject: Identifiable, Hashable {
    case line(String)

    var id: String {
        switch self {
        case .line(let l): return "line:" + l
        }
    }

    init?(id: String) {
        guard id.hasPrefix("line:") else { return nil }
        self = .line(String(id.dropFirst(5)))
    }
}

fileprivate enum SupplierRank: Int, CaseIterable, Hashable {
    case cheapest, reliable

    var title: String { self == .cheapest ? "Cheapest" : "Most reliable" }
}

private enum SupplierAction {
    case ownCompany(SupplyOfferRow)
    case listing(SupplyListing)
}

private struct SupplierChoice: Identifiable {
    var id: String
    var company: SupplierCompany
    var price: String
    var trust: Double?
    var delivery: String
    var cost: Double
    var current: Bool
    var blocked: String?
    var action: SupplierAction
    var fit: SupplyFit = .fine
    var modeName: String = ""
    var modes: [SupplierChoice] = []
    var name: String { company.name }
}

fileprivate struct SupplierSheet {
    var title: String
    var subtitle: String
    var currency: Currency
    var choices: [SupplierChoice]
    var governed: String?
    var lineID: String
    var lineTitle: String
    var need: Int
    var marketWeekly: Double
    var endFee: Double?
    var hasContract: Bool
    var generosity: SupplyGenerosity
    var offers: [SupplyOffers.Offer]
}

private struct SupplierSheetSummary {
    var now: SupplierChoice?
    var noMatch: Bool
    var own: [SupplierChoice]
    var players: [SupplierChoice]
    var unavailable: [SupplierChoice]

    static func make(_ sheet: SupplierSheet, query: String, rank: SupplierRank) -> SupplierSheetSummary {
        let now: SupplierChoice? = sheet.choices.first { (c: SupplierChoice) -> Bool in c.current }
        let all: [SupplierChoice] = sheet.choices.filter { (c: SupplierChoice) -> Bool in !c.current }
        let others: [SupplierChoice] = all.filter { (c: SupplierChoice) -> Bool in matches(c, sheet, query) }
        let usable: [SupplierChoice] = ranked(others.filter { (c: SupplierChoice) -> Bool in c.blocked == nil }, rank)
        return SupplierSheetSummary(now: now, noMatch: others.isEmpty && !all.isEmpty,
                                    own: usable.filter { (c: SupplierChoice) -> Bool in c.company.isOwn || c.company.isNone },
                                    players: usable.filter { (c: SupplierChoice) -> Bool in !c.company.isOwn && !c.company.isNone },
                                    unavailable: others.filter { (c: SupplierChoice) -> Bool in c.blocked != nil })
    }

    private static func ranked(_ list: [SupplierChoice], _ rank: SupplierRank) -> [SupplierChoice] {
        list.sorted { (a: SupplierChoice, b: SupplierChoice) -> Bool in
            if a.company.isOwn != b.company.isOwn { return a.company.isOwn }
            switch rank {
            case .cheapest: return a.cost != b.cost ? a.cost < b.cost : a.name < b.name
            case .reliable: return (a.trust ?? 0.5) != (b.trust ?? 0.5) ? (a.trust ?? 0.5) > (b.trust ?? 0.5) : a.name < b.name
            }
        }
    }

    private static func matches(_ c: SupplierChoice, _ sheet: SupplierSheet, _ query: String) -> Bool {
        let words: [String] = query.lowercased().split(separator: " ").map { (w: Substring) -> String in String(w) }
        if words.isEmpty { return true }
        let text: String = [c.company.name, c.company.owner, c.company.trade, c.company.city, sheet.lineTitle].joined(separator: " ").lowercased()
        return words.allSatisfy { (w: String) -> Bool in text.contains(w) }
    }
}

private struct SupplierCrest: View {
    var logoID: String
    var name: String
    var diameter: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(MB.portraitWell)
            SupplierLogo(logoID: logoID, name: name, size: diameter * 0.62).clipShape(Circle())
            Circle().strokeBorder(MB.brass, lineWidth: MB.Stroke.rim)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isImage)
    }
}

private struct SupplierThread: View {
    @Environment(\.mbMotion) private var motion
    @State private var drawn: CGFloat = 0

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            Path { (p: inout Path) in
                p.move(to: CGPoint(x: 0, y: g.size.height / 2))
                p.addLine(to: CGPoint(x: g.size.width, y: g.size.height / 2))
            }
            .trim(from: 0, to: motion.reduceMotion ? 1 : drawn)
            .stroke(MB.brass, style: StrokeStyle(lineWidth: MB.Stroke.thread, lineCap: .round))
            .opacity(motion.reduceMotion ? drawn : 1)
        }
        .frame(height: 44)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
        .onAppear { withAnimation(MBMotion.draw) { drawn = 1 } }
    }
}

struct SupplierPopup: View {
    private enum Stage: Equatable {
        case list
        case detail(String)
        case offer(String)
    }

    @Environment(GameStore.self) var store
    @ObservedObject private var market: SupplyMarketStore = SupplyMarketStore.shared
    var companyID: Int
    var subject: SupplierSubject
    var onClose: () -> Void
    var onOpenOwner: ((SupplierOwnerRef) -> Void)? = nil
    var startingWith: String? = nil
    @State private var started: Bool = false
    @State private var stage: Stage = .list
    @State private var rank: SupplierRank = .cheapest
    @State private var message: String?
    @State private var sentTo: String?
    @State private var query: String = ""
    @State private var pending: PendingAction?
    @State private var sheet: SupplierSheet?
    @State private var summary: SupplierSheetSummary?
    @State private var ownName: String = ""
    @State private var ownLogo: String = ""
    @State private var gone: Bool = false
    @State private var loading: Bool = true
    @State private var refresh: Int = 0
    @State private var sending: Bool = false
    @State private var generosity: SupplyGenerosity = .normal

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .mbConfirm($pending)
            .task(id: "\(refresh).\(market.revision)") { rebuild() }
            .task(id: query + "|" + String(rank.rawValue)) {
                try? await Task.sleep(for: .milliseconds(150))
                if !Task.isCancelled { derive() }
            }
            .task {
                market.sync(store)
                loading = false
                refresh += 1
            }
    }

    @ViewBuilder private var content: some View {
        if gone {
            MBEmptyState.nothingFound(title: "This is gone.", actionTitle: "Done", action: onClose)
                .mbSheetTitle("Supplier")
        } else if let sheet, let summary {
            switch stage {
            case .list:
                listView(sheet, summary)
            case .detail(let id):
                if let c = sheet.choices.first(where: { (x: SupplierChoice) -> Bool in x.id == id }) {
                    detailView(c, sheet)
                } else {
                    listView(sheet, summary)
                }
            case .offer(let id):
                if let c = sheet.choices.first(where: { (x: SupplierChoice) -> Bool in x.id == id }), case .listing(let l) = c.action {
                    offerView(c, l, sheet)
                } else {
                    listView(sheet, summary)
                }
            }
        } else {
            VStack(spacing: MB.Space.s) {
                MBSkeletonCard(kind: .strip)
                MBSkeletonCard(kind: .strip)
            }
            .mbSheetTitle("Supplier")
        }
    }

    private func rebuild() {
        guard let e = store.engine, let co = e.state.company(companyID), let built = makeSheet(e, co) else {
            gone = true
            return
        }
        ownName = co.name
        ownLogo = e.companyLogoID(companyID: companyID)
        gone = false
        sheet = built
        derive()
        if !started, let id = startingWith, let c = built.choices.first(where: { (x: SupplierChoice) -> Bool in x.id == "l:" + id }) {
            started = true
            if c.blocked == nil { choose(c) }
        }
    }

    private func derive() {
        guard let sheet else { return }
        summary = SupplierSheetSummary.make(sheet, query: query, rank: rank)
    }

    private func makeSheet(_ e: GameEngine, _ co: Company) -> SupplierSheet? {
        switch subject {
        case .line(let id): return lineSheet(e, co, id)
        }
    }

    private func lineSheet(_ e: GameEngine, _ co: Company, _ id: String) -> SupplierSheet? {
        guard let row = e.supplyLines(companyID: companyID).flatMap({ $0.rows }).first(where: { $0.id == id }) else { return nil }
        let cur: Currency = e.currency(for: co)
        let contract: SupplyContract? = market.service.contract(buyerCompanyID: companyID, lineID: id)
        var choices: [SupplierChoice] = Self.oneRowPerCompany(row.offers.filter { (o: SupplyOfferRow) -> Bool in o.isOwn || (o.isNone && o.change != nil) }.map { (o: SupplyOfferRow) -> SupplierChoice in
            var cost: Double = 1
            if let w = o.weekly, let base = row.weekly, base > 0 { cost = w / base }
            var blocked: String? = o.blocked
            if blocked == nil && !o.isCurrent && o.fit == .cannot { blocked = "Cannot supply what you need" }
            return SupplierChoice(id: "o:" + o.id, company: SupplierCompany.from(o, engine: e), price: o.weekly.map { cur.short($0) + " a week" } ?? "Paid per job",
                                  trust: o.trust, delivery: Self.leadText(o.lead), cost: cost, current: o.isCurrent && contract == nil, blocked: blocked,
                                  action: .ownCompany(o), fit: o.fit, modeName: Self.modeWord(o.detail))
        })
        if row.governed == nil && !SupplyMarketCatalogue.tradesSupplying(line: id).isEmpty {
            choices.append(contentsOf: listingChoices(e, row, cur, contract))
        }
        if contract != nil, !choices.contains(where: { (c: SupplierChoice) -> Bool in c.current }),
           let o = row.offers.first(where: { (x: SupplyOfferRow) -> Bool in x.isCurrent && !x.isOwn && !x.isNone }) {
            choices.append(SupplierChoice(id: "o:" + o.id, company: SupplierCompany.from(o, engine: e), price: o.weekly.map { cur.short($0) + " a week" } ?? "Paid per job",
                                          trust: o.trust, delivery: Self.leadText(o.lead), cost: 1, current: true, blocked: nil, action: .ownCompany(o), fit: o.fit))
        }
        let open: [SupplyOffers.Offer] = e.supplyOffers(companyID: companyID).filter { (o: SupplyOffers.Offer) -> Bool in o.lineID == id && o.isOpen }
        return SupplierSheet(title: "Who supplies \(row.title.lowercased())?", subtitle: "You need about \(DeskCrates.text(row.need)) a week. Ask a supplier to deliver at their price.",
                             currency: cur, choices: choices, governed: row.governed, lineID: id, lineTitle: row.title, need: row.need,
                             marketWeekly: market.marketWeekly(e, companyID: companyID, lineID: id),
                             endFee: contract == nil ? nil : e.playerSupplyCancelFee(companyID: companyID, lineID: id), hasContract: contract != nil,
                             generosity: contract?.generosity ?? .normal, offers: open)
    }

    private func listingChoices(_ e: GameEngine, _ row: SupplyRow, _ cur: Currency, _ contract: SupplyContract?) -> [SupplierChoice] {
        let today: Int = SupplyMarketStore.today(e)
        let wanted: [SupplyListing] = market.service.listings(lineID: row.id).filter { e.playerSupplyAllowed(companyID: companyID, listing: $0) }
        let landed: [String: SupplyLanded.Row] = SupplyLandedBasis.lookup(SupplyLandedBasis.rows(e, companyID: companyID, listings: wanted, weekly: row.weekly, units: max(1, row.need)))
        return wanted.map { (l: SupplyListing) -> SupplierChoice in
            let mine: Bool = contract?.listingID == l.id
            let fit: SupplyFit = e.playerSupplyFit(companyID: companyID, listing: l, today: today)
            let a: SupplyAvailability = SupplyGuards.availability(l, buyerLinkKeys: market.service.buyerLinkKeys, units: max(l.minOrder, row.need), today: today)
            let r: SupplyLanded.Row? = landed[l.id]
            var price: String = SupplyMarketWords.priceLevel(l.priceFactor)
            var delivery: [String] = []
            if let r {
                price = cur.short(r.landedPerUnit * Double(max(1, row.need))) + " a week"
                if r.mode != nil { delivery.append("\(Int(saturating: r.distanceKm.rounded())) km" + (r.crossesBorder ? " abroad" : "")) }
            }
            if l.leadDays > 0 { delivery.append("\(l.leadDays) days") }
            var blocked: String? = a == .belowMinimum(l.minOrder) || a == .full ? nil : a.message.map { Self.short($0) }
            if blocked == nil && !mine && fit == .cannot { blocked = "Cannot supply what you need" }
            return SupplierChoice(id: "l:" + l.id, company: SupplierCompany.from(l, engine: e), price: price, trust: l.record.ordersTotal == 0 ? nil : l.record.deliveredShare,
                                  delivery: delivery.joined(separator: " \u{00B7} "), cost: l.priceFactor * (r?.landedFactor ?? 1), current: mine, blocked: blocked,
                                  action: .listing(l), fit: fit)
        }
    }

    private static func oneRowPerCompany(_ list: [SupplierChoice]) -> [SupplierChoice] {
        Suppliers.onePerCompany(list, company: { (c: SupplierChoice) -> Int? in c.company.companyID }, isCurrent: { (c: SupplierChoice) -> Bool in c.current },
                                isOpen: { (c: SupplierChoice) -> Bool in c.blocked == nil }, cost: { (c: SupplierChoice) -> Double in c.cost })
            .map { (m: (pick: SupplierChoice, modes: [SupplierChoice])) -> SupplierChoice in
                var pick: SupplierChoice = m.pick
                pick.modes = m.modes
                return pick
            }
    }

    private static func modeWord(_ detail: String) -> String {
        detail.components(separatedBy: " \u{00B7} ").dropFirst().joined(separator: " \u{00B7} ")
    }

    private static func short(_ text: String) -> String {
        let t: String = text.replacingOccurrences(of: "Not available: ", with: "")
        return t.prefix(1).uppercased() + String(t.dropFirst())
    }

    private static func leadText(_ lead: String) -> String {
        ["Continuous", "As needed", "Same week"].contains(lead) ? "" : lead.lowercased()
    }

    private func listView(_ s: SupplierSheet, _ sum: SupplierSheetSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(s.subtitle).mbText(.caption, color: MB.inkSoft)
            if let sentTo {
                HStack(spacing: MB.Space.s) {
                    MBStatusPill(text: "Offer sent", state: .live)
                    Text("\(sentTo) answers in a few days.").mbText(.caption, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("supply-offer-sent")
            }
            if s.choices.count > 1 {
                HStack(spacing: MB.Space.s) {
                    MBIconView(.magnifier, size: 18, color: MB.inkSoft)
                    MBField(text: $query)
                }
                .accessibilityIdentifier("supply-search")
            }
            if let g = s.governed { Text(g).mbText(.caption, color: MB.caution) }
            nowSection(s, sum)
            offersSection(s)
            if sum.noMatch { Text("No supplier matches that search.").mbText(.caption, color: MB.inkSoft) }
            if sum.own.isEmpty && sum.players.isEmpty && sum.unavailable.isEmpty && !loading {
                Text("No company supplies this yet. You buy at the open market price.").mbText(.caption, color: MB.inkSoft)
            }
            if sum.own.count + sum.players.count > 1 {
                MBSegmented(selection: $rank, items: SupplierRank.allCases, title: { (r: SupplierRank) -> String in r.title }, style: .range, label: "Order suppliers")
            }
            section("Your companies", sum.own, s)
            section("Other companies", sum.players, s)
            if loading {
                MBSkeletonCard(kind: .strip)
                MBSkeletonCard(kind: .strip)
            }
            if !sum.unavailable.isEmpty {
                heading("Not available")
                ForEach(sum.unavailable) { (c: SupplierChoice) in row(c, locked: true).opacity(0.6) }
            }
            if let message { Text(message).mbText(.caption, color: MB.loss) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle(s.title)
        .mbSheetFooter {
            Button("Done") { onClose() }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular)).accessibilityIdentifier("item-supplier-done")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("item-supplier-chooser")
    }

    @ViewBuilder private func nowSection(_ s: SupplierSheet, _ sum: SupplierSheetSummary) -> some View {
        if let now = sum.now, !now.company.isNone {
            heading("Your supplier now")
            row(now, locked: true)
            if s.hasContract {
                MBSegmented(selection: Binding(get: { s.generosity }, set: { (g: SupplyGenerosity) in reorder(s, g) }), items: SupplyGenerosity.allCases,
                            title: { (g: SupplyGenerosity) -> String in g.title }, style: .range, label: "Orders",
                            identifier: { (g: SupplyGenerosity) -> String in "supply-orders-\(g.rawValue)" })
                Text("No end date. You pay their price, and the order follows what you sell.").mbText(.caption, color: MB.inkSoft)
            }
            if let fee = s.endFee {
                Button("End this supply") { askEnd(s, fee: fee) }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("supply-end")
            }
        } else {
            heading("No supplier yet")
            Text("You buy at the open market price until a supplier accepts.").mbText(.caption, color: MB.inkSoft)
        }
    }

    @ViewBuilder private func offersSection(_ s: SupplierSheet) -> some View {
        if !s.offers.isEmpty {
            heading("Waiting for an answer")
            VStack(spacing: 0) {
                ForEach(Array(s.offers.enumerated()), id: \.element.id) { (n: Int, o: SupplyOffers.Offer) in
                    if n > 0 { MBHairline() }
                    MBRow(title: o.supplierName, subtitle: "About \(DeskCrates.text(o.units)) a week \u{00B7} \(o.generosity.title) orders", trailing: {
                        MBStatusPill(text: "Waiting", state: .live)
                    })
                }
            }
        }
    }

    @ViewBuilder private func section(_ title: String, _ list: [SupplierChoice], _ s: SupplierSheet) -> some View {
        if !list.isEmpty {
            heading(title)
            VStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.id) { (n: Int, c: SupplierChoice) in
                    if n > 0 { MBHairline() }
                    row(c, locked: s.governed != nil)
                }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).mbText(.overline, color: MB.inkSoft).padding(.top, MB.Space.xs)
    }

    @ViewBuilder private func trust(_ t: Double?) -> some View {
        if let t {
            let share: Double = min(1, max(0, t))
            Text("\(Int(saturating: (share * 100).rounded()))%")
                .mbText(.caption, color: share >= 0.95 ? MB.gain : share >= 0.88 ? MB.brass : MB.caution)
                .accessibilityLabel("\(Int(saturating: (share * 100).rounded())) percent delivered")
        } else {
            Text("New").mbText(.caption, color: MB.inkSoft)
        }
    }

    private func subtitle(_ c: SupplierChoice) -> String {
        ([c.price, c.delivery].filter { (s: String) -> Bool in !s.isEmpty }).joined(separator: " \u{00B7} ")
    }

    private func waiting(_ c: SupplierChoice) -> Bool {
        guard case .listing(let l) = c.action, let s = sheet else { return false }
        return s.offers.contains { (o: SupplyOffers.Offer) -> Bool in o.listingID == l.id }
    }

    private func row(_ c: SupplierChoice, locked: Bool) -> some View {
        let asked: Bool = waiting(c)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            if c.current {
                MBRow(title: c.name, subtitle: subtitle(c), leading: { SupplierCrest(logoID: c.company.logoID, name: c.name, diameter: 36) },
                      trailing: { MBChip(title: "In use", isSelected: true) {} })
            } else {
                Button {
                    MBHaptics.play(.tick)
                    message = nil
                    stage = .detail(c.id)
                } label: {
                    MBRow(title: c.name, subtitle: subtitle(c), chevron: true, leading: { SupplierCrest(logoID: c.company.logoID, name: c.name, diameter: 36) }, trailing: {
                        HStack(spacing: MB.Space.xs) {
                            if c.company.isOwn { YoursMark() }
                            if asked { MBStatusPill(text: "Offer sent", state: .live) }
                            FitMark(fit: c.fit)
                            trust(c.trust)
                        }
                    })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityHint("Shows the company card")
                .accessibilityIdentifier("supply-choice-\(c.id)")
            }
            if let why = c.blocked { Text(why).mbText(.caption, color: MB.inkSoft).lineLimit(2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func detailView(_ c: SupplierChoice, _ s: SupplierSheet) -> some View {
        let asked: Bool = waiting(c)
        let usable: Bool = c.blocked == nil && s.governed == nil && !asked && !c.current
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            SupplierCompanyCard(company: c.company, onOpenOwner: ownerAction(c))
            MBRow(title: "Price", trailing: { Text(subtitle(c)).mbText(.caption, color: MB.ink).multilineTextAlignment(.trailing) })
            if asked { MBStatusPill(text: "Offer sent", state: .live) }
            if let why = c.blocked { Text(why).mbText(.caption, color: MB.inkSoft) }
            if let message { Text(message).mbText(.caption, color: MB.loss) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle(c.name)
        .mbSheetFooter {
            HStack(spacing: MB.Space.s) {
                Button("Back") { stage = .list; message = nil }
                    .buttonStyle(MBQuietButtonStyle()).accessibilityIdentifier("supply-detail-back")
                if usable {
                    Button(useTitle(c)) { MBHaptics.play(.tick); choose(c) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("supply-use-\(c.id)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("supply-detail")
    }

    private func useTitle(_ c: SupplierChoice) -> String {
        switch c.action {
        case .listing: return "Ask for supply"
        case .ownCompany(let o): return o.isNone ? "Go without a supplier" : "Use this company"
        }
    }

    private func choose(_ c: SupplierChoice) {
        message = nil
        switch c.action {
        case .listing:
            generosity = sheet?.generosity ?? .normal
            stage = .offer(c.id)
        case .ownCompany(let o):
            chooseOwn(o)
        }
    }

    private func ownerAction(_ c: SupplierChoice) -> (() -> Void)? {
        guard !c.company.ownerCode.isEmpty, !c.company.isOwn else { return nil }
        let ref: SupplierOwnerRef = c.company.ownerRef
        if let open = onOpenOwner { return { open(ref) } }
        return { onClose(); store.push(.supplierOwner(ref)) }
    }

    private func orderUnits(_ l: SupplyListing, _ g: SupplyGenerosity) -> Int {
        let auto: Int = store.engine?.supplyOrderUnits(companyID: companyID, lineID: l.lineID, generosity: g) ?? 1
        let room: Int = max(l.minOrder, SupplyGuards.effectiveCapacity(l) - l.committedUnits)
        return max(l.minOrder, min(room, auto))
    }

    private func unitPrice(_ l: SupplyListing, _ s: SupplierSheet) -> Double {
        s.marketWeekly / Double(max(1, s.need)) * l.unitFactor
    }

    private func termSheet(_ c: SupplierChoice, _ l: SupplyListing, _ s: SupplierSheet) -> String {
        let units: Int = orderUnits(l, generosity)
        let price: Double = unitPrice(l, s)
        let priced: String = price > 0.005 ? " at their price " + s.currency.short(price) + " a crate" : " at their price"
        return "You ask \(c.name) for about \(DeskCrates.text(units)) a week" + priced + ", \(generosity.title) orders, no end date."
    }

    private func offerView(_ c: SupplierChoice, _ l: SupplyListing, _ s: SupplierSheet) -> some View {
        let units: Int = orderUnits(l, generosity)
        let weekly: Double = unitPrice(l, s) * Double(units)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: 0) {
                SupplierCrest(logoID: ownLogo, name: ownName, diameter: 44)
                SupplierThread()
                SupplierCrest(logoID: c.company.logoID, name: c.name, diameter: 44)
            }
            Text(termSheet(c, l, s))
                .mbText(.body, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("supply-terms")
            MBSegmented(selection: $generosity, items: SupplyGenerosity.allCases, title: { (g: SupplyGenerosity) -> String in g.title }, style: .range, label: "Orders",
                        identifier: { (g: SupplyGenerosity) -> String in "supply-generosity-\(g.rawValue)" })
            Text(generosityNote(generosity)).mbText(.caption, color: MB.inkSoft)
            if weekly > 0.5 { MBRow(title: "About", trailing: { Text(s.currency.short(weekly) + " a week").mbText(.rowFigure, color: MB.ink) }) }
            if c.fit == .mayFallShort { Text("They are close to full. Some weeks they may deliver less than you need.").mbText(.caption, color: MB.caution) }
            Text("Nothing is signed until they accept. Either side can end it later.").mbText(.caption, color: MB.inkSoft)
            if let message { Text(message).mbText(.caption, color: MB.loss) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle("Ask \(c.name)")
        .mbSheetFooter {
            HStack(spacing: MB.Space.s) {
                Button("Back") { stage = .list; message = nil }
                    .buttonStyle(MBQuietButtonStyle()).accessibilityIdentifier("supply-offer-back")
                Button("Send") { send(c, l) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .environment(\.mbButtonLoading, sending)
                    .disabled(sending)
                    .accessibilityIdentifier("supply-offer-send")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("supply-offer")
    }

    private func generosityNote(_ g: SupplyGenerosity) -> String {
        switch g {
        case .lean: return "Lean orders buy a little under what you sell. Less waste, but you can run out."
        case .normal: return "Normal orders buy what you sell."
        case .generous: return "Generous orders buy a little extra so you rarely run out."
        }
    }

    private func send(_ c: SupplierChoice, _ l: SupplyListing) {
        guard !sending, let e = store.engine else { return }
        let draft: SupplyOfferDraft = market.draft(e, companyID: companyID, listing: l, generosity: generosity)
        let who: String = c.name
        sending = true
        message = nil
        Task { @MainActor in
            let outcome: SupplyOfferOutcome = await market.sendOffer(store, draft)
            sending = false
            switch outcome {
            case .refused(let why):
                MBHaptics.play(.refuse)
                message = why
            case .sent(let thread):
                MBHaptics.play(.stamp)
                store.show("Offer sent to \(who).", tone: "good")
                sentTo = who
                stage = .list
                refresh += 1
                if let thread {
                    onClose()
                    store.push(.dealChat(thread, who))
                }
            }
        }
    }

    private func reorder(_ s: SupplierSheet, _ g: SupplyGenerosity) {
        guard g != s.generosity else { return }
        MBHaptics.play(.tick)
        Task { @MainActor in
            if let why = await market.setGenerosity(store, companyID: companyID, lineID: s.lineID, g) {
                MBHaptics.play(.refuse)
                message = why
            }
            refresh += 1
        }
    }

    private func askEnd(_ s: SupplierSheet, fee: Double) {
        pending = PendingAction(title: "End this supply?",
                                message: "Ending the supply costs a fee of two weeks of the order. \(s.lineTitle) then goes back to the open market price.",
                                button: "End the supply", destructive: true, alwaysAsk: true, amount: fee, currency: s.currency, tone: .danger, icon: "xmark.circle",
                                run: { endSupply(s) })
    }

    private func endSupply(_ s: SupplierSheet) {
        if let why = market.end(store, companyID: companyID, lineID: s.lineID) {
            MBHaptics.play(.refuse)
            message = why
            return
        }
        store.saved("supply ended")
        onClose()
    }

    private func chooseOwn(_ o: SupplyOfferRow) {
        guard let change = o.change else { return }
        let id: Int = companyID
        let result: SupplierSwitchResult? = store.act { $0.chooseSupply(companyID: id, change: change) }
        switch result {
        case .ok?:
            store.saved(o.isNone ? "no supplier" : "supplied by " + o.name)
            onClose()
        case .notKnownWell?: MBHaptics.play(.refuse); message = "They do not know you well enough yet. Buy from them for a while first."
        case .governed?: MBHaptics.play(.refuse); message = "A chain rule or your franchise agreement fixes this supplier."
        default: MBHaptics.play(.refuse); message = "That supplier is not available for this company now."
        }
    }
}
