import SwiftUI
import GameCore
import Property
import Simulation

struct RentPlotScreen: View {
    let plotID: Int
    @Environment(GameStore.self) private var store
    @Environment(\.mbPalette) private var palette
    @State private var use: PlotUse?
    @State private var rent: Double?

    private var ref: AssetRef { AssetRef(kind: .plot, id: plotID) }

    var body: some View {
        let engine: GameEngine? = store.engine
        let plot: BuildPlotRead? = store.buildPlotNow(plotID)
        MBScroll {
            if let engine, let plot {
                if let letting = engine.plotLetting(ref) {
                    current(plot, letting, rule: engine.guestRent(plot: ref, use: letting.use), lowest: engine.rentOffer(ref)?.lowestRent)
                } else {
                    offer(plot, uses: engine.plotUses(ref))
                }
            } else {
                BuildHeader(title: "Rent out this plot")
                MBEmptyState.nothingYet(title: "This plot is no longer in your list.")
            }
        }
        .buildPage()
    }

    private func current(_ plot: BuildPlotRead, _ letting: PlotLetRead, rule: GuestRentRule?, lowest: Double?) -> some View {
        VStack(spacing: MB.Space.l) {
            PlotSurvey(tenant: letting.use.tenant, ground: plot.ground, headline: BuildText.size(plot.sizeM2), caption: letting.use.buildTitle)
                .padding(.horizontal, -MB.Space.page)
                .overlay(alignment: .topLeading) { BuildFloatingBack() }
            Text("Rent out this plot").mbFace(22, 800, MB.ink, .title).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                BuildLine(label: "Rent", value: "\(store.buildMoney(letting.monthlyRent)) a month", tint: MB.gain)
                BuildLine(label: "Tenant", value: tenant(letting))
                BuildLine(label: "Now", value: stateText(letting), ruled: false)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("plot-letting")
            if offered(letting), let rule, let lowest {
                RentOfferControls(current: letting.monthlyRent, lowest: lowest, rule: rule) { (value: Double) in change(value) }
            }
            if !ending(letting) {
                BuildNote(text: offered(letting) ? "You can't build while the land is offered. You can withdraw the offer at once." : "You can't build while the land is let. Ending takes 4 weeks.")
                Button(offered(letting) ? "Withdraw the offer" : "End the letting") { end() }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("plot-let-end")
            }
        }
    }

    private func offered(_ letting: PlotLetRead) -> Bool {
        if case .offered = letting.state { return true }
        return false
    }

    private func tenant(_ letting: PlotLetRead) -> String {
        if case .offered = letting.state { return "Not found yet" }
        return letting.tenantName ?? "Not found yet"
    }

    private func ending(_ letting: PlotLetRead) -> Bool {
        if case .ending = letting.state { return true }
        return false
    }

    private func stateText(_ letting: PlotLetRead) -> String {
        switch letting.state {
        case .offered: return "Looking for a tenant"
        case .`let`: return "Let"
        case .ending(let weeksLeft): return "Ends in \(BuildText.weeks(weeksLeft))"
        }
    }

    private func offer(_ plot: BuildPlotRead, uses: [PlotUseRead]) -> some View {
        let open: [PlotUseRead] = uses.filter { $0.blocked == nil }
        let chosen: PlotUseRead? = open.first { $0.use == use } ?? open.first
        let fair: Double = max(chosen?.fairRent ?? 0, 1)
        let rule: GuestRentRule? = chosen.flatMap { (u: PlotUseRead) -> GuestRentRule? in store.engine?.guestRent(plot: ref, use: u.use) }
        let top: Double = (rule?.highestRent ?? fair).rounded(.down)
        let price: Double = min(rent ?? fair.rounded(), top)
        return VStack(spacing: MB.Space.l) {
            PlotSurvey(tenant: chosen?.use.tenant ?? .bare, ground: plot.ground, headline: BuildText.size(plot.sizeM2), caption: chosen?.use.buildTitle ?? plot.district)
                .padding(.horizontal, -MB.Space.page)
                .overlay(alignment: .topLeading) { BuildFloatingBack() }
            Text("Rent out this plot").mbFace(22, 800, MB.ink, .title).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            VStack(spacing: MB.Space.s) {
                ForEach(uses, id: \.use) { (u: PlotUseRead) in useRow(u, selected: u.use == chosen?.use, open: open) }
            }
            if let chosen {
                HStack(spacing: MB.Space.m) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Your rent a month").mbFace(12, 500, MB.inkSoft)
                        Text(store.buildMoney(price)).mbFace(24, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.5)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: MB.Space.s)
                    BuildSquareButton(icon: .minus, label: "Lower rent", identifier: "plot-let-less") {
                        rent = max((fair * 0.5).rounded(.up), (price - step(fair)).rounded())
                    }
                    BuildSquareButton(icon: .plus, label: "Higher rent", identifier: "plot-let-more") {
                        rent = min(top, (price + step(fair)).rounded())
                    }
                }
                if let rule { GuestOutlookLine(outlook: rule.outlook(price)) }
                BuildNote(text: "You can't build while the land is let. Ending takes 4 weeks.")
                Button(store.appOpen(.airStay) ? "Offer it in AirStay" : "Offer it for rent") { apply(chosen.use, price) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("plot-let-apply")
            } else {
                BuildNote(text: "This plot cannot be let now.", color: MB.caution)
            }
        }
    }

    private func step(_ fair: Double) -> Double { max(1, (fair / 20).rounded()) }

    private func icon(_ use: PlotUse) -> MBIcon {
        switch use {
        case .parking: return .truck
        case .storageYard: return .storefront
        case .grazing: return .sun
        }
    }

    static func unsuited(_ u: PlotUseRead) -> Bool { u.blocked == BuildRefusal.wrongPlotUse.message }

    static func subtitle(_ u: PlotUseRead, open: [PlotUseRead]) -> String {
        if unsuited(u) { return u.use.needsFarmLand ? "Needs farm land" : "Not on farm land" }
        if let why = u.blocked { return why }
        if open.count < 2 { return "The one use for this land" }
        return u.fairRent >= (open.map(\.fairRent).max() ?? 0) ? "Pays the most" : "Pays less"
    }

    private func useRow(_ u: PlotUseRead, selected: Bool, open: [PlotUseRead]) -> some View {
        let shape = RoundedRectangle(cornerRadius: palette.look.radii.control, style: .continuous)
        return Button {
            MBHaptics.play(.select)
            use = u.use
            rent = nil
        } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(icon(u.use), size: MB.Icon.l, color: selected ? MB.brassInk : MB.brass)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(selected ? palette.look.accent : palette.well))
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(u.use.buildTitle).mbFace(15, 700)
                    Text(Self.subtitle(u, open: open)).mbFace(11, 500, u.blocked == nil || Self.unsuited(u) ? MB.inkSoft : MB.caution)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                if u.blocked == nil {
                    Text(store.buildMoney(u.fairRent)).mbFace(13, 700, MB.gain, .figure).lineLimit(1).minimumScaleFactor(0.6)
                        .accessibilityLabel("\(store.buildMoney(u.fairRent)) a month")
                } else if Self.unsuited(u) {
                    Text("Not here").mbFace(12, 500, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(shape.fill(MBInk(MB.cardFill)))
            .overlay(shape.strokeBorder(selected ? palette.look.accent : palette.hair, lineWidth: selected ? MB.Stroke.rim : MB.Stroke.hair))
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .disabled(u.blocked != nil)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("plot-use-\(u.use.buildTitle)")
    }

    private func apply(_ use: PlotUse, _ value: Double) {
        let target: AssetRef = ref
        store.buildAction("The land is offered for rent.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.letPlot(target, use: use, monthlyRent: value)
        })
    }

    private func change(_ value: Double) {
        let target: AssetRef = ref
        store.buildAction("The rent was changed.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.changePlotRent(target, monthlyRent: value)
        })
    }

    private func end() {
        let target: AssetRef = ref
        store.buildAction("The letting is ending.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in e.endPlotLetting(target) })
    }
}
