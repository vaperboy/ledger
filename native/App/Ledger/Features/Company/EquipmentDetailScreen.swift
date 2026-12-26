import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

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
    @State private var menuOpen = false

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
        .mbScreen(title: summary?.name ?? "Equipment", subtitle: summary?.companyName ?? "")
    }

    private func refresh() {
        if let e = store.engine, let co = e.state.company(companyID), let f = EquipmentDetailSummary.make(e, co, target) {
            summary = f
        } else if !leaving {
            gone = true
        }
    }


    private var after: some View {
        VStack(spacing: MB.Space.l) {
            MBRingGauge(value: result.condition, label: "Condition", tone: .gain, size: .s64, centre: Figures.percent(result.condition, decimals: 0))
            Text(result.condition >= 0.95 ? "Good as new" : "Serviced").mbText(.pageTitle).accessibilityAddTraits(.isHeader)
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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !serviced, let p = actionSet(f).primary { pinned(p) }
        }
        .overlay {
            if sold { MBSeal(text: "Sold", cue: nil).transition(.scale(scale: 1.6).combined(with: .opacity)) }
        }
        .mbSheet(isPresented: $repairOpen, title: "Repair", detent: .page) { repairSheet(f) }
        .mbSheet(isPresented: $menuOpen, title: f.name, detent: .page) { menuSheet(f) }
    }

    @ViewBuilder private func detailBody(_ f: EquipmentDetailSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if f.risk != nil {
                risk(f)
            } else if f.condition != nil {
                MBStatusPill(text: f.status, state: f.state)
            }
            if !f.choosable { facts(f.lines) }
            if hasMenu(f) {
                Button { MBHaptics.play(.tick); menuOpen = true } label: {
                    MBRow(title: "Sell, take out of use and details", chevron: true, leading: { MBIconView(.settings, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("equipment-menu")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func facts(_ lines: [EquipmentDetailSummary.Line]) -> some View {
        MBRowStack {
            ForEach(lines) { (l: EquipmentDetailSummary.Line) in
                MBRow(title: l.label, trailing: { Text(l.value).mbText(.body, color: MB.ink).multilineTextAlignment(.trailing) })
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func allFacts(_ f: EquipmentDetailSummary) -> [EquipmentDetailSummary.Line] {
        var out: [EquipmentDetailSummary.Line] = [EquipmentDetailSummary.Line(label: "Value now", value: f.currency.amount(f.value))]
        if let c = f.condition { out.append(EquipmentDetailSummary.Line(label: "Condition", value: Figures.percent(c, decimals: 0))) }
        return out + f.lines
    }

    private func hasMenu(_ f: EquipmentDetailSummary) -> Bool { f.choosable || !actionSet(f).menu.isEmpty }

    private func menuSheet(_ f: EquipmentDetailSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(spacing: MB.Space.s) {
                ForEach(actionSet(f).menu) { (a: Act) in
                    Button {
                        menuOpen = false
                        StorePurchase.afterPopup { a.run() }
                    } label: { Text(a.title).frame(maxWidth: .infinity) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier(a.id)
                }
            }
            if f.choosable {
                facts(allFacts(f))
                managerSwitch(f)
            }
        }
    }

    private func pinned(_ p: Act) -> some View {
        Button { p.run() } label: { Text(p.title).frame(maxWidth: .infinity) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier(p.id)
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
            .background(MBInk(MB.ground))
    }

    private func risk(_ f: EquipmentDetailSummary) -> some View {
        let n: Int = Int(saturating: weeks)
        let waiting: Double = EquipmentMarket.breakChance(f.weekly, over: n)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("If you do nothing for").mbText(.caption, color: MB.inkSoft)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) { span(n); chance(waiting) }
                    VStack(alignment: .leading, spacing: MB.Space.xxs) { span(n); chance(waiting) }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("equipment-risk")
            BreakRiskLine(lines: riskLines(f), chosen: f.choosable ? choice.title : Choice.wait.title, week: n)
            if riskLines(f).count > 1 {
                HStack(spacing: MB.Space.l) {
                    key(choice.title, thick: true)
                    key("Do nothing", thick: false)
                }
            }
            MBSlider(value: $weeks, range: 1...26, step: 1, label: "Weeks ahead")
                .accessibilityIdentifier("equipment-weeks")
            if f.choosable { choices(f, over: n) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func span(_ n: Int) -> some View {
        Text(n == 1 ? "1 week" : "\(n) weeks").mbText(.pageTitle)
    }

    private func chance(_ value: Double) -> some View {
        Text("\(Figures.percent(value, decimals: 0)) chance it breaks").mbText(.caption, color: value >= 0.05 ? MB.caution : MB.inkSoft)
    }

    private func riskLines(_ f: EquipmentDetailSummary) -> [BreakRiskLine.Line] {
        let waiting = BreakRiskLine.Line(id: Choice.wait.title, weekly: f.weekly)
        guard f.choosable else { return [waiting] }
        switch choice {
        case .service: return [BreakRiskLine.Line(id: Choice.service.title, weekly: f.servicedWeekly), waiting]
        case .replace: return [BreakRiskLine.Line(id: Choice.replace.title, weekly: f.newWeekly), waiting]
        case .wait: return [waiting]
        }
    }

    private func key(_ title: String, thick: Bool) -> some View {
        HStack(spacing: MB.Space.xs) {
            Capsule().fill(MB.ink.opacity(thick ? 1 : 0.4)).frame(width: MB.Space.l, height: thick ? 3 : 1.5)
            Text(title).mbText(.caption, color: MB.inkSoft)
        }
        .accessibilityElement(children: .combine)
    }

    private func choices(_ f: EquipmentDetailSummary, over n: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: MB.Space.s) { ForEach(Choice.allCases, id: \.self) { (c: Choice) in card(c, f).frame(minWidth: MB.Space.xxl * 2) } }
                VStack(spacing: MB.Space.s) { ForEach(Choice.allCases, id: \.self) { (c: Choice) in card(c, f) } }
            }
            Text(explanation(f, over: n)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("equipment-choice-line")
        }
        .padding(.top, MB.Space.s)
    }

    private func explanation(_ f: EquipmentDetailSummary, over n: Int) -> String {
        let start: String
        let weekly: Double
        switch choice {
        case .service:
            start = "Back to " + Figures.percent(f.servicedCondition, decimals: 0) + "."
            weekly = f.servicedWeekly
        case .replace:
            start = "Brand new."
            weekly = f.newWeekly
        case .wait:
            start = "Stays at " + Figures.percent(f.condition ?? 1, decimals: 0) + "."
            weekly = f.weekly
        }
        let span: String = n == 1 ? "1 week" : "\(n) weeks"
        return start + " \(Figures.percent(EquipmentMarket.breakChance(weekly, over: n), decimals: 0)) chance it breaks in \(span)."
    }

    private func card(_ c: Choice, _ f: EquipmentDetailSummary) -> some View {
        let cost: String
        switch c {
        case .service: cost = f.currency.compact(f.serviceCost)
        case .replace: cost = f.newPrice > 0 ? "from " + f.currency.compact(f.newPrice) : "Market"
        case .wait: cost = f.currency.compact(0)
        }
        let on: Bool = choice == c
        return Button {
            MBHaptics.play(.select)
            withAnimation(MBMotion.fade) { choice = c }
        } label: {
            VStack(spacing: MB.Space.xxs) {
                Text(c.title).mbText(.name)
                Text(cost).mbText(.caption, color: MB.inkSoft)
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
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

    private func actionSet(_ f: EquipmentDetailSummary) -> (primary: Act?, menu: [Act]) {
        let cur: Currency = f.currency
        let replace = Act(id: "equipment-replace", title: "Replace in the Marketplace") { store.openMachineMarket(companyID: companyID, equipmentID: target.equipmentID) }
        let market = Act(id: "equipment-to-marketplace", title: "Sell on Marketplace") { askMarket(f) }
        switch target {
        case .machine(let eq, let uid):
            let serviceAct = Act(id: "equipment-service", title: "Book the service") { service(eq, f, cur) }
            let sell: Act = f.saleProblem == nil ? market : Act(id: "equipment-sell", title: "List for sale") { askSellUnit(eq, uid, f) }
            var menu: [Act] = [sell, Act(id: "equipment-out-of-use", title: "Take out of use") { takeOutOfUse(f) }]
            if f.count > 1 { menu.append(Act(id: "equipment-sell-all", title: "Sell all \(f.count)") { askSellAll(eq, f) }) }
            let primary: Act
            switch f.choosable ? choice : .replace {
            case .service: primary = serviceAct
            case .replace: primary = replace
            case .wait: primary = Act(id: "equipment-wait", title: "Leave it for now") { dismiss() }
            }
            return (primary: primary, menu: menu)
        case .vehicle(_, let vid):
            if f.perk { return (primary: nil, menu: []) }
            var menu: [Act] = []
            if f.garageID != nil, (f.condition ?? 1) < 0.8, f.inRepairDays == 0 { menu.append(Act(id: "equipment-repair", title: "Repair") { repairOpen = true }) }
            if f.saleProblem == nil {
                menu.append(market)
            } else if f.inRepairDays == 0 || f.leased {
                menu.append(Act(id: "equipment-sell", title: f.leased ? "Return" : "List for sale") { askSellVehicle(vid, f) })
            }
            if !f.leased { menu.append(Act(id: "equipment-out-of-use", title: "Take out of use") { takeOutOfUse(f) }) }
            return (primary: replace, menu: menu)
        case .plan(let eq):
            var menu: [Act] = []
            let primary: Act
            if f.hasLicence {
                primary = Act(id: "equipment-update", title: f.outdated ? "Update in the Marketplace" : "Buy more in the Marketplace") { store.openMachineMarket(companyID: companyID, equipmentID: eq) }
            } else {
                primary = Act(id: "equipment-replace", title: "Buy more in the Marketplace") { store.openMachineMarket(companyID: companyID, equipmentID: eq) }
            }
            if f.leasedUnits > 0 { menu.append(Act(id: "equipment-end-lease", title: "End the lease") { askEndLease(eq, f) }) }
            return (primary: primary, menu: menu)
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
