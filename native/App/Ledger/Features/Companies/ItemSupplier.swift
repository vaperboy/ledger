import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum SupplierSubject: Identifiable, Hashable {
    case item(String)
    case line(String)

    var id: String {
        switch self {
        case .item(let i): return "item:" + i
        case .line(let l): return "line:" + l
        }
    }

    init?(id: String) {
        if id.hasPrefix("item:") { self = .item(String(id.dropFirst(5))) }
        else if id.hasPrefix("line:") { self = .line(String(id.dropFirst(5))) }
        else { return nil }
    }

    init(_ ask: SupplyAsk, itemID: String) {
        switch ask {
        case .item: self = .item(itemID)
        case .line(let l): self = .line(l)
        }
    }
}

fileprivate enum SupplierRank: Int, CaseIterable, Hashable {
    case cheapest, reliable

    var title: String { self == .cheapest ? "Cheapest" : "Most reliable" }
}

private enum SupplierAction {
    case vendor(String)
    case offer(SupplyOfferRow)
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
    var quality: String = ""
    // How an own company charges (full price, cost plus, at cost); the choices of one company share a single row.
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
    var weekly: Double
    var lineID: String?
    var lineTitle: String
    var goodsTier: Bool
    var need: String
    var cooldown: Int = 0
    var endFee: Double?
    var itemID: String?
}

private struct SupplierSheetSummary {
    var now: SupplierChoice?
    var hasOthers: Bool
    var noMatch: Bool
    var own: [SupplierChoice]
    var players: [SupplierChoice]
    var unavailable: [SupplierChoice]
    var suggested: SupplierChoice?
    var choosable: Bool

    static func make(_ sheet: SupplierSheet, query: String, rank: SupplierRank) -> SupplierSheetSummary {
        let now: SupplierChoice? = sheet.choices.first { (c: SupplierChoice) -> Bool in c.current }
        let all: [SupplierChoice] = sheet.choices.filter { (c: SupplierChoice) -> Bool in !c.current }
        let others: [SupplierChoice] = all.filter { (c: SupplierChoice) -> Bool in matches(c, sheet, query) }
        let usable: [SupplierChoice] = ranked(others.filter { (c: SupplierChoice) -> Bool in c.blocked == nil }, rank)
        let fine: SupplierChoice? = usable.first(where: { (c: SupplierChoice) -> Bool in c.fit == .fine })
        return SupplierSheetSummary(now: now, hasOthers: !all.isEmpty, noMatch: others.isEmpty && !all.isEmpty,
                                    own: usable.filter { (c: SupplierChoice) -> Bool in c.company.isOwn },
                                    players: usable.filter { (c: SupplierChoice) -> Bool in !c.company.isOwn },
                                    unavailable: others.filter { (c: SupplierChoice) -> Bool in c.blocked != nil },
                                    suggested: now == nil ? (fine ?? usable.first) : nil, choosable: now != nil || !usable.isEmpty)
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
        .onAppear { withAnimation(motion.reduceMotion ? MBMotion.fade : .easeOut(duration: 0.25)) { drawn = 1 } }
    }
}

// Pick who supplies a line or an item. The game orders what the company needs; the player only picks the company.
struct SupplierPopup: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbMotion) private var motion
    private let market: SupplyMarketStore = SupplyMarketStore.shared
    var companyID: Int
    var subject: SupplierSubject
    var asking: Bool = false
    var onClose: () -> Void
    var onOpenOwner: ((SupplierOwnerRef) -> Void)? = nil
    @State private var rank: SupplierRank = .cheapest
    @State private var message: String?
    @State private var confirming: SupplierChoice?
    @State private var opened: String?
    @State private var modePick: String?
    @State private var query: String = ""
    @State private var pending: PendingAction?
    @State private var sheet: SupplierSheet?
    @State private var summary: SupplierSheetSummary?
    @State private var goodsClass: Int = 1
    @State private var ownName: String = ""
    @State private var ownLogo: String = ""
    @State private var gone: Bool = false
    @State private var loading: Bool = true
    @State private var refresh: Int = 0

    private var slide: AnyTransition {
        motion.reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: 12)), removal: .opacity)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if gone {
                MBEmptyState(drawing: .nothingFound, title: "This is gone.", actionTitle: "Done", action: onClose)
                    .mbSheetTitle("Supplier")
            } else if let sheet, let summary {
                if let c = confirming {
                    confirmView(c, sheet).id("confirm").transition(slide)
                } else {
                    listView(sheet, summary).id("list").transition(slide)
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
        .animation(MBMotion.enter, value: confirming?.id)
        .mbConfirm($pending)
        .task(id: refresh) { rebuild() }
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

    private func rebuild() {
        guard let e = store.engine, let co = e.state.company(companyID), let built = makeSheet(e, co) else {
            gone = true
            return
        }
        let raw: JSONValue = co.value("src")["c"]
        goodsClass = min(2, max(0, raw.isNull ? 1 : raw.int))
        ownName = co.name
        ownLogo = e.companyLogoID(companyID: companyID)
        gone = false
        sheet = built
        derive()
    }

    private func derive() {
        guard let sheet else { return }
        summary = SupplierSheetSummary.make(sheet, query: query, rank: rank)
    }

    private func makeSheet(_ e: GameEngine, _ co: Company) -> SupplierSheet? {
        switch subject {
        case .item(let id): return itemSheet(e, co, id)
        case .line(let id): return lineSheet(e, co, id)
        }
    }

    private func itemSheet(_ e: GameEngine, _ co: Company, _ id: String) -> SupplierSheet? {
        guard let p = e.itemPage(companyID: companyID, itemID: id), !p.offers.isEmpty else { return nil }
        let cur: Currency = e.currency(for: co)
        let currentID: String? = p.record?.supplierID
        let need: Int = e.itemMonthlyNeed(companyID: companyID, itemID: id)
        // Fill-in sellers cover the item up to the line's seller count; they look like any other player's company.
        let target: Int = Self.sellerTarget(e, id)
        let shown: [ItemModels.SupplyLine] = p.offers.enumerated().filter { (n: Int, o: ItemModels.SupplyLine) -> Bool in n < target || o.vendorID == currentID }.map { (_, o: ItemModels.SupplyLine) -> ItemModels.SupplyLine in o }
        let choices: [SupplierChoice] = shown.map { (o: ItemModels.SupplyLine) -> SupplierChoice in
            let mine: Bool = o.vendorID == currentID
            var company: SupplierCompany = SupplierCompany.from(o, engine: e)
            company.backdropID = Self.fillBackdrop(company.name)
            return SupplierChoice(id: o.vendorID, company: company, price: itemAmount(o.buyPrice, cur) + " a unit", trust: o.reliability,
                                  delivery: o.leadDays > 0 ? "\(o.leadDays) days" : "", cost: o.buyPrice, current: mine,
                                  blocked: !mine && o.fit == .cannot ? "Cannot supply what it needs" : nil, action: .vendor(o.vendorID), fit: o.fit)
        }
        let weeks: Int = e.itemRepickWeeksLeft(companyID: companyID, itemID: id)
        let fee: Double? = currentID == nil ? nil : e.itemCancelFee(companyID: companyID, itemID: id)
        return SupplierSheet(title: "Who supplies \(p.item.name.tidyText)?", subtitle: "It needs about \(need) units a month. Pick who you buy them from.", currency: cur,
                             choices: choices, governed: nil, weekly: 0, lineID: nil, lineTitle: p.item.name, goodsTier: false, need: "\(need) units a month",
                             cooldown: weeks, endFee: fee, itemID: id)
    }

    private func lineSheet(_ e: GameEngine, _ co: Company, _ id: String) -> SupplierSheet? {
        guard let row = e.supplyLines(companyID: companyID).flatMap({ $0.rows }).first(where: { $0.id == id }) else { return nil }
        let cur: Currency = e.currency(for: co)
        let contract: SupplyContract? = market.service.contract(buyerCompanyID: companyID, lineID: id)
        // Your own companies (once each), other players, and fill-in players that bring the line to four to six sellers and step aside as real players join.
        let realCount: Int = row.governed == nil ? market.service.listings(lineID: id).filter { (l: SupplyListing) -> Bool in e.playerSupplyAllowed(companyID: companyID, listing: l) }.count : 0
        let fillIns: [SupplyOfferRow] = row.offers.filter { (o: SupplyOfferRow) -> Bool in o.fillSlot != nil }.sorted { (a: SupplyOfferRow, b: SupplyOfferRow) -> Bool in (a.fillSlot ?? 0) < (b.fillSlot ?? 0) }
        let kept: Set<String> = Set(Suppliers.shownFillIns(fillIns.map { (o: SupplyOfferRow) -> (id: String, isCurrent: Bool) in (id: o.id, isCurrent: o.isCurrent) }, target: Self.sellerTarget(e, id), real: realCount))
        let own: [SupplierChoice] = Self.oneRowPerCompany(row.offers.filter { (o: SupplyOfferRow) -> Bool in o.isOwn || kept.contains(o.id) }.map { (o: SupplyOfferRow) -> SupplierChoice in
            var cost: Double = 1
            if let w = o.weekly, let base = row.weekly, base > 0 { cost = w / base }
            var blocked: String? = o.blocked
            if blocked == nil && !o.isCurrent && o.fit == .cannot { blocked = "Cannot supply what you need" }
            return SupplierChoice(id: "o:" + o.id, company: SupplierCompany.from(o, engine: e), price: o.weekly.map { cur.tidyShort($0) + " a week" } ?? "Paid per job",
                                  trust: o.trust, delivery: Self.leadText(o.lead), cost: cost, current: o.isCurrent && contract == nil, blocked: blocked,
                                  action: .offer(o), fit: o.fit, quality: o.quality, modeName: Self.modeWord(o.detail))
        })
        var choices: [SupplierChoice] = own
        if row.governed == nil && !SupplyMarketCatalogue.tradesSupplying(line: id).isEmpty {
            choices.append(contentsOf: listingChoices(e, row, cur, contract))
        }
        // A running player contract whose listing is gone still shows as the current supplier.
        if contract != nil, !choices.contains(where: { (c: SupplierChoice) -> Bool in c.current }),
           let o = row.offers.first(where: { (x: SupplyOfferRow) -> Bool in x.isCurrent && x.fillSlot == nil && !x.isOwn }) {
            choices.append(SupplierChoice(id: "o:" + o.id, company: SupplierCompany.from(o, engine: e), price: o.weekly.map { cur.tidyShort($0) + " a week" } ?? "Paid per job",
                                          trust: o.trust, delivery: Self.leadText(o.lead), cost: 1, current: true, blocked: nil, action: .offer(o), fit: o.fit, quality: o.quality))
        }
        return SupplierSheet(title: "Who supplies \(row.title.lowercased())?", subtitle: "You need about \(row.need) units a week. Pick who you buy them from.", currency: cur,
                             choices: choices, governed: row.governed, weekly: row.weekly ?? 0, lineID: id, lineTitle: row.title, goodsTier: row.input == "goods",
                             need: "\(row.need) units a week", cooldown: 0,
                             endFee: contract == nil ? nil : e.playerSupplyCancelFee(companyID: companyID, lineID: id), itemID: nil)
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
            var price: String = SupplyMarketWords.price(l.priceTier)
            var delivery: [String] = []
            if let r {
                price = cur.tidyShort(r.landedPerUnit * Double(max(1, row.need))) + " a week"
                if r.mode != nil { delivery.append("\(Int(saturating: r.distanceKm.rounded())) km" + (r.crossesBorder ? " abroad" : "")) }
            }
            if l.leadDays > 0 { delivery.append("\(l.leadDays) days") }
            var blocked: String? = a == .belowMinimum(l.minOrder) || a == .full ? nil : a.message.map { Self.short($0) }
            if blocked == nil && !mine && fit == .cannot { blocked = "Cannot supply what you need" }
            return SupplierChoice(id: "l:" + l.id, company: SupplierCompany.from(l, engine: e), price: price, trust: l.record.ordersTotal == 0 ? nil : l.record.deliveredShare,
                                  delivery: delivery.joined(separator: " \u{00B7} "), cost: l.priceFactor * (r?.landedFactor ?? 1), current: mine, blocked: blocked,
                                  action: .listing(l), fit: fit, quality: SupplyMarketWords.quality(l.qualityTier))
        }
    }

    // Four to six sellers per line, steady through a day and different between lines and days.
    private static func sellerTarget(_ e: GameEngine, _ key: String) -> Int {
        Suppliers.sellerTarget(line: key, day: SupplyMarketStore.today(e))
    }

    private static func fillBackdrop(_ name: String) -> String { SupplierCompany.fillBackdrop(name) }

    // Your own company can charge three ways; it shows once, as the way in use or else the cheapest, with the others as choices on the confirm page.
    private static func oneRowPerCompany(_ list: [SupplierChoice]) -> [SupplierChoice] {
        Suppliers.onePerCompany(list, company: { (c: SupplierChoice) -> Int? in c.company.companyID }, isCurrent: { (c: SupplierChoice) -> Bool in c.current },
                                isOpen: { (c: SupplierChoice) -> Bool in c.blocked == nil }, cost: { (c: SupplierChoice) -> Double in c.cost })
            .map { (m: (pick: SupplierChoice, modes: [SupplierChoice])) -> SupplierChoice in
                var pick: SupplierChoice = m.pick
                pick.modes = m.modes
                return pick
            }
    }

    // "Yours · Full price" reads as "Full price".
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
            if s.choices.count > 1 {
                HStack(spacing: MB.Space.s) {
                    MBIconView(.magnifier, size: 18, color: MB.inkSoft)
                    MBField(text: $query)
                }
                .accessibilityIdentifier("supply-search")
            }
            if let g = s.governed { Text(g.tidyText).mbText(.caption, color: MB.caution) }
            if s.goodsTier { goodsTier() }
            if s.cooldown > 0 {
                Text("You changed this supplier recently. You can pick another one in \(s.cooldown) \(s.cooldown == 1 ? "week" : "weeks"). The first pick is free.")
                    .mbText(.caption, color: MB.caution)
            }
            if let now = sum.now {
                heading("Your supplier now")
                row(now, locked: true)
                if let fee = s.endFee {
                    Button("End this supply") { askEnd(s, fee: fee) }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("supply-end")
                    Text("Ending it costs two weeks of the order, about " + s.currency.tidyShort(fee) + ". Either side can end it.").mbText(.caption, color: MB.inkSoft)
                }
            } else {
                Text("No supplier chosen yet.").mbText(.caption, color: MB.caution)
            }
            if sum.noMatch { Text("No supplier matches that search.").mbText(.caption, color: MB.inkSoft) }
            if !sum.hasOthers && sum.now == nil && !loading { Text("No player sells this yet.").mbText(.caption, color: MB.inkSoft) }
            if sum.own.count + sum.players.count > 1 {
                MBSegmented(selection: $rank, items: SupplierRank.allCases, title: { (r: SupplierRank) -> String in r.title }, style: .range, label: "Order suppliers")
            }
            section("Your companies", sum.own, s)
            section("Other players", sum.players, s)
            if loading && s.lineID != nil {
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
        .mbSheetFooter { footer(sum) }
        .accessibilityIdentifier("item-supplier-chooser")
    }

    @ViewBuilder private func section(_ title: String, _ list: [SupplierChoice], _ s: SupplierSheet) -> some View {
        if !list.isEmpty {
            heading(title)
            VStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.id) { (n: Int, c: SupplierChoice) in
                    if n > 0 { MBHairline() }
                    row(c, locked: s.governed != nil || s.cooldown > 0)
                }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).mbText(.overline, color: MB.inkSoft).padding(.top, MB.Space.xs)
    }

    @ViewBuilder private func footer(_ sum: SupplierSheetSummary) -> some View {
        if asking, let n = sum.now {
            HStack(spacing: MB.Space.s) {
                Button("Decide later") { onClose() }
                    .buttonStyle(MBQuietButtonStyle()).accessibilityIdentifier("item-supplier-done")
                Button("Keep \(n.name.tidyText)") { keep() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular)).accessibilityIdentifier("item-supplier-keep")
            }
        } else if asking, let c = sum.suggested {
            HStack(spacing: MB.Space.s) {
                Button("Decide later") { onClose() }
                    .buttonStyle(MBQuietButtonStyle()).accessibilityIdentifier("item-supplier-done")
                Button("Use \(c.name.tidyText)") { confirming = c; message = nil }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular)).accessibilityIdentifier("item-supplier-use")
            }
        } else {
            Button(asking ? "Decide later" : "Done") { onClose() }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular)).accessibilityIdentifier("item-supplier-done")
        }
    }

    private func keep() {
        MBHaptics.play(.outcomeGood)
        onClose()
    }

    @ViewBuilder private func trust(_ t: Double?) -> some View {
        if let t {
            let share: Double = min(1, max(0, t))
            MBRingGauge(value: share, label: "Trust", tone: share >= 0.95 ? .gain : share >= 0.88 ? .brass : .caution, size: .s28)
        } else {
            Text("New").mbText(.caption, color: MB.inkSoft)
        }
    }

    private func subtitle(_ c: SupplierChoice) -> String {
        ([c.price, c.quality, c.delivery].filter { (s: String) -> Bool in !s.isEmpty }).joined(separator: " \u{00B7} ")
    }

    private func row(_ c: SupplierChoice, locked: Bool) -> some View {
        let open: Bool = opened == c.id
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            if c.current {
                MBRow(title: c.name.tidyText, subtitle: subtitle(c), leading: { SupplierCrest(logoID: c.company.logoID, name: c.name, diameter: 36) },
                      trailing: { MBChip(title: "In use", isSelected: true) {} })
            } else {
                Button {
                    MBHaptics.play(.tick)
                    withAnimation(MBMotion.enter) { opened = open ? nil : c.id }
                } label: {
                    MBRow(title: c.name.tidyText, subtitle: subtitle(c), leading: { SupplierCrest(logoID: c.company.logoID, name: c.name, diameter: 36) }, trailing: {
                        HStack(spacing: MB.Space.xs) {
                            if c.company.isOwn { YoursMark() }
                            FitMark(fit: c.fit)
                            trust(c.trust)
                        }
                    })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityHint(open ? "Hides the company card" : "Shows the company card")
            }
            if let why = c.blocked { Text(why).mbText(.caption, color: MB.inkSoft).lineLimit(2) }
            if open && !c.current {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    SupplierCompanyCard(company: c.company, onOpenOwner: ownerAction(c))
                    if c.blocked == nil && !locked {
                        Button("Use this supplier") { MBHaptics.play(.tick); confirming = c; message = nil }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("supply-use-\(c.id)")
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func ownerAction(_ c: SupplierChoice) -> (() -> Void)? {
        guard !c.company.ownerCode.isEmpty, !c.company.isOwn else { return nil }
        let ref: SupplierOwnerRef = c.company.ownerRef
        if let open = onOpenOwner { return { open(ref) } }
        return { onClose(); store.push(.supplierOwner(ref)) }
    }

    private func goodsTier() -> some View {
        let binding = Binding<Int>(get: { goodsClass }, set: { (v: Int) in
            _ = store.act { $0.chooseGoodsClass(companyID: companyID, goodsClass: v) }
            MBHaptics.play(.tick)
            goodsClass = v
            refresh += 1
        })
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Quality").mbText(.overline, color: MB.inkSoft)
            MBSegmented(selection: binding, items: [0, 1, 2], title: { (i: Int) -> String in Suppliers.goodsClassNames[i] }, style: .range, label: "Goods quality")
        }
    }

    private func confirmView(_ base: SupplierChoice, _ s: SupplierSheet) -> some View {
        let c: SupplierChoice = base.modes.first(where: { (m: SupplierChoice) -> Bool in m.id == modePick }) ?? base
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: 0) {
                SupplierCrest(logoID: ownLogo, name: ownName, diameter: 44)
                SupplierThread()
                SupplierCrest(logoID: c.company.logoID, name: c.name, diameter: 44)
            }
            SupplierCompanyCard(company: c.company, onOpenOwner: ownerAction(c))
            if base.modes.count > 1 {
                Text("How it charges").mbText(.overline, color: MB.inkSoft)
                MBSegmented(selection: Binding<String>(get: { c.id }, set: { (id: String) in modePick = id }), items: base.modes.map { (m: SupplierChoice) -> String in m.id },
                            title: { (id: String) -> String in base.modes.first(where: { (m: SupplierChoice) -> Bool in m.id == id })?.modeName ?? "" },
                            style: .range, label: "How it charges")
            }
            MBRow(title: "Price", trailing: { Text(c.price).mbText(.rowFigure, color: MB.ink) })
            MBRow(title: "You need", trailing: { Text(s.need).mbText(.rowFigure, color: MB.ink) })
            if c.fit == .mayFallShort { Text("They are close to full. Some weeks they may deliver less than you need.").mbText(.caption, color: MB.caution) }
            if case .listing = c.action {
                Text("Either side can end it later for a fee of two weeks of the order.").mbText(.caption, color: MB.inkSoft)
            }
            if let message { Text(message).mbText(.caption, color: MB.loss) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle("Use \(c.name.tidyText)?")
        .mbSheetFooter {
            HStack(spacing: MB.Space.s) {
                Button("Back") { confirming = nil; message = nil }
                    .buttonStyle(MBQuietButtonStyle()).accessibilityIdentifier("supply-order-back")
                MBHoldButton(title: "Hold to sign", doneTitle: "Signed", tone: .gold, identifier: "supply-order-confirm") { apply(c, s) }
            }
        }
        .accessibilityIdentifier("supply-confirm")
    }

    private func apply(_ c: SupplierChoice, _ s: SupplierSheet) {
        switch c.action {
        case .vendor(let vendor): chooseVendor(vendor, c.name)
        case .listing(let l): signListing(l, s)
        case .offer(let o): chooseOffer(o)
        }
    }

    private func signListing(_ l: SupplyListing, _ s: SupplierSheet) {
        guard let lineID = s.lineID else { return }
        let r: SupplySignResult = market.sign(store, companyID: companyID, lineID: lineID, listing: l, weeklyMarketSpend: s.weekly)
        switch r {
        case .signed:
            MBHaptics.play(.stamp)
            let who: String = l.companyName.isEmpty ? l.ownerName : l.companyName
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(400))
                MBHaptics.play(.close)
                store.outcome(chosen: "\(who) for \(s.lineTitle)", result: "\(who) now supplies \(s.lineTitle.lowercased()), \(s.need).")
                onClose()
            }
        case .refused(let why):
            MBHaptics.play(.refuse)
            message = why
        }
    }

    private func fallbackName(_ s: SupplierSheet) -> String {
        store.engine?.defaultSellerName(companyID: companyID, line: s.lineID) ?? "its default seller"
    }

    private func askEnd(_ s: SupplierSheet, fee: Double) {
        pending = PendingAction(title: "End this supply?",
                                message: "Ending the supply costs a fee of two weeks of the order. \(s.lineTitle) then goes back to " + fallbackName(s) + ".",
                                button: "End the contract", destructive: true, alwaysAsk: true, amount: fee, currency: s.currency, tone: .danger, icon: "xmark.circle",
                                run: { endSupply(s) })
    }

    private func endSupply(_ s: SupplierSheet) {
        let id: Int = companyID
        var why: String?
        if let item = s.itemID {
            let r: SettingResult? = store.act { $0.cancelItemSupplier(companyID: id, itemID: item) }
            if case .refused(let w)? = r { why = w }
        } else if let line = s.lineID {
            why = market.end(store, companyID: id, lineID: line)
        }
        if let why { MBHaptics.play(.refuse); message = why; return }
        store.saved("supply ended")
        onClose()
    }

    private func chooseVendor(_ vendor: String, _ name: String) {
        guard case .item(let item) = subject else { return }
        let id: Int = companyID
        let r = store.act { $0.setItemSupplier(companyID: id, itemID: item, vendorID: vendor) }
        if case .refused(let why)? = r { MBHaptics.play(.refuse); message = why; return }
        if r?.didChange == true { store.saved("supplied by " + name) }
        onClose()
    }

    private func chooseOffer(_ o: SupplyOfferRow) {
        let id: Int = companyID
        let result: SupplierSwitchResult? = store.act { $0.chooseSupply(companyID: id, change: o.change) }
        switch result {
        case .ok?:
            store.saved("supplied by " + o.name)
            onClose()
        case .notKnownWell?: MBHaptics.play(.refuse); message = "They do not know you well enough yet. Buy from them for a while first."
        case .governed?: MBHaptics.play(.refuse); message = "A chain rule or your franchise agreement fixes this supplier."
        default: MBHaptics.play(.refuse); message = "That supplier is not available for this company now."
        }
    }
}
