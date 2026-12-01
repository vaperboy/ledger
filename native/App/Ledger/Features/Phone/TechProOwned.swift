import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct TechOwnedCard: Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var units: String
    var condition: Double
    var status: TechTileStatus
    var photo: ArtSource?
    var icon: MBIcon
}

struct TechOwnedNeed: Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var detail: String
    var icon: MBIcon
    var required: Bool
}

struct TechProOwnedSummary: ScreenSummary {
    var health: Double?
    var conditionWord: String
    var unitsLine: String
    var missing: [TechOwnedNeed]
    var owned: [TechOwnedCard]

    static func make(_ e: GameEngine, companyID: Int) -> TechProOwnedSummary {
        let trade: String = e.state.company(companyID)?.type ?? ""
        let health: Double? = e.equipmentHealth(companyID: companyID)
        let list: [EquipmentMarket.Owned] = e.ownedEquipment(companyID: companyID)
        let needs: [EquipmentMarket.Need] = e.equipmentNeeds(companyID: companyID)
        let missing: [TechOwnedNeed] = needs.filter { (n: EquipmentMarket.Need) -> Bool in n.need > 0 && n.have + n.leased < n.need }.map { (n: EquipmentMarket.Need) -> TechOwnedNeed in
            TechOwnedNeed(id: n.equipmentID, name: n.name,
                          detail: "\(Int(saturating: (n.have + n.leased).rounded())) of \(Int(n.need))" + (n.required ? " \u{00B7} required to trade" : ""),
                          icon: TechCategory.of(n).mbIcon, required: n.required)
        }
        var units = 0
        var repairs = 0
        var cards: [TechOwnedCard] = []
        for o in list {
            let inRepair: Int = o.units.filter { (u: EquipmentMarket.UnitRow) -> Bool in u.daysInRepair > 0 }.count + o.vehicles.filter { (v: EquipmentMarket.VehicleRow) -> Bool in v.daysInRepair > 0 }.count
            let count: Int = o.units.count + o.vehicles.count
            let seen: [Double] = o.units.map { (u: EquipmentMarket.UnitRow) -> Double in u.seenCondition } + o.vehicles.map { (v: EquipmentMarket.VehicleRow) -> Double in v.seenCondition }
            let condition: Double = seen.isEmpty ? 0 : seen.reduce(0, +) / Double(seen.count)
            units += count
            repairs += inRepair
            let status: TechTileStatus = inRepair > 0 ? TechTileStatus(text: "In repair", state: .bad) : (condition < 0.48 ? TechTileStatus(text: "Worn", state: .tight) : TechTileStatus(text: "Good", state: .ok))
            let line: String = (count == 1 ? "1 unit" : "\(count) units") + (inRepair > 0 ? " \u{00B7} \(inRepair) in repair" : "")
            cards.append(TechOwnedCard(id: o.equipmentID, name: o.name, units: line, condition: min(1, max(0, condition)), status: status,
                                       photo: ArtAsset.source(ArtAsset.equipment(o.equipmentID, trade: trade)), icon: .wrench))
        }
        return TechProOwnedSummary(health: health, conditionWord: health.map { (x: Double) -> String in Words.level(x * 100, scale: .condition) } ?? "\u{2013}",
                                   unitsLine: (units == 1 ? "1 unit" : "\(units) units") + (repairs > 0 ? " \u{00B7} \(repairs) in repair" : ""), missing: missing, owned: cards)
    }
}

struct TechProOwnedView: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var onBuy: (String) -> Void

    var body: some View {
        Group {
            if let s = store.summary("tp.owned.\(companyID)", { (e: GameEngine) -> TechProOwnedSummary in TechProOwnedSummary.make(e, companyID: companyID) }) {
                MBScroll { content(s) }
            } else {
                Color.clear
            }
        }
        .accessibilityIdentifier("tp-owned")
    }

    @ViewBuilder private func content(_ s: TechProOwnedSummary) -> some View {
        if s.owned.isEmpty && s.missing.isEmpty {
            MBEmptyState(drawing: .nothingYet, title: "Nothing bought yet.", actionTitle: "Browse the store") { onBuy("") }
        } else {
            HStack(spacing: MB.Space.l) {
                MBRingGauge(value: s.health ?? 0, label: "Condition", tone: (s.health ?? 0) >= 0.8 ? .gain : ((s.health ?? 0) >= 0.48 ? .brass : .loss), size: .s64)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(s.conditionWord).mbText(.screenTitle)
                    Text(s.unitsLine).mbText(.caption)
                }
                Spacer(minLength: 0)
            }
            .padding(MB.Space.l)
            .mbCard()
            if !s.missing.isEmpty {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text("Still needed").mbText(.cardTitle)
                    VStack(spacing: 0) {
                        ForEach(s.missing) { (n: TechOwnedNeed) in
                            MBRow(title: n.name, subtitle: n.detail, leading: {
                                MBIconView(n.icon, size: 18, color: n.required ? MB.loss : MB.caution)
                            }, trailing: {
                                Button("Shop") { onBuy(n.id) }
                                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                                    .accessibilityIdentifier("tp-shop-\(n.id)")
                            })
                        }
                    }
                    .mbCard()
                }
            }
            if !s.owned.isEmpty {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text("What you own").mbText(.cardTitle)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)], spacing: MB.Space.gutter) {
                        ForEach(s.owned) { (c: TechOwnedCard) in
                            TechOwnedTile(card: c) {
                                store.openCompany(companyID, section: .operations, part: OpsPart.equipment.rawValue)
                            }
                        }
                    }
                }
            }
        }
    }
}

struct TechOwnedTile: View {
    let card: TechOwnedCard
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                ArtImage(source: card.photo, size: CGSize(width: 56, height: 56), shape: .rounded(0.22)) {
                    MBIconView(card.icon, size: 22, color: MB.brass).frame(width: 56, height: 56).mbWell()
                }
                Text(card.name).mbText(.name).lineLimit(2).multilineTextAlignment(.leading)
                Text(card.units).mbText(.caption).lineLimit(2).multilineTextAlignment(.leading)
                HStack {
                    MBStatusPill(text: card.status.text, state: card.status.state)
                    Spacer(minLength: 0)
                    MBRingGauge(value: card.condition, label: "Condition", tone: card.condition >= 0.8 ? .gain : (card.condition >= 0.48 ? .brass : .loss), size: .s28)
                }
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tp-owned-\(card.id)")
    }
}
