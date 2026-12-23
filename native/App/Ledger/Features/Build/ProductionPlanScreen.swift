import SwiftUI
import GameCore
import Property
import Production
import Simulation

struct ProductionPlanScreen: View {
    let recipeID: String
    @Environment(GameStore.self) private var store
    @State private var makingInputs = true
    @State private var buyingPlot = false
    @State private var plotKind: BuildingKind = .factory

    var body: some View {
        let plan: ProductionPlanRead? = store.engine?.productionPlan(recipeID: recipeID, makingInputs: makingInputs)
        MBScroll {
            if let plan {
                profitCard(plan)
                if plan.canMakeInputs { sourceCard(plan) }
                ForEach(plan.stages) { (stage: PlanStageRead) in stageCard(stage) }
                if let next = plan.next {
                    Button(title(of: next, plan)) { follow(next) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("plan-next")
                }
            } else {
                MBEmptyState.nothingYet(title: "This cannot be made here.")
            }
        }
        .mbScreen(title: plan.map { "Make \($0.name.lowercased())" } ?? "Production plan", subtitle: "Production plan")
        .mbSheet(isPresented: $buyingPlot, title: "Buy a plot", detent: .full) { BuyPlotSheet(kind: plotKind) }
    }

    private func profitCard(_ plan: ProductionPlanRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Profit a week at today's prices").mbText(.caption, color: MB.inkSoft)
            Text(store.compact(plan.weeklyProfit)).mbText(.heroFigure, color: plan.weeklyProfit >= 0 ? MB.gain : MB.caution)
            Text(plan.paybackWeeks.map { "Pays back in \($0) weeks" } ?? "Does not pay back at today's prices").mbText(.caption, color: MB.inkSoft)
            BuildFigureLine(label: "Sell \(plan.weeklyOutput.buildQuantity) \(plan.unit.title) \(plan.name.lowercased())", value: store.compact(plan.weeklyRevenue))
            BuildFigureLine(label: "Wages and wear", value: "\u{2212}" + store.compact(plan.weeklyRunningCosts))
            ForEach(plan.bought) { (item: PlanBoughtRead) in
                BuildFigureLine(label: "Buy \(item.quantity.buildQuantity) \(item.unit.title) \(item.name.lowercased())", value: "\u{2212}" + store.compact(item.cost))
            }
        }
        .padding(MB.Space.l)
        .mbGlassPanel(radius: MB.Radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plan-profit")
    }

    private func sourceCard(_ plan: ProductionPlanRead) -> some View {
        VStack(spacing: MB.Space.s) {
            MBChoiceRow(title: "Make the inputs yourself", subtitle: "Costs more, earns more", selected: makingInputs) { makingInputs = true }
                .accessibilityIdentifier("plan-own")
            MBChoiceRow(title: "Buy the inputs", subtitle: "Start sooner", selected: !makingInputs) { makingInputs = false }
                .accessibilityIdentifier("plan-buy")
        }
    }

    private func stageCard(_ stage: PlanStageRead) -> some View {
        BuildSection(title: "\(stage.building.title): \(stage.name.lowercased())") {
            ForEach(stage.steps) { (step: PlanStepRead) in
                HStack(spacing: MB.Space.m) {
                    MBIconView(step.done ? .check : .chevron, size: MB.Icon.s, color: step.done ? MB.gain : MB.inkFaint)
                    Text(label(step)).mbText(.body, color: step.done ? MB.inkSoft : MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Text(store.compact(step.cost) + (step.weekly ? " a week" : "")).mbText(.rowFigure, color: MB.inkBright)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("plan-step-" + step.id)
            }
            Text("Gives \(stage.weeklyOutput.buildQuantity) \(stage.unit.title) a week").mbText(.caption, color: MB.inkSoft)
        }
    }

    private func label(_ step: PlanStepRead) -> String {
        switch step.kind {
        case .plot: return "Buy a plot"
        case .building: return "Build a \(step.building.title.lowercased())"
        case .machine: return "Buy a \(step.machine.title.lowercased())"
        case .workers: return step.workers == 1 ? "Hire 1 worker" : "Hire \(step.workers) workers"
        }
    }

    private func title(of action: PlanAction, _ plan: ProductionPlanRead) -> String {
        switch action {
        case .buyPlot: return "Next: buy a plot"
        case .build(_, let kind): return "Next: build a \(kind.title.lowercased())"
        case .waitForBuild: return "Next: finish the build"
        case .openBuilding: return "Next: put a business in it"
        case .startLine: return "Next: start the line"
        case .workLine: return "Next: machine and workers"
        }
    }

    private func follow(_ action: PlanAction) {
        MBHaptics.play(.tick)
        switch action {
        case .buyPlot(let kind):
            plotKind = kind
            buyingPlot = true
        case .build(let plotID, _): store.push(.plot(plotID))
        case .waitForBuild(let projectID): store.push(.buildProject(projectID))
        case .openBuilding(let id): store.push(.building(id))
        case .startLine(let buildingID, _): store.push(.building(buildingID))
        case .workLine(_, let lineID): store.push(.factory(lineID))
        }
    }
}
