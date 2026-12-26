import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum EquipmentTarget: Identifiable, Hashable {
    case machine(equipmentID: String, unitID: Int)
    case vehicle(equipmentID: String, vehicleID: Int)
    case plan(equipmentID: String)

    var id: String {
        switch self {
        case .machine(let e, let u): return "m\(e)\(u)"
        case .vehicle(let e, let v): return "v\(e)\(v)"
        case .plan(let e): return "p\(e)"
        }
    }

    var equipmentID: String {
        switch self {
        case .machine(let e, _): return e
        case .vehicle(let e, _): return e
        case .plan(let e): return e
        }
    }
}

struct EquipmentDetailSummary {
    struct Line: Identifiable {
        var label: String
        var value: String
        var id: String { label }
    }

    var companyName: String
    var tradeID: String
    var currency: Currency
    var name: String
    var kind: String
    var value: Double
    var condition: Double?
    var status: String
    var state: MBStatusPill.State
    var lines: [Line]
    var inRepairDays: Int = 0
    var leased: Bool = false
    var canService: Bool = false
    var serviceCost: Double = 0
    var count: Int = 1
    var hasLicence: Bool = false
    var outdated: Bool = false
    var leasedUnits: Int = 0
    var leaseMonthly: Double = 0
    var perk: Bool = false
    var garageID: Int? = nil
    var saleProblem: String? = nil
    var risk: Double? = nil
    var servicedRisk: Double? = nil
    var weekly: Double = 0
    var servicedWeekly: Double = 0
    var servicedCondition: Double = 0
    var weeksToCare: Int = 0
    var newPrice: Double = 0
    var newWeekly: Double = 0
    var managerName: String? = nil
    var managerOrders: Bool = false

    var choosable: Bool { canService && inRepairDays == 0 }

    static func span(weeks: Int) -> String {
        if weeks <= 0 { return "Due for another service now" }
        if weeks >= 104 { return "Next service in about \(weeks / 52) years" }
        return "Next service in about \(weeks) " + (weeks == 1 ? "week" : "weeks")
    }

    static func make(_ e: GameEngine, _ co: Company, _ target: EquipmentTarget) -> EquipmentDetailSummary? {
        let cid: Int = co.id
        let cur: Currency = e.currency(for: co)
        guard let o = e.ownedEquipment(companyID: cid).first(where: { (x: EquipmentMarket.Owned) -> Bool in x.equipmentID == target.equipmentID }) else { return nil }
        let need: EquipmentMarket.Need? = e.equipmentNeeds(companyID: cid).first(where: { (n: EquipmentMarket.Need) -> Bool in n.equipmentID == target.equipmentID })
        let life: Double = need?.lifeYears ?? 0
        let manager: String? = co.managerID.flatMap { e.state.people[$0]?.name }
        var use: String = ""
        if let s = e.tradeInfo(companyID: cid)?.allEquipment.first(where: { $0.id == target.equipmentID }) {
            var parts: [String] = []
            if s.isRequired { parts.append("Needed to trade") }
            if s.limitsCapacity { parts.append("Sets capacity") }
            if s.affectsQuality { parts.append("Lifts quality") }
            use = parts.joined(separator: " \u{00B7} ")
        }
        var lines: [Line] = []
        switch target {
        case .machine(let eq, let uid):
            guard let u = o.units.first(where: { (x: EquipmentMarket.UnitRow) -> Bool in x.id == uid }) else { return nil }
            if u.year > 0 { lines.append(Line(label: "Built", value: "\(u.year)")) }
            if life > 0 { lines.append(Line(label: "Expected life", value: "about \(Int(saturating: life.rounded())) years")) }
            lines.append(Line(label: "Wear", value: u.daysInRepair > 0 ? "In repair \(Figures.counted(u.daysInRepair, "day", "days"))" : u.wear))
            if o.serviceCost > 0 && o.subscription == nil && o.licence == nil { lines.append(Line(label: "Service", value: cur.compact(o.serviceCost) + " each time")) }
            lines.append(Line(label: "Warranty", value: u.warranty))
            if u.boughtUsed { lines.append(Line(label: "Bought", value: "Used")) }
            if !use.isEmpty { lines.append(Line(label: "Used for", value: use)) }
            let down: Int = u.daysInRepair
            let serviceable: Bool = down == 0 && o.subscription == nil && o.licence == nil && u.seenCondition < 1
            let afterService: Double? = serviceable ? EquipmentMarket.breakChance(u.servicedBreakChance) : nil
            return EquipmentDetailSummary(companyName: co.name, tradeID: co.type, currency: cur, name: u.name.isEmpty ? o.name : u.name, kind: o.kind, value: o.bookValue / max(1, o.count),
                                          condition: u.seenCondition, status: down > 0 ? "In repair" : u.seenCondition < 0.48 ? "Needs service" : "Good",
                                          state: down > 0 ? .bad : u.seenCondition < 0.48 ? .tight : .ok, lines: lines, inRepairDays: down,
                                          canService: o.subscription == nil && o.licence == nil && o.count > 0, serviceCost: o.serviceCost, count: Int(o.count),
                                          saleProblem: down == 0 ? e.unitSaleProblem(companyID: cid, equipmentID: eq, unitID: uid) : "In repair",
                                          risk: down > 0 ? nil : EquipmentMarket.breakChance(u.weeklyBreakChance),
                                          servicedRisk: afterService,
                                          weekly: u.weeklyBreakChance, servicedWeekly: u.servicedBreakChance,
                                          servicedCondition: u.servicedCondition, weeksToCare: u.weeksToCare,
                                          newPrice: need?.newPrice ?? 0, newWeekly: EquipmentMarket.newBreakChance,
                                          managerName: manager, managerOrders: e.managerOrdersServices(companyID: cid))
        case .vehicle(_, let vid):
            guard let v = o.vehicles.first(where: { (x: EquipmentMarket.VehicleRow) -> Bool in x.id == vid }) else { return nil }
            let perk: Bool = o.equipmentID == CompanyCarPerk.equipmentID
            if !v.driver.isEmpty { lines.append(Line(label: "Driver", value: v.driver)) }
            if v.kilometres > 0 { lines.append(Line(label: "Distance", value: "\(v.kilometres.whole) km")) }
            if life > 0 { lines.append(Line(label: "Expected life", value: "about \(Int(saturating: life.rounded())) years")) }
            lines.append(Line(label: "Wear", value: v.daysInRepair > 0 ? "In repair \(Figures.counted(v.daysInRepair, "day", "days"))" : v.wear))
            lines.append(Line(label: "Ownership", value: v.mode == "fin" ? "Financed" : v.mode == "lease" ? "Leased" : "Owned"))
            if v.mode == "lease" || perk { lines.append(Line(label: "Lease", value: cur.compact(v.monthlyLease) + " a month")) }
            if v.fuelPerWeek > 0 { lines.append(Line(label: "Fuel", value: cur.compact(v.fuelPerWeek) + " a week")) }
            lines.append(Line(label: "Warranty", value: v.warranty))
            if !use.isEmpty { lines.append(Line(label: "Used for", value: use)) }
            return EquipmentDetailSummary(companyName: co.name, tradeID: co.type, currency: cur, name: v.name, kind: "veh", value: v.bookValue, condition: v.seenCondition,
                                          status: v.daysInRepair > 0 ? "In repair" : v.seenCondition < 0.48 ? "Needs service" : "Good",
                                          state: v.daysInRepair > 0 ? .bad : v.seenCondition < 0.48 ? .tight : .ok, lines: lines, inRepairDays: v.daysInRepair,
                                          leased: v.mode == "lease", perk: perk, garageID: e.carRepairGarages(for: cid).first,
                                          saleProblem: v.daysInRepair == 0 && v.mode != "lease" ? e.vehicleSaleProblem(companyID: cid, vehicleID: vid) : "Unavailable",
                                          risk: v.daysInRepair > 0 ? nil : EquipmentMarket.breakChance(v.weeklyBreakChance), weekly: v.weeklyBreakChance)
        case .plan:
            var status: String = "Leased"
            var state: MBStatusPill.State = .closed
            if let s = o.subscription {
                lines.append(Line(label: "Plan", value: s))
                lines.append(Line(label: "Running cost", value: cur.compact(o.subscriptionMonthly) + " a month"))
                status = "Active"; state = .ok
            } else if let l = o.licence {
                lines.append(Line(label: "Licence", value: l))
                lines.append(Line(label: "Version", value: o.outdated ? "Outdated" : "Current"))
                status = o.outdated ? "Outdated" : "Current"; state = o.outdated ? .tight : .ok
            }
            if o.leasedCount > 0 {
                lines.append(Line(label: "On lease", value: "\(Int(o.leasedCount))"))
                lines.append(Line(label: "Lease cost", value: cur.compact(o.leaseMonthly) + " a month"))
            }
            if life > 0 { lines.append(Line(label: "Expected life", value: "about \(Int(saturating: life.rounded())) years")) }
            if !use.isEmpty { lines.append(Line(label: "Used for", value: use)) }
            return EquipmentDetailSummary(companyName: co.name, tradeID: co.type, currency: cur, name: o.name, kind: o.kind, value: o.bookValue, condition: nil, status: status, state: state,
                                          lines: lines, hasLicence: o.licence != nil, outdated: o.outdated,
                                          leasedUnits: Int(o.leasedCount), leaseMonthly: o.leaseMonthly)
        }
    }
}

struct EquipmentDetailScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var target: EquipmentTarget

    @State private var pending: PendingAction? = nil
    @State private var summary: EquipmentDetailSummary? = nil
    @State private var gone = false
    @State private var leaving = false
    @State private var serviced = false
    @State private var choice: Choice = .service
    @State private var result: (condition: Double, weeks: Int) = (1, 0)
    @State private var sold = false
    @State private var repairOpen = false
    @State private var weeks = Double(EquipmentMarket.riskWeeks)

    private enum Choice: CaseIterable {
        case service, replace, wait

        var title: String {
            switch self {
            case .service: return "Service"
            case .replace: return "Replace"
            case .wait: return "Wait"
            }
        }
    }

    private struct Act: Identifiable {
        var id: String
        var title: String
        var run: () -> Void
    }

    var body: some View {
        Group {
            if let f = summary {
                content(f)
            } else if gone {
                MBEmptyState.nothingFound(title: "This item is gone")
                    .onAppear { dismiss() }
            } else {
                Color.clear
            }
        }
        .onChange(of: store.revision, initial: true) { _, _ in refresh() }
        .mbConfirm($pending)
        .accessibilityIdentifier("equipment-detail")
        .mbScreen(title: "Equipment", subtitle: summary?.companyName ?? "")
    }

    private func refresh() {
        if let e = store.engine, let co = e.state.company(companyID), let f = EquipmentDetailSummary.make(e, co, target) {
            summary = f
        } else if !leaving {
            gone = true
        }
    }

    private func tone(_ c: Double) -> MBRingGauge.Tone { serviced ? .gain : c < 0.25 ? .loss : c < 0.48 ? .caution : .brass }

    private var after: some View {
        VStack(spacing: MB.Space.l) {
            MBRingGauge(value: result.condition, label: "Condition", tone: .gain, size: .s64, centre: Figures.percent(result.condition, decimals: 0))
            Text(result.condition >= 0.95 ? "Good as new" : "Serviced").mbText(.pageTitle).accessibilityAddTraits(.isHeader)
            Text(summary?.name ?? "").mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center)
            Text(EquipmentDetailSummary.span(weeks: result.weeks)).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
                .accessibilityIdentifier("equipment-next-service")
            if let f = summary { managerSwitch(f) }
            Button("Done") { dismiss() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("equipment-done")
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.vertical, MB.Space.xxl)
    }

    @ViewBuilder private func managerSwitch(_ f: EquipmentDetailSummary) -> some View {
        if let name = f.managerName, f.canService {
            let cid: Int = companyID
            let first: String = name.split(separator: " ").first.map(String.init) ?? name
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Let \(first) order services").mbText(.name)
                    Text("Within the weekly budget, listed under what \(first) did").mbText(.caption, color: MB.inkSoft)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: Binding(get: { f.managerOrders }, set: { (on: Bool) in store.act { $0.setManagerOrdersServices(companyID: cid, on: on) } }),
                         label: "Let \(first) order services")
                    .accessibilityIdentifier("equipment-manager-orders")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func content(_ f: EquipmentDetailSummary) -> some View {
        MBScroll {
            if serviced {
                after
            } else {
                detailBody(f)
            }
        }
        .mbSheet(isPresented: $repairOpen, title: "Repair", detent: .page) { repairSheet(f) }
    }

    @ViewBuilder private func detailBody(_ f: EquipmentDetailSummary) -> some View {
            hero(f)
            if f.risk != nil { risk(f) }
            MBRowStack {
                ForEach(f.lines) { (l: EquipmentDetailSummary.Line) in
                    MBRow(title: l.label, trailing: { Text(l.value).mbText(.body, color: MB.ink).multilineTextAlignment(.trailing) })
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            actions(f)
            managerSwitch(f)
    }

    private func hero(_ f: EquipmentDetailSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            EquipmentPicture(art: TradeArt.equipment(target.equipmentID, tradeID: f.tradeID))
                .overlay {
                    if sold { MBSeal(text: "Sold", cue: nil).transition(.scale(scale: 1.6).combined(with: .opacity)) }
                }
            Text(f.name).mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            MBStatusPill(text: f.status, state: f.state)
            HStack(alignment: .bottom, spacing: MB.Space.m) {
                MBHeroFigure(label: "Value now", amount: f.value, currency: f.currency)
                if let c = f.condition {
                    MBRingGauge(value: c, label: "Condition", tone: tone(c), size: .s64, centre: "\(Figures.percent(c, decimals: 0))")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func weekly(_ f: EquipmentDetailSummary) -> Double {
        guard f.choosable else { return f.weekly }
        switch choice {
        case .service: return f.servicedWeekly
        case .replace: return f.newWeekly
        case .wait: return f.weekly
        }
    }

    private func risk(_ f: EquipmentDetailSummary) -> some View {
        let n: Int = Int(saturating: weeks)
        let now: Double = EquipmentMarket.breakChance(weekly(f), over: n)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(n == 1 ? "In 1 week" : "In \(n) weeks").mbText(.cardTitle)
                Text("\(Figures.percent(now, decimals: 0)) chance it breaks")
                    .mbText(.body, color: now >= 0.05 ? MB.caution : MB.ink)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("equipment-risk")
            BreakRiskLine(lines: riskLines(f), chosen: f.choosable ? choice.title : Choice.wait.title, week: n)
            MBSlider(value: $weeks, range: 1...26, step: 1, label: "Weeks ahead")
                .accessibilityIdentifier("equipment-weeks")
            if f.choosable { choices(f, over: n) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func riskLines(_ f: EquipmentDetailSummary) -> [BreakRiskLine.Line] {
        let waiting = BreakRiskLine.Line(id: Choice.wait.title, weekly: f.weekly)
        guard f.choosable else { return [waiting] }
        return [BreakRiskLine.Line(id: Choice.service.title, weekly: f.servicedWeekly), BreakRiskLine.Line(id: Choice.replace.title, weekly: f.newWeekly), waiting]
    }

    private func choices(_ f: EquipmentDetailSummary, over n: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.s) { ForEach(Choice.allCases, id: \.self) { (c: Choice) in card(c, f, over: n).frame(minWidth: MB.Space.xxl * 2) } }
            VStack(spacing: MB.Space.s) { ForEach(Choice.allCases, id: \.self) { (c: Choice) in card(c, f, over: n) } }
        }
        .padding(.top, MB.Space.s)
    }

    private func card(_ c: Choice, _ f: EquipmentDetailSummary, over n: Int) -> some View {
        let cost: String
        let chance: Double
        let outcome: String
        let condition: Double = f.condition ?? 1
        switch c {
        case .service:
            cost = f.currency.compact(f.serviceCost)
            chance = EquipmentMarket.breakChance(f.servicedWeekly, over: n)
            outcome = "Up to " + Figures.percent(f.servicedCondition, decimals: 0)
        case .replace:
            cost = f.newPrice > 0 ? "from " + f.currency.compact(f.newPrice) : "Market"
            chance = EquipmentMarket.breakChance(f.newWeekly, over: n)
            outcome = "Brand new"
        case .wait:
            cost = f.currency.compact(0)
            chance = EquipmentMarket.breakChance(f.weekly, over: n)
            outcome = "Stays " + Figures.percent(condition, decimals: 0)
        }
        let on: Bool = choice == c
        return Button {
            MBHaptics.play(.select)
            withAnimation(MBMotion.fade) { choice = c }
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(c.title).mbText(.name)
                Text(cost).mbText(.rowFigure)
                Text("\(Figures.percent(chance, decimals: 0)) risk").mbText(.caption, color: MB.inkSoft)
                Text(outcome).mbText(.caption, color: MB.inkSoft)
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
            .overlay { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(on ? MB.ink : Color.clear, lineWidth: 2) }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("equipment-choice-\(c.title.lowercased())")
    }

    private func repairSheet(_ f: EquipmentDetailSummary) -> some View {
        let e: GameEngine? = store.engine
        return MBRowStack {
            ForEach(CarRepairJobs.kinds) { (k: RepairKind) in
                if let e, let gid = f.garageID, let q = e.carRepairQuote(garageID: gid, kind: k.id) {
                    Button {
                        repairOpen = false
                        askGarage(gid, k, f)
                    } label: {
                        MBRow(title: k.name, subtitle: q.garageName + " \u{00B7} about \(q.weeks) " + (q.weeks == 1 ? "week" : "weeks"), chevron: true, trailing: {
                            Text(f.currency.compact(q.price)).mbText(.rowFigure, color: MB.ink)
                        })
                    }
                    .buttonStyle(MBRowButtonStyle())
                }
            }
        }
    }

    @ViewBuilder private func actions(_ f: EquipmentDetailSummary) -> some View {
        let set = actionSet(f)
        VStack(spacing: MB.Space.s) {
            if let p = set.primary {
                Button(p.title) { p.run() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier(p.id)
            }
            if !set.secondary.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)], spacing: MB.Space.gutter) {
                    ForEach(set.secondary) { (a: Act) in
                        Button(a.title) { a.run() }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier(a.id)
                    }
                }
            }
            ForEach(set.quiet) { (a: Act) in
                Button(a.title) { a.run() }
                    .buttonStyle(MBQuietButtonStyle(role: .cancel))
                    .accessibilityIdentifier(a.id)
            }
        }
    }

    private func actionSet(_ f: EquipmentDetailSummary) -> (primary: Act?, secondary: [Act], quiet: [Act]) {
        let cur: Currency = f.currency
        let replace = Act(id: "equipment-replace", title: "Replace in the Marketplace") { store.openMachineMarket(companyID: companyID, equipmentID: target.equipmentID) }
        let market = Act(id: "equipment-to-marketplace", title: "Sell on Marketplace") { askMarket(f) }
        switch target {
        case .machine(let eq, let uid):
            let serviceAct = Act(id: "equipment-service", title: "Book the service for \(cur.compact(f.serviceCost))") { service(eq, f, cur) }
            var quiet: [Act] = [Act(id: "equipment-sell", title: "List for sale") { askSellUnit(eq, uid, f) }]
            quiet.append(Act(id: "equipment-out-of-use", title: "Take out of use") { takeOutOfUse(f) })
            if f.count > 1 { quiet.append(Act(id: "equipment-sell-all", title: "Sell all \(f.count)") { askSellAll(eq, f) }) }
            let primary: Act
            switch f.choosable ? choice : .replace {
            case .service: primary = serviceAct
            case .replace: primary = replace
            case .wait: primary = Act(id: "equipment-wait", title: "Leave it for now") { dismiss() }
            }
            return (primary: primary, secondary: f.saleProblem == nil ? [market] : [], quiet: quiet)
        case .vehicle(_, let vid):
            if f.perk { return (primary: nil, secondary: [], quiet: []) }
            var secondary: [Act] = []
            if f.garageID != nil, (f.condition ?? 1) < 0.8, f.inRepairDays == 0 { secondary.append(Act(id: "equipment-repair", title: "Repair") { repairOpen = true }) }
            if f.saleProblem == nil { secondary.append(market) }
            var quiet: [Act] = f.inRepairDays == 0 || f.leased ? [Act(id: "equipment-sell", title: f.leased ? "Return" : "List for sale") { askSellVehicle(vid, f) }] : []
            if !f.leased { quiet.append(Act(id: "equipment-out-of-use", title: "Take out of use") { takeOutOfUse(f) }) }
            return (primary: replace, secondary: secondary, quiet: quiet)
        case .plan(let eq):
            var quiet: [Act] = []
            let primary: Act
            if f.hasLicence {
                primary = Act(id: "equipment-update", title: f.outdated ? "Update in the Marketplace" : "Buy more in the Marketplace") { store.openMachineMarket(companyID: companyID, equipmentID: eq) }
            } else {
                primary = Act(id: "equipment-replace", title: "Buy more in the Marketplace") { store.openMachineMarket(companyID: companyID, equipmentID: eq) }
            }
            if f.leasedUnits > 0 { quiet.append(Act(id: "equipment-end-lease", title: "End the lease") { askEndLease(eq, f) }) }
            return (primary: primary, secondary: [], quiet: quiet)
        }
    }

    private func artIcon() -> String { "art:" + ArtAsset.equipment(target.equipmentID, trade: summary?.tradeID ?? "") }

    private func short(of cost: Double, _ cur: Currency) {
        let cash: Double = store.engine?.state.cash ?? 0
        let need: Double = max(0, cost - cash)
        pending = PendingAction(title: "Not enough cash", message: "You need about " + cur.compact(need) + " more. A loan can cover it.", button: "Get a loan",
                                alwaysAsk: true, icon: "banknote") {
            store.openBank(tab: .loans, applyLoan: need > 0 ? (need / 100).rounded(.up) * 100 : nil)
        }
    }

    private func service(_ equipmentID: String, _ f: EquipmentDetailSummary, _ cur: Currency) {
        let cid: Int = companyID
        let cost: Double = f.serviceCost
        result = (f.servicedCondition, f.weeksToCare)
        switch store.act({ $0.serviceEquipment(companyID: cid, equipmentID: equipmentID) }) {
        case .ok?: sweep()
        default: short(of: cost, cur)
        }
    }

    private func sweep() {
        withAnimation(MBMotion.gauge) { serviced = true }
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            MBHaptics.play(.stamp)
            MBSound.play(.stamp)
            AccessibilityNotification.Announcement("Serviced").post()
        }
    }

    private func finishSale(_ result: MarketActionResult?) {
        switch result {
        case .done?:
            withAnimation(MBMotion.reward) { sold = true }
            store.show("Listed on the Marketplace.", tone: "good")
            pop(after: 900)
        case .refused(let why)?:
            leaving = false
            store.show(why, tone: "warn")
        case nil:
            leaving = false
            store.show("Not listed.", tone: "warn")
        }
    }

    private func pop(after ms: Int) {
        Task {
            try? await Task.sleep(for: .milliseconds(ms))
            MBHaptics.play(.close)
            dismiss()
        }
    }

    private func askSellUnit(_ eq: String, _ uid: Int, _ f: EquipmentDetailSummary) {
        let cid: Int = companyID
        pending = PendingAction(title: "Sell this \(f.name.lowercased())?", message: "It goes on the Marketplace at the going price for its age. The money arrives when someone buys it.", button: "Sell", destructive: true, tone: .danger, icon: artIcon()) {
            leaving = true
            finishSale(store.act { $0.sellEquipmentUnit(companyID: cid, equipmentID: eq, unitID: uid) })
        }
    }

    private func takeOutOfUse(_ f: EquipmentDetailSummary) {
        let t: EquipmentTarget = target
        let cid: Int = companyID
        let result: MarketActionResult? = store.act { (g: inout GameEngine) -> MarketActionResult in
            switch t {
            case .machine(let eq, let uid): return g.takeEquipmentUnitOutOfUse(companyID: cid, equipmentID: eq, unitID: uid)
            case .vehicle(_, let vid): return g.takeVehicleOutOfUse(companyID: cid, vehicleID: vid)
            case .plan: return .refused("This cannot be taken out of use.")
            }
        }
        switch result {
        case .done?:
            MBHaptics.play(.outcomeGood)
            store.show("\(f.name) is spare now. Find it under Spare equipment.", tone: "n")
            leaving = true
            dismiss()
        case .refused(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        case nil:
            break
        }
    }

    private func askSellAll(_ eq: String, _ f: EquipmentDetailSummary) {
        let cid: Int = companyID
        pending = PendingAction(title: "Sell all \(f.name.lowercased())?", message: "They all go on the Marketplace at the going price. Capacity may collapse.", button: "Sell all", destructive: true, tone: .danger, icon: artIcon()) {
            leaving = true
            finishSale(store.act { $0.sellAllEquipment(companyID: cid, equipmentID: eq) })
        }
    }

    private func askSellVehicle(_ vid: Int, _ f: EquipmentDetailSummary) {
        let cid: Int = companyID
        let leased: Bool = f.leased
        pending = PendingAction(title: leased ? "Return \(f.name)?" : "Sell \(f.name)?", message: "It goes on the Marketplace at the going price for its age.",
                                button: leased ? "Return" : "Sell", destructive: true, tone: .danger, icon: artIcon()) {
            leaving = true
            finishSale(store.act { $0.sellVehicle(companyID: cid, vehicleID: vid) })
        }
    }

    private func askEndLease(_ eq: String, _ f: EquipmentDetailSummary) {
        let cid: Int = companyID
        let units: Int = f.leasedUnits
        let msg: String = "The \(units) leased \(units == 1 ? "unit goes" : "units go") back at once and the capacity they gave is lost until you replace \(units == 1 ? "it" : "them"). The \(f.currency.compact(f.leaseMonthly)) a month stops."
        pending = PendingAction(title: "End the lease of \(f.name.lowercased())?", message: msg, button: "End the lease", destructive: true, tone: .danger, icon: artIcon()) {
            leaving = true
            if store.act({ $0.endEquipmentLease(companyID: cid, equipmentID: eq) }) == true {
                MBHaptics.play(.outcomeGood)
                store.show("Lease of \(f.name.lowercased()) ended.", tone: "n")
                dismiss()
            } else {
                leaving = false
                MBHaptics.play(.refuse)
                store.show("There is no lease of \(f.name.lowercased()) to end.", tone: "warn")
            }
        }
    }

    private func askMarket(_ f: EquipmentDetailSummary) {
        pending = PendingAction(title: "Sell on Marketplace", message: "\(f.name) leaves the company at its worth and goes to your inventory, where you can list it, repair it first, or sell it through a dealership.",
                                button: "List it", destructive: true, alwaysAsk: true, tone: .danger, icon: artIcon()) { moveToInventory(f.name) }
    }

    private func askGarage(_ garageID: Int, _ kind: RepairKind, _ f: EquipmentDetailSummary) {
        guard let e = store.engine, let q = e.carRepairQuote(garageID: garageID, kind: kind.id) else {
            store.show("The garage has no room for this job now.", tone: "warn"); return
        }
        let cid: Int = companyID
        let cur: Currency = f.currency
        let vehicle: String = f.name
        let weeks: String = "\(q.weeks) " + (q.weeks == 1 ? "week" : "weeks")
        let msg: String = q.garageName + " charges " + cur.compact(q.price) + " for " + kind.name.lowercased() + ", back in about " + weeks + "."
        pending = PendingAction(title: "Repair " + vehicle + "?", message: msg, button: "Order", amount: q.total, currency: cur, tone: .info, icon: "wrench.and.screwdriver") {
            let r: RepairResult? = store.act { (g: inout GameEngine) -> RepairResult in g.orderCarRepair(garageID: garageID, dealerID: cid, kind: kind.id, ref: vehicle) }
            switch r {
            case .ordered(let o)?: store.show("Ordered for " + cur.compact(o.price) + ", back in \(o.weeks) " + (o.weeks == 1 ? "week" : "weeks") + ".", tone: "good")
            case .refused(let why)?: store.show(why, tone: "warn")
            case nil: break
            }
        }
    }

    private func moveToInventory(_ name: String) {
        let t: EquipmentTarget = target
        let cid: Int = companyID
        leaving = true
        let r: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in
            switch t {
            case .machine(let eq, let uid): return g.moveUnitToInventory(companyID: cid, equipmentID: eq, unitID: uid, name: name)
            case .vehicle(_, let vid): return g.moveVehicleToInventory(companyID: cid, vehicleID: vid)
            case .plan: return SettingResult.refused("This cannot be listed.")
            }
        }
        if let why = r?.reason {
            leaving = false
            MBHaptics.play(.refuse); store.show(why, tone: "warn")
        } else {
            MBHaptics.play(.outcomeGood)
            dismiss()
            Task { @MainActor in
                await MBMotion.sleep(0.6)
                store.openApp(.marketplace)
            }
        }
    }
}
