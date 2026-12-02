import SwiftUI
import GameCore
import Countries
import Finance
import Events
import Businesses
import Simulation

enum SupplyLandedBasis {
    static let neutralWeekly = 2000.0
    static let compareUnits = 20

    static func rows(_ e: GameEngine, companyID: Int, listings: [SupplyListing], weekly: Double?, units: Int = compareUnits) -> [SupplyLanded.Row] {
        let spend: Double = (weekly ?? 0) > 0 ? (weekly ?? 0) : neutralWeekly
        return e.playerSupplyLanded(companyID: companyID, listings: listings, weeklyMarketSpend: spend, units: units)
    }

    static func lookup(_ rows: [SupplyLanded.Row]) -> [String: SupplyLanded.Row] {
        Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }
}

struct LandedCostLines: View {
    var row: SupplyLanded.Row
    var currency: Currency
    var priced: Bool

    private struct Part: Identifiable {
        var id: String
        var colour: Color
        var amount: Double
    }

    private var parts: [Part] {
        [Part(id: "Price", colour: MB.brass, amount: row.unitPrice),
         Part(id: "Freight", colour: MB.info, amount: row.freightPerUnit),
         Part(id: "Customs", colour: MB.series4, amount: row.crossesBorder ? row.customsPerUnit : 0)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if row.mode == nil {
                Text(priced ? "\(currency.tidyShort(row.unitPrice)) a unit. Delivered as a service: no freight or customs." : "Delivered as a service: no freight or customs.")
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            } else if priced {
                bar
                HStack(spacing: MB.Space.m) {
                    ForEach(parts) { (p: Part) in
                        HStack(spacing: MB.Space.xs) {
                            Circle().fill(p.colour).frame(width: 6, height: 6)
                            Text(p.id).mbText(.caption, color: MB.inkSoft)
                            Text(currency.tidyShort(p.amount)).mbText(.smallFigure, color: MB.ink)
                        }
                    }
                }
                HStack(spacing: MB.Space.xs) {
                    Text("Landed").mbText(.caption, color: MB.inkSoft)
                    Text(currency.tidyShort(row.landedPerUnit)).mbText(.rowFigure, color: MB.inkBright)
                    Text("a unit").mbText(.caption, color: MB.inkSoft)
                }
                Text(SupplyLanded.transitText(row)).mbText(.caption, color: MB.inkFaint)
            } else {
                let extra: Int = Int(((row.landedFactor - 1) * 100).rounded())
                Text("Freight" + (row.crossesBorder ? " and customs" : "") + " add about \(max(0, extra))% to the price.")
                    .mbText(.caption, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text(SupplyLanded.transitText(row)).mbText(.caption, color: MB.inkFaint)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var bar: some View {
        let total: Double = max(0.0001, parts.reduce(0) { (acc: Double, p: Part) -> Double in acc + p.amount })
        return GeometryReader { (g: GeometryProxy) in
            HStack(spacing: MB.Space.xxs) {
                ForEach(parts.filter { (p: Part) -> Bool in p.amount > 0 }) { (p: Part) in
                    Capsule().fill(p.colour).frame(width: max(3, (g.size.width - 4) * p.amount / total))
                }
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

struct StockOrderPopup: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var market: SupplyMarketStore = SupplyMarketStore.shared
    var companyID: Int
    var onDone: () -> Void
    @State private var pickedID: String?
    @State private var message: String?

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID), let basis = e.stockOrderBasis(companyID: companyID) {
            content(e, co, basis)
        } else {
            MBEmptyState(drawing: .nothingFound, title: "This company holds no stock to order.", action: nil)
        }
    }

    private func usable(_ e: GameEngine, _ co: Company) -> [SupplyListing] {
        guard let bd = e.data.catalog[co.type], let line = SupplyCatalogue.stockLine(co, bd) else { return [] }
        return market.service.listings(lineID: line.id).filter { e.playerSupplyAllowed(companyID: companyID, listing: $0) }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ co: Company, _ basis: StockOrderBasis) -> some View {
        let cur: Currency = e.currency(for: co)
        let today: Int = SupplyMarketStore.today(e)
        let units: Int = e.stockOrderUnits(companyID: companyID)
        let all: [SupplyListing] = usable(e, co)
        let rows: [SupplyLanded.Row] = e.playerSupplyLanded(companyID: companyID, listings: all, weeklyMarketSpend: basis.unitCost * Double(units), units: units)
        let byID: [String: SupplyListing] = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let known: Set<String> = market.service.knownSuppliers()
        VStack(alignment: .leading, spacing: MB.Space.m) {
            shelf(basis, units: units, cur: cur)
            if rows.isEmpty {
                MBEmptyState(drawing: .nothingFound, title: "No player offers stock your trade uses right now.", action: nil)
            }
            LazyVStack(spacing: MB.Space.m) {
                ForEach(Array(rows.prefix(6)), id: \.id) { (r: SupplyLanded.Row) in
                    if let l = byID[r.id] { offer(l, r, cur, today, known, units) }
                }
            }
            if let message { Text(message).mbText(.caption, color: MB.loss) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func shelf(_ basis: StockOrderBasis, units: Int, cur: Currency) -> some View {
        let target: Double = max(basis.target ?? 0, 1)
        let picked: Bool = pickedID != nil
        let after: Double = basis.held + Double(units)
        let shown: Double = picked ? after : basis.held
        HStack(spacing: MB.Space.l) {
            ZStack {
                MBRingGauge(value: basis.held / target, label: "On the shelf", tone: .brass, size: .s64)
                Circle()
                    .trim(from: 0, to: picked ? min(1, after / target) : 0)
                    .stroke(MB.brassHi.opacity(0.5), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 50, height: 50)
                    .animation(MBMotion.gauge, value: picked)
                MBRollingFigure(value: shown, format: { (v: Double) -> String in "\(Int(v.rounded()))" }, feedback: false)
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("On the shelf").mbText(.cardTitle, color: MB.ink)
                Text("\(Int(basis.held)) units" + (basis.target.map { " of about \(Int($0)) wanted" } ?? "") + ". This order brings in \(units) units at about \(cur.tidyShort(basis.unitCost)) a unit.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func offer(_ l: SupplyListing, _ r: SupplyLanded.Row, _ cur: Currency, _ today: Int, _ known: Set<String>, _ units: Int) -> some View {
        let room: Int = SupplyGuards.effectiveCapacity(l) - l.committedUnits
        let fit: SupplyFit = SupplyFit.of(free: Double(max(0, room)), need: Double(units))
        let availability: SupplyAvailability = SupplyGuards.availability(l, buyerLinkKeys: market.service.buyerLinkKeys, units: max(l.minOrder, units), today: today)
        let who: String = l.companyName.isEmpty ? l.ownerName : l.companyName
        VStack(alignment: .leading, spacing: MB.Space.s) {
            SupplyListingCard(listing: l, known: known.contains(l.ownerID), availability: availability, landed: r, currency: cur, landedPriced: true, selected: pickedID == l.id) {
                pickedID = pickedID == l.id ? nil : l.id
                message = nil
            }
            FitMark(fit: fit)
            if pickedID == l.id && availability == .available && fit != .cannot {
                Text("About \(cur.tidyShort(r.landedPerUnit * Double(units))) with freight and customs, paid now.").mbText(.caption, color: MB.inkSoft)
                MBHoldButton(title: "Hold to order from \(who)", doneTitle: "Ordered", tone: .gold, identifier: "stock-order-go") { place(l, units, who) }
            }
        }
    }

    private func place(_ l: SupplyListing, _ units: Int, _ who: String) {
        if let why = market.order(store, companyID: companyID, listing: l, units: units) {
            MBHaptics.play(.refuse)
            message = why
            return
        }
        store.show("\(units) units ordered from \(who). They join the shelves when they arrive.", tone: "good")
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            onDone()
        }
    }
}

struct InTransitSection: View {
    struct Ship: Equatable, Identifiable {
        var row: Shipments.Row
        var goods: String
        var id: Int { row.id }
    }

    var rows: [Ship]

    var body: some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("On the way").mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.s).accessibilityAddTraits(.isHeader)
                ForEach(rows) { (s: Ship) in
                    row(s)
                        .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .animation(MBMotion.enter, value: rows.map { (s: Ship) -> Int in s.id })
        }
    }

    private func arrival(_ r: Shipments.Row) -> String {
        let base: String = r.weeksLeft == 0 ? "Arrives this week" : r.weeksLeft == 1 ? "Arrives next week" : "Arrives in \(r.weeksLeft) weeks"
        return r.from.isEmpty ? base : base + " \u{00B7} from \(r.from)"
    }

    private func row(_ s: Ship) -> some View {
        let r: Shipments.Row = s.row
        let held: Bool = r.delayedWeeks > 0
        let fraction: Double = 1 / Double(r.weeksLeft + 1)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(r.supplier.tidyText).mbText(.name, color: MB.ink).lineLimit(1)
                Spacer(minLength: MB.Space.s)
                Text(s.goods).mbText(.rowFigure, color: MB.ink)
            }
            route(fraction: fraction, held: held)
            Text(arrival(r)).mbText(.caption, color: held ? MB.caution : MB.inkSoft)
            HStack(spacing: MB.Space.xs) {
                if held { MBStatusPill(text: "Held \(r.delayedWeeks) \(r.delayedWeeks == 1 ? "week" : "weeks") at the border", state: .tight) }
                if r.perishable { MBStatusPill(text: "Perishable", state: .tight) }
            }
        }
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func route(fraction: Double, held: Bool) -> some View {
        HStack(spacing: MB.Space.s) {
            GeometryReader { (g: GeometryProxy) in
                ZStack(alignment: .leading) {
                    Capsule().fill(MB.well).frame(height: 4)
                    Circle().fill(held ? MB.caution : MB.brassSpark).frame(width: 6, height: 6)
                        .offset(x: max(0, (g.size.width - 6) * fraction))
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 8)
            MBIconView(.cart, size: 12, color: MB.inkSoft)
        }
        .accessibilityHidden(true)
    }
}
