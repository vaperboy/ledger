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
    var offers: [SupplyOffers.Offer]
    var want: SupplyOffers.Want?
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

struct SupplierPopup: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var market: SupplyMarketStore = SupplyMarketStore.shared
    var companyID: Int
    var subject: SupplierSubject
    var onClose: () -> Void
    var onOpenOwner: ((SupplierOwnerRef) -> Void)? = nil
    var startingWith: String? = nil
    private static let everyone = "everyone"
    @State private var started: Bool = false
    @State private var rank: SupplierRank = .cheapest
    @State private var message: String?
    @State private var sentTo: String?
    @State private var asking: String?
    @State private var looking: String?
    @State private var query: String = ""
    @State private var pending: PendingAction?
    @State private var sheet: SupplierSheet?
    @State private var summary: SupplierSheetSummary?
    @State private var ownName: String = ""
    @State private var gone: Bool = false
    @State private var loading: Bool = true
    @State private var refresh: Int = 0
    @State private var sending: Bool = false
    @State private var pricePercent: Double = 100
    @State private var units: Double = 10
    @State private var weeks: Double = 8

    var body: some View {
        ZStack(alignment: .topLeading) {
            if gone {
                MBEmptyState.nothingFound(title: "This is gone.", actionTitle: "Done", action: onClose)
                    .mbSheetTitle("Supplier")
            } else if let sheet, let summary {
                if let id = asking, id == Self.everyone || choice(id, sheet) != nil {
                    askView(choice(id, sheet), sheet).id("ask-" + id).transition(.identity)
                } else if let id = looking, let c = choice(id, sheet) {
                    detailView(c, sheet).id("detail-" + id).transition(.identity)
                } else {
                    listView(sheet, summary).id("list").transition(.identity)
                }
            } else {
                VStack(spacing: MB.Space.s) {
                    MBSkeletonCard(kind: .strip)
                    MBSkeletonCard(kind: .strip)
                }
                .mbSheetTitle("Supplier")
            }
        }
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

    private func choice(_ id: String, _ s: SupplierSheet) -> SupplierChoice? {
        s.choices.first { (c: SupplierChoice) -> Bool in c.id == id }
    }

    private func rebuild() {
        guard let e = store.engine, let co = e.state.company(companyID), let built = makeSheet(e, co) else {
            gone = true
            return
        }
        ownName = co.name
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
        let want: SupplyOffers.Want? = e.supplyWants(companyID: companyID).first { (w: SupplyOffers.Want) -> Bool in w.lineID == id && w.isOpen }
        return SupplierSheet(title: "Who supplies \(row.title.lowercased())?", subtitle: "You need about \(row.need) units a week. Make an offer to one supplier, or ask every supplier at once.",
                             currency: cur, choices: choices, governed: row.governed, lineID: id, lineTitle: row.title, need: row.need,
                             marketWeekly: market.marketWeekly(e, companyID: companyID, lineID: id),
                             endFee: contract == nil ? nil : e.playerSupplyCancelFee(companyID: companyID, lineID: id), hasContract: contract != nil, offers: open, want: want)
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
            if let g = s.governed { Text(g).mbText(.caption, color: MB.caution) }
            nowSection(s, sum)
            offersSection(s)
            askEveryone(s)
            if s.choices.count > 1 {
                HStack(spacing: MB.Space.s) {
                    MBIconView(.magnifier, size: 18, color: MB.inkSoft)
                    MBField(text: $query)
                }
                .accessibilityIdentifier("supply-search")
            }
            if sum.noMatch { Text("No supplier matches that search.").mbText(.caption, color: MB.inkSoft) }
            if sum.own.isEmpty && sum.players.isEmpty && sum.unavailable.isEmpty && !loading {
                Text("No company lists this yet. Ask every supplier and the first to accept supplies you.").mbText(.caption, color: MB.inkSoft)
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
            if let fee = s.endFee {
                Button("End this supply") { askEnd(s, fee: fee) }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("supply-end")
                Text("Ending it costs two weeks of the order, about " + s.currency.short(fee) + ". Either side can end it.").mbText(.caption, color: MB.inkSoft)
            }
        } else {
            heading("No supplier yet")
            Text("You buy at the open market price until a supplier accepts an offer.").mbText(.caption, color: MB.inkSoft)
        }
    }

    @ViewBuilder private func askEveryone(_ s: SupplierSheet) -> some View {
        if let w = s.want {
            MBTermSheet(heading: "You ask every supplier:", terms: terms(s, units: w.units, factor: nil, weeks: w.weeks, delivery: nil), stage: .waiting,
                        next: "Every supplier of \(s.lineTitle.lowercased()) can see it. The first to accept starts supplying you.") {
                Button("Withdraw") { withdraw(w) }.buttonStyle(MBQuietButtonStyle()).accessibilityIdentifier("supply-want-withdraw")
            }
            .accessibilityIdentifier("supply-want-posted")
        } else if !s.hasContract && s.governed == nil {
            Button {
                MBHaptics.play(.tick)
                prepare(units: s.need, percent: 100, weeks: SupplyOffers.wantWeeks * 2)
                message = nil
                asking = Self.everyone
            } label: {
                MBRow(title: "Ask every supplier", subtitle: "One offer that any supplier of \(s.lineTitle.lowercased()) can accept", chevron: true, leading: {
                    MBIconView(.team, size: MB.Icon.m, color: MB.brass)
                })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("supply-ask-everyone")
        }
    }

    @ViewBuilder private func offersSection(_ s: SupplierSheet) -> some View {
        if !s.offers.isEmpty {
            heading("Offers sent")
            ForEach(s.offers) { (o: SupplyOffers.Offer) in offerSheets(o, s) }
        }
    }

    @ViewBuilder private func offerSheets(_ o: SupplyOffers.Offer, _ s: SupplierSheet) -> some View {
        let delivery: String? = choice("l:" + o.listingID, s)?.delivery
        let countered: Bool = o.status == .countered && o.counter != nil
        MBTermSheet(heading: "You offer \(o.supplierName):", terms: terms(s, units: o.units, factor: o.unitFactor, weeks: o.weeks, delivery: delivery),
                    stage: countered ? .countered : .waiting,
                    next: countered ? "\(o.supplierName) sent a counter offer." : "\(o.supplierName) answers in a few days: accept, counter or decline.")
            .accessibilityIdentifier("supply-sent-\(o.id)")
        if countered, let c = o.counter {
            MBTermSheet(heading: "\(o.supplierName) offers you:", terms: terms(s, units: c.units, factor: c.unitFactor, weeks: c.weeks, delivery: delivery), stage: .yourTurn,
                        next: "Accept to sign it. Supply starts with the next delivery.") {
                HStack(spacing: MB.Space.s) {
                    Button("Turn down") { answer(o, accept: false) }
                        .buttonStyle(MBQuietButtonStyle()).accessibilityIdentifier("supply-counter-decline")
                    Button("Accept") { answer(o, accept: true) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular)).accessibilityIdentifier("supply-counter-accept")
                }
            }
            .accessibilityIdentifier("supply-counter-\(o.id)")
        }
    }

    private func unitPrice(_ s: SupplierSheet, _ factor: Double) -> String {
        let percent: String = "\(Int(saturating: (factor * 100).rounded()))% of market"
        let base: Double = s.marketWeekly / Double(max(1, s.need))
        return base > 0.005 ? s.currency.format(base * factor) + " \u{00B7} " + percent : percent
    }

    private func weekly(_ s: SupplierSheet, units u: Int, factor: Double) -> String? {
        let total: Double = s.marketWeekly * factor * Double(u) / Double(max(1, s.need))
        return total > 0.5 ? s.currency.short(total) : nil
    }

    private func terms(_ s: SupplierSheet, units u: Int, factor: Double?, weeks w: Int, delivery: String?) -> [MBTerm] {
        var list: [MBTerm] = [
            MBTerm(label: "From", value: ownName),
            MBTerm(label: "Product", value: s.lineTitle),
            MBTerm(label: "Quantity a week", value: "\(u) units"),
            MBTerm(label: "Unit price", value: factor.map { (f: Double) -> String in unitPrice(s, f) } ?? "As you offered"),
            MBTerm(label: "Length", value: "\(w) \(w == 1 ? "week" : "weeks")"),
            MBTerm(label: "Delivery", value: delivery.flatMap { (d: String) -> String? in d.isEmpty ? nil : d } ?? (delivery == nil ? "Set by the supplier who accepts" : "Same week"))
        ]
        if let factor, let total = weekly(s, units: u, factor: factor) { list.append(MBTerm(label: "About", value: total + " a week")) }
        return list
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

    private func openOffer(_ c: SupplierChoice, _ s: SupplierSheet) -> SupplyOffers.Offer? {
        guard case .listing(let l) = c.action else { return nil }
        return s.offers.first { (o: SupplyOffers.Offer) -> Bool in o.listingID == l.id }
    }

    private func askable(_ c: SupplierChoice, _ s: SupplierSheet) -> Bool {
        guard case .listing = c.action else { return false }
        return c.blocked == nil && s.governed == nil && openOffer(c, s) == nil && !c.current
    }

    private func row(_ c: SupplierChoice, locked: Bool) -> some View {
        let waiting: Bool = sheet.flatMap { (s: SupplierSheet) -> SupplyOffers.Offer? in openOffer(c, s) } != nil
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            if c.current {
                MBRow(title: c.name, subtitle: subtitle(c), leading: { SupplierCrest(logoID: c.company.logoID, name: c.name, diameter: 36) },
                      trailing: { MBChip(title: "In use", isSelected: true) {} })
            } else {
                Button {
                    MBHaptics.play(.tick)
                    open(c)
                } label: {
                    MBRow(title: c.name, subtitle: subtitle(c), chevron: true, leading: { SupplierCrest(logoID: c.company.logoID, name: c.name, diameter: 36) }, trailing: {
                        HStack(spacing: MB.Space.xs) {
                            if c.company.isOwn { YoursMark() }
                            if waiting { MBStatusPill(text: "Offer sent", state: .live) }
                            FitMark(fit: c.fit)
                            trust(c.trust)
                        }
                    })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("supply-choice-\(c.id)")
            }
            if let why = c.blocked { Text(why).mbText(.caption, color: MB.inkSoft).lineLimit(2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func open(_ c: SupplierChoice) {
        message = nil
        if let s = sheet, askable(c, s) { choose(c) } else { looking = c.id }
    }

    private func detailView(_ c: SupplierChoice, _ s: SupplierSheet) -> some View {
        let waiting: Bool = openOffer(c, s) != nil
        let usable: Bool = c.blocked == nil && s.governed == nil && !waiting && !c.current
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            SupplierCompanyCard(company: c.company, onOpenOwner: ownerAction(c))
            MBRow(title: "Price", trailing: { Text(subtitle(c)).mbText(.caption, color: MB.ink).multilineTextAlignment(.trailing) })
            if waiting { MBStatusPill(text: "Offer sent", state: .live) }
            if let why = c.blocked { Text(why).mbText(.caption, color: MB.inkSoft) }
            if let message { Text(message).mbText(.caption, color: MB.loss) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle(c.name)
        .mbSheetFooter {
            HStack(spacing: MB.Space.s) {
                Button("Back") { looking = nil; message = nil }
                    .buttonStyle(MBQuietButtonStyle()).accessibilityIdentifier("supply-detail-back")
                if usable {
                    Button(useTitle(c)) { MBHaptics.play(.tick); choose(c) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("supply-use-\(c.id)")
                }
            }
        }
        .accessibilityIdentifier("supply-detail")
    }

    private func useTitle(_ c: SupplierChoice) -> String {
        switch c.action {
        case .listing: return "Make an offer"
        case .ownCompany(let o): return o.isNone ? "Go without a supplier" : "Use this company"
        }
    }

    private func choose(_ c: SupplierChoice) {
        message = nil
        switch c.action {
        case .listing(let l):
            guard let s = sheet else { return }
            let room: Int = max(l.minOrder, SupplyGuards.effectiveCapacity(l) - l.committedUnits)
            prepare(units: max(l.minOrder, min(s.need, room)), percent: (l.unitFactor * 100).rounded(), weeks: 8)
            looking = nil
            asking = c.id
        case .ownCompany(let o):
            chooseOwn(o)
        }
    }

    private func prepare(units u: Int, percent: Double, weeks w: Int) {
        units = Double(max(1, min(SalesDesk.maxWeeklyUnits, u)))
        pricePercent = min(200, max(50, percent))
        weeks = Double(max(1, min(52, w)))
    }

    private func ownerAction(_ c: SupplierChoice) -> (() -> Void)? {
        guard !c.company.ownerCode.isEmpty, !c.company.isOwn else { return nil }
        let ref: SupplierOwnerRef = c.company.ownerRef
        if let open = onOpenOwner { return { open(ref) } }
        return { onClose(); store.push(.supplierOwner(ref)) }
    }

    private func stepper(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String, label accessibility: String) -> some View {
        HStack {
            Text(label).mbText(.body, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            MBStepper(value: value, range: range, step: 1, unit: unit, label: accessibility)
        }
    }

    private func priceRange(_ l: SupplyListing?) -> ClosedRange<Double> {
        guard let l else { return 50...200 }
        let low: Double = max(50, (l.unitFactor * 50).rounded(.up))
        let high: Double = min(200, (l.unitFactor * 200).rounded(.down))
        return low...max(low, high)
    }

    private func askView(_ c: SupplierChoice?, _ s: SupplierSheet) -> some View {
        var listing: SupplyListing?
        if let c, case .listing(let l) = c.action { listing = l }
        let room: Int = listing.map { (l: SupplyListing) -> Int in max(l.minOrder, SupplyGuards.effectiveCapacity(l) - l.committedUnits) } ?? SalesDesk.maxWeeklyUnits
        let floor: Double = Double(listing?.minOrder ?? 1)
        let ceiling: Double = Double(max(Int(floor), min(room, SalesDesk.maxWeeklyUnits)))
        let heading: String = c.map { (x: SupplierChoice) -> String in "You offer \(x.name):" } ?? "You ask every supplier:"
        let next: String = c.map { (x: SupplierChoice) -> String in "\(x.name) answers in a few days: accept, counter or decline. Nothing is signed until they accept." }
            ?? "Every supplier of \(s.lineTitle.lowercased()) sees it. The first to accept starts supplying you. Nothing is signed until then."
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            if let c { SupplierCompanyCard(company: c.company, onOpenOwner: ownerAction(c)) }
            MBTermSheet(heading: heading, terms: terms(s, units: Int(units), factor: pricePercent / 100, weeks: Int(weeks), delivery: c?.delivery), stage: .draft, next: next)
                .accessibilityIdentifier("supply-terms")
            stepper("Unit price", value: $pricePercent, range: priceRange(listing), unit: "% of market", label: "Price as a share of the market price")
            stepper("Quantity", value: $units, range: floor...ceiling, unit: " a week", label: "Units a week")
            stepper("Length", value: $weeks, range: 1...52, unit: " weeks", label: "Weeks the contract runs")
            if c?.fit == .mayFallShort { Text("They are close to full. Some weeks they may deliver less than you need.").mbText(.caption, color: MB.caution) }
            if let message { Text(message).mbText(.caption, color: MB.loss) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle(c.map { (x: SupplierChoice) -> String in "Offer to \(x.name)" } ?? "Ask every supplier")
        .mbSheetFooter {
            HStack(spacing: MB.Space.s) {
                Button("Back") { asking = nil; message = nil }
                    .buttonStyle(MBQuietButtonStyle()).accessibilityIdentifier("supply-offer-back")
                Button("Send offer") { send(c, s) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .environment(\.mbButtonLoading, sending)
                    .disabled(sending)
                    .accessibilityIdentifier("supply-offer-send")
            }
        }
        .accessibilityIdentifier("supply-offer")
    }

    private func send(_ c: SupplierChoice?, _ s: SupplierSheet) {
        guard !sending else { return }
        guard let c else { post(s); return }
        guard case .listing(let l) = c.action else { return }
        let draft = SupplyOfferDraft(buyerCompanyID: companyID, lineID: s.lineID, listingID: l.id, units: Int(units), unitFactor: pricePercent / 100, weeks: Int(weeks))
        let who: String = l.companyName.isEmpty ? l.ownerName : l.companyName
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
                asking = nil
                looking = nil
                refresh += 1
                if let thread {
                    onClose()
                    store.push(.dealChat(thread, who))
                }
            }
        }
    }

    private func post(_ s: SupplierSheet) {
        guard let e = store.engine, let co = e.state.company(companyID) else { return }
        let draft = SupplyWantDraft(buyerCompanyID: companyID, lineID: s.lineID, units: Int(units), unitFactor: pricePercent / 100, weeks: Int(weeks))
        let code: String = e.currency(for: co).country.currencyCode
        sending = true
        message = nil
        Task { @MainActor in
            let why: String? = await market.postWant(store, draft, currency: code)
            sending = false
            if let why {
                MBHaptics.play(.refuse)
                message = why
                return
            }
            MBHaptics.play(.stamp)
            store.show("Offer sent to every supplier.", tone: "good")
            asking = nil
            refresh += 1
        }
    }

    private func withdraw(_ w: SupplyOffers.Want) {
        Task { @MainActor in
            await market.withdrawWant(store, want: w)
            refresh += 1
        }
    }

    private func answer(_ o: SupplyOffers.Offer, accept: Bool) {
        Task { @MainActor in
            if let why = await market.answerCounter(store, offer: o, accept: accept) {
                MBHaptics.play(.refuse)
                message = why
            } else if accept {
                MBHaptics.play(.stamp)
            }
            refresh += 1
        }
    }

    private func askEnd(_ s: SupplierSheet, fee: Double) {
        pending = PendingAction(title: "End this supply?",
                                message: "Ending the supply costs a fee of two weeks of the order. \(s.lineTitle) then has no supplier until you pick one.",
                                button: "End the contract", destructive: true, alwaysAsk: true, amount: fee, currency: s.currency, tone: .danger, icon: "xmark.circle",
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
