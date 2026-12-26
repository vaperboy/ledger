import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct EquipmentSummary {
    struct Item: Identifiable {
        var id: String
        var equipmentID: String
        var name: String
        var detail: String
        var seen: Double
        var down: Int
        var target: EquipmentTarget
        var risk: Double
        var needsCare: Bool { down > 0 || seen < 0.48 }
    }

    struct Plan: Identifiable {
        var id: String
        var equipmentID: String
        var name: String
        var detail: String
        var status: String
        var state: MBStatusPill.State
    }

    struct Spare: Identifiable {
        var id: Int
        var ref: AssetRef
        var name: String
        var detail: String
        var canSell: Bool
    }

    struct Missing: Identifiable {
        var id: String
        var equipmentID: String
        var name: String
        var detail: String
        var price: String
        var essential: Bool = false
    }

    var tradeID: String
    var companyName: String
    var machineCount: Int
    var vehicleCount: Int
    var relevant: Bool
    var machines: Bool
    var vehicles: Bool
    var software: Bool
    var attention: Int
    var missing: [Missing]
    var machineItems: [Item]
    var machinePlans: [Plan]
    var vehicleItems: [Item]
    var softwarePlans: [Plan]
    var spare: [Spare]
    var users: Int
    var running: String
    var runningPeriod: String

    static func careFirst(_ items: [Item]) -> [Item] {
        items.sorted { (a: Item, b: Item) -> Bool in (a.needsCare ? 0 : 1, -a.risk, a.name, a.id) < (b.needsCare ? 0 : 1, -b.risk, b.name, b.id) }
    }

    static func headline(_ attention: Int, missing: Int = 0) -> String {
        if attention == 0 { return "All in order" }
        if attention == missing { return missing == 1 ? "1 thing is missing" : "\(missing) things are missing" }
        return attention == 1 ? "One thing needs care" : "\(attention) things need care"
    }

    var onlyMissing: Bool { !missing.isEmpty && attention == missing.count }

    static func make(_ e: GameEngine, _ co: Company) -> EquipmentSummary {
        let rel = e.equipmentRelevance(companyID: co.id)
        let needs: [EquipmentMarket.Need] = e.equipmentNeeds(companyID: co.id)
        let owned: [EquipmentMarket.Owned] = e.ownedEquipment(companyID: co.id)
        let cur: Currency = e.currency(for: co)
        let short: [EquipmentMarket.Need] = needs.filter { (n: EquipmentMarket.Need) -> Bool in
            guard n.ofTrade, n.need > 0, n.have < n.need else { return false }
            return n.isVehicle ? rel.vehicles : n.isSoftware ? rel.software : rel.machines
        }
        func isMachine(_ o: EquipmentMarket.Owned) -> Bool { o.kind != "veh" && o.kind != "soft" }
        func price(_ x: EquipmentMarket.Need) -> String {
            "from " + cur.compact(x.newPrice)
        }
        func plan(_ o: EquipmentMarket.Owned) -> Plan {
            var sub: String = ""
            var status: String = "Leased"
            var state: MBStatusPill.State = .closed
            if o.subscription != nil {
                sub = cur.compact(o.subscriptionMonthly) + " a month"
                status = "Active"; state = .ok
            } else if o.licence != nil {
                status = o.outdated ? "Outdated" : "Current"; state = o.outdated ? .tight : .ok
            } else if o.leasedCount > 0 {
                sub = "\(Int(o.leasedCount)) on lease, " + cur.compact(o.leaseMonthly) + " a month"
            }
            return Plan(id: "plan-" + o.equipmentID, equipmentID: o.equipmentID, name: o.name, detail: sub, status: status, state: state)
        }
        func unitName(_ o: EquipmentMarket.Owned, _ u: EquipmentMarket.UnitRow, _ index: Int) -> String {
            if !u.name.isEmpty && u.name != o.name { return u.name }
            return o.units.count > 1 ? "\(o.name) \(index + 1)" : o.name
        }
        let machineOwned: [EquipmentMarket.Owned] = owned.filter { isMachine($0) }
        let machineItems: [Item] = machineOwned.flatMap { (o: EquipmentMarket.Owned) -> [Item] in
            o.units.enumerated().map { (n: Int, u: EquipmentMarket.UnitRow) -> Item in
                var parts: [String] = []
                if u.year > 0 { parts.append("\(u.year)") }
                if u.boughtUsed { parts.append("bought used") }
                return Item(id: "m\(o.equipmentID)\(u.id)", equipmentID: o.equipmentID, name: unitName(o, u, n), detail: parts.joined(separator: " \u{00B7} "),
                            seen: u.seenCondition, down: u.daysInRepair, target: .machine(equipmentID: o.equipmentID, unitID: u.id),
                            risk: EquipmentMarket.breakChance(u.weeklyBreakChance))
            }
        }
        let perk: EquipmentMarket.Owned? = owned.first { $0.equipmentID == CompanyCarPerk.equipmentID }
        let vehicleOwned: [EquipmentMarket.Owned] = owned.filter { $0.kind == "veh" && $0.equipmentID != CompanyCarPerk.equipmentID } + (perk.map { [$0] } ?? [])
        let vehicleItems: [Item] = vehicleOwned.flatMap { (o: EquipmentMarket.Owned) -> [Item] in
            o.vehicles.map { (v: EquipmentMarket.VehicleRow) -> Item in
                var parts: [String] = []
                if v.kilometres > 0 { parts.append("\(v.kilometres.whole) km") }
                if !v.driver.isEmpty { parts.append("driver " + v.driver) }
                if parts.isEmpty { parts.append(v.mode == "fin" ? "Financed" : v.mode == "lease" ? "Leased" : "Owned") }
                let name: String = o.equipmentID == CompanyCarPerk.equipmentID && !v.driver.isEmpty ? v.driver : v.name
                return Item(id: "v\(o.equipmentID)\(v.id)", equipmentID: o.equipmentID, name: name, detail: parts.joined(separator: " \u{00B7} "),
                            seen: v.seenCondition, down: v.daysInRepair, target: .vehicle(equipmentID: o.equipmentID, vehicleID: v.id),
                            risk: EquipmentMarket.breakChance(v.weeklyBreakChance))
            }
        }
        let softwareNeeds: [EquipmentMarket.Need] = needs.filter { (n: EquipmentMarket.Need) -> Bool in
            guard n.isSoftware, n.ofTrade || n.have > 0 else { return false }
            return !(n.need > 0 && n.have < n.need)
        }
        let softwarePlans: [Plan] = softwareNeeds.map { (x: EquipmentMarket.Need) -> Plan in
            if let o = owned.first(where: { $0.equipmentID == x.equipmentID }) { return plan(o) }
            return Plan(id: "soft-" + x.equipmentID, equipmentID: x.equipmentID, name: x.name, detail: price(x), status: "Not owned", state: .closed)
        }
        let spare: [Spare] = e.spareMachines(forCompany: co.id).map { (m: MarketOwnedMachine) -> Spare in
            Spare(id: m.id, ref: m.ref, name: m.name, detail: TradeWords.age(m.ageYears), canSell: m.band != nil)
        }
        let worn: Int = (machineItems + vehicleItems).filter { $0.needsCare }.count
        let run = e.fleetRunningCosts(companyID: co.id)
        return EquipmentSummary(
            tradeID: co.type, companyName: co.name,
            machineCount: machineOwned.reduce(0) { $0 + Int($1.count) + Int($1.leasedCount) },
            vehicleCount: owned.filter { $0.kind == "veh" }.reduce(0) { $0 + $1.vehicles.count },
            relevant: rel.machines || rel.vehicles || rel.software, machines: rel.machines, vehicles: rel.vehicles, software: rel.software,
            attention: short.filter { $0.essential }.count + worn + owned.filter { $0.outdated }.count,
            missing: short.map { (x: EquipmentMarket.Need) -> Missing in
                let none: Bool = x.have < 1
                let lack: String = none ? (x.required ? "Blocks trading" : "Missing") : "\(Int(saturating: (x.have).rounded())) of \(Int(x.need))"
                let state: String = x.essential ? lack : "Optional extra"
                return Missing(id: x.id, equipmentID: x.equipmentID, name: x.name, detail: state, price: price(x), essential: x.essential)
            },
            machineItems: careFirst(machineItems),
            machinePlans: machineOwned.filter { $0.subscription != nil || $0.licence != nil || $0.leasedCount > 0 }.map { plan($0) },
            vehicleItems: careFirst(vehicleItems), softwarePlans: softwarePlans, spare: spare, users: EquipmentMarket.users(e.state, co),
            running: run.total > 0 ? cur.compact(run.total) : "", runningPeriod: "a week")
    }
}

struct CompanyEquipmentScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    @Environment(\.mbTabActive) private var tabActive
    var companyID: Int
    @State private var detail: EquipmentTarget? = nil
    @State private var summary: EquipmentSummary? = nil
    @State private var selling: SpareSale? = nil
    @State private var showsExtras = false

    private struct SpareSale: Identifiable {
        var ref: AssetRef
        var id: Int { ref.id }
    }

    var body: some View {
        Group {
            if let s = summary {
                MBScroll {
                    if !s.relevant {
                        MBEmptyState(drawing: .emptyEquipment, title: "This trade runs without machines.")
                            .frame(maxWidth: .infinity, minHeight: 360)
                            .padding(.top, MB.Space.xxl)
                            .accessibilityIdentifier("empty-equipment")
                    } else {
                        header(s)
                        let lead: EquipmentSummary.Item? = leading(s)
                        if s.onlyMissing { needed(s) }
                        if let lead { hero(lead, s) }
                        if !s.onlyMissing { needed(s) }
                        if s.machines { units(title: s.vehicles ? "Machines" : "", items: s.machineItems.filter { $0.id != lead?.id }, plans: s.machinePlans, total: s.machineItems.count, s) }
                        if s.vehicles { units(title: "Vehicles", items: s.vehicleItems.filter { $0.id != lead?.id }, plans: [], total: s.vehicleItems.count, s) }
                        extras(s)
                        spareSection(s)
                        if s.software { software(s) }
                        if !s.running.isEmpty { runningCosts(s) }
                    }
                }
            } else {
                MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
                    .accessibilityIdentifier("empty-companyGone")
            }
        }
        .onChange(of: tabActive ? store.revision : -1, initial: true) { _, _ in if tabActive { refresh() } }
        .mbSheet(item: $selling, title: { (_: SpareSale) -> String in "Put it up for sale" }, detent: .page) { (item: SpareSale) in
            TradeListingEditor(target: .machine(item.ref), listed: {})
        }
        .navigationDestination(item: $detail) { (t: EquipmentTarget) in
            EquipmentDetailScreen(companyID: companyID, target: t)
                .modifier(CompanyColours(companyID: companyID))
        }
        .mbScreen(title: "Equipment", subtitle: summary?.companyName ?? "")
    }

    private func refresh() {
        guard let e = store.engine, let co = e.state.company(companyID) else { summary = nil; return }
        summary = EquipmentSummary.make(e, co)
    }

    private func header(_ s: EquipmentSummary) -> some View {
        Text(EquipmentSummary.headline(s.attention, missing: s.missing.count)).mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func needed(_ s: EquipmentSummary) -> some View {
        shortList("Missing but needed", s.missing.filter { $0.essential }, s)
    }

    @ViewBuilder private func extras(_ s: EquipmentSummary) -> some View {
        let rows: [EquipmentSummary.Missing] = s.missing.filter { !$0.essential }
        if !rows.isEmpty {
            if showsExtras {
                shortList("Optional extras", rows, s)
            } else {
                Button { MBHaptics.play(.tick); showsExtras = true } label: {
                    MBRow(title: "Optional extras", chevron: true, leading: { MBIconView(.plus, size: MB.Icon.m, color: MB.brass) }, trailing: {
                        Text("\(rows.count)").mbText(.rowFigure, color: MB.inkSoft)
                    })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("equipment-extras")
            }
        }
    }

    @ViewBuilder private func shortList(_ title: String, _ rows: [EquipmentSummary.Missing], _ s: EquipmentSummary) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack {
                    Text(title).mbText(.cardTitle, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Text("Buy it in the Marketplace").mbText(.caption, color: MB.inkSoft)
                }
                MBRowStack {
                    ForEach(rows) { (x: EquipmentSummary.Missing) in
                        Button {
                            MBHaptics.play(.tick)
                            store.openMachineMarket(companyID: companyID, equipmentID: x.equipmentID)
                        } label: {
                            MBRow(title: x.name, subtitle: x.detail, chevron: true, leading: {
                                MBArt(TradeArt.equipment(x.equipmentID, tradeID: s.tradeID)).clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
                            }, trailing: {
                                Text(x.price).mbText(.rowFigure, color: MB.ink)
                            })
                        }
                        .buttonStyle(MBRowButtonStyle())
                        .accessibilityIdentifier("equipment-missing-\(x.equipmentID)")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func leading(_ s: EquipmentSummary) -> EquipmentSummary.Item? {
        let all: [EquipmentSummary.Item] = s.machineItems + s.vehicleItems
        return all.first(where: { (i: EquipmentSummary.Item) -> Bool in i.needsCare }) ?? all.first
    }

    private func word(_ i: EquipmentSummary.Item) -> String {
        if i.down > 0 { return "In repair, back in " + Figures.counted(i.down, "day", "days") }
        if i.seen < 0.48 { return "Needs service" }
        return "Runs well"
    }

    private func hero(_ i: EquipmentSummary.Item, _ s: EquipmentSummary) -> some View {
        Button {
            MBHaptics.play(.tick)
            detail = i.target
        } label: {
            EquipmentPicture(art: TradeArt.equipment(i.equipmentID, tradeID: s.tradeID), title: i.name, line: word(i) + ", " + Figures.percent(i.seen, decimals: 0))
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(identifier(i))
    }

    @ViewBuilder private func units(title: String, items: [EquipmentSummary.Item], plans: [EquipmentSummary.Plan], total: Int, _ s: EquipmentSummary) -> some View {
        if !items.isEmpty || !plans.isEmpty || total == 0 {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if !title.isEmpty { Text(title).mbText(.caption, color: MB.inkSoft).accessibilityAddTraits(.isHeader) }
                if total == 0 && plans.isEmpty {
                    Text("None owned").mbText(.caption, color: MB.inkSoft)
                }
                LazyVStack(spacing: 0) {
                    ForEach(items) { (i: EquipmentSummary.Item) in
                        Button {
                            MBHaptics.play(.tick)
                            detail = i.target
                        } label: {
                            MBRow(title: i.name, subtitle: word(i), leading: {
                                MBArt(TradeArt.equipment(i.equipmentID, tradeID: s.tradeID)).clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
                            }, trailing: {
                                Text(Figures.percent(i.seen, decimals: 0)).mbText(.rowFigure, color: i.needsCare ? MB.caution : MB.ink)
                            })
                        }
                        .buttonStyle(MBRowButtonStyle())
                        .accessibilityIdentifier(identifier(i))
                        if i.id != items.last?.id { MBHairline() }
                    }
                }
                if !plans.isEmpty { planRows(plans, s) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func identifier(_ i: EquipmentSummary.Item) -> String {
        switch i.target {
        case .machine(let e, let u): return "equipment-unit-\(e)-\(u)"
        case .vehicle(_, let v): return "equipment-vehicle-\(v)"
        case .plan(let e): return "equipment-plan-\(e)"
        }
    }

    @ViewBuilder private func spareSection(_ s: EquipmentSummary) -> some View {
        if !s.spare.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Spare equipment").mbText(.cardTitle, color: MB.ink)
                MBRowStack {
                    ForEach(s.spare) { (x: EquipmentSummary.Spare) in
                        MBRow(title: x.name, subtitle: x.detail, trailing: {
                            Button("Sell") { selling = SpareSale(ref: x.ref) }
                                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                                .disabled(!x.canSell)
                                .accessibilityIdentifier("equipment-spare-sell-\(x.id)")
                        })
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("equipment-spare")
        }
    }

    private func software(_ s: EquipmentSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack {
                Text("Software").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text("Priced by users: \(s.users)").mbText(.caption, color: MB.inkSoft)
            }
            if s.softwarePlans.isEmpty {
                Text("None owned").mbText(.caption, color: MB.inkSoft)
            } else {
                planRows(s.softwarePlans, s)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func planRows(_ plans: [EquipmentSummary.Plan], _ s: EquipmentSummary) -> some View {
        MBRowStack {
            ForEach(plans) { (p: EquipmentSummary.Plan) in
                Button {
                    MBHaptics.play(.tick)
                    if p.state == .closed && p.status == "Not owned" {
                        store.openMachineMarket(companyID: companyID, equipmentID: p.equipmentID)
                    } else {
                        detail = .plan(equipmentID: p.equipmentID)
                    }
                } label: {
                    MBRow(title: p.name, subtitle: p.detail.isEmpty ? nil : p.detail, chevron: true, leading: {
                        MBArt(TradeArt.equipment(p.equipmentID, tradeID: s.tradeID)).clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
                    }, trailing: {
                        MBStatusPill(text: p.status, state: p.state)
                    })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier(p.status == "Not owned" ? "equipment-software-\(p.equipmentID)" : "equipment-plan-\(p.equipmentID)")
            }
        }
    }

    private func runningCosts(_ s: EquipmentSummary) -> some View {
        MBRow(title: "Running costs", subtitle: s.runningPeriod, trailing: {
            Text(s.running).mbText(.rowFigure, color: MB.ink)
        })
    }
}

struct EquipmentPicture: View {
    var art: MBArtKey
    var title: String = ""
    var line: String = ""
    var height: CGFloat = 190

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay { MBArt(art, contentMode: .fill).accessibilityHidden(true) }
            .overlay(alignment: .bottomLeading) {
                if !title.isEmpty {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(title).mbText(.name, color: MB.ink)
                        Text(line).mbText(.caption, color: MB.ink)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(MB.Space.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [MB.pictureShade.opacity(0), MB.pictureShade], startPoint: .top, endPoint: .bottom))
                    .mbOverPicture()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            .accessibilityElement(children: .combine)
    }
}
