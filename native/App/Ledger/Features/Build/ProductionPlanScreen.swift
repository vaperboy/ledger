import SwiftUI
import GameCore
import Property
import Production
import Simulation

struct ProductionPlanScreen: View {
    let recipeID: String
    @Environment(GameStore.self) private var store
    @State private var makingInputs = true

    var body: some View {
        let plan: ProductionPlanRead? = store.engine?.productionPlan(recipeID: recipeID, makingInputs: makingInputs)
        VStack(spacing: 0) {
            BuildHeader(title: plan.map { "Make \($0.name.lowercased())" } ?? "Production plan")
            MBScroll {
                if let plan {
                    profitCard(plan)
                    if plan.canMakeInputs { sourceCard(plan) }
                    ForEach(plan.stages) { (stage: PlanStageRead) in stageCard(stage, plan) }
                } else {
                    MBEmptyState.nothingYet(title: "This cannot be made here.")
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let plan, let next = plan.next {
                Button(title(of: next, plan)) { follow(next) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("plan-next")
                    .padding(.horizontal, MB.Space.page)
                    .padding(.vertical, MB.Space.s)
            }
        }
        .buildPage(print: true)
    }

    private func profitCard(_ plan: ProductionPlanRead) -> some View {
        BuildSection(title: "Profit a week at today's prices") {
            Text(store.compact(plan.weeklyProfit)).mbFace(30, 800, plan.weeklyProfit >= 0 ? MB.gain : MB.caution, .figure)
            BuildNote(text: plan.paybackWeeks.map { "Pays back in \($0) weeks" } ?? "Does not pay back at today's prices")
            BuildLine(label: "Sell \(plan.weeklyOutput.buildQuantity) \(plan.unit.title) \(plan.name.lowercased())", value: store.compact(plan.weeklyRevenue))
            BuildLine(label: "Wages and wear", value: "\u{2212}" + store.compact(plan.weeklyRunningCosts), ruled: !plan.bought.isEmpty)
            ForEach(plan.bought) { (item: PlanBoughtRead) in
                BuildLine(label: "Buy \(item.quantity.buildQuantity) \(item.unit.title) \(item.name.lowercased())", value: "\u{2212}" + store.compact(item.cost), ruled: item.id != plan.bought.last?.id)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plan-profit")
    }

    private func sourceCard(_ plan: ProductionPlanRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                BuildChip(title: "Make the inputs", selected: makingInputs, identifier: "plan-own") { makingInputs = true }
                BuildChip(title: "Buy the inputs", selected: !makingInputs, identifier: "plan-buy") { makingInputs = false }
            }
            BuildNote(text: makingInputs ? "Costs more, earns more" : "Start sooner")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func number(of step: PlanStepRead, in plan: ProductionPlanRead) -> Int {
        (plan.stages.flatMap(\.steps).firstIndex { (s: PlanStepRead) -> Bool in s.id == step.id } ?? 0) + 1
    }

    private func mark(_ step: PlanStepRead, _ plan: ProductionPlanRead) -> some View {
        Group {
            if step.done {
                MBIconView(.check, size: MB.Icon.s, color: MB.gain)
            } else {
                Text("\(number(of: step, in: plan))").mbFace(13, 700, MB.ink)
            }
        }
        .mbSlotWell(radius: MBRowMetrics.slot / 2)
    }

    private func stageCard(_ stage: PlanStageRead, _ plan: ProductionPlanRead) -> some View {
        BuildSection(title: "\(stage.building.title): \(stage.name.lowercased())") {
            ForEach(stage.steps) { (step: PlanStepRead) in
                HStack(spacing: MB.Space.m) {
                    mark(step, plan)
                    Text(label(step)).mbFace(15, 700, step.done ? MB.inkSoft : MB.ink).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    Text(store.compact(step.cost) + (step.weekly ? " a week" : "")).mbFace(15, 600)
                }
                .frame(minHeight: MB.Space.touch)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("plan-step-" + step.id)
            }
            BuildNote(text: "Gives \(stage.weeklyOutput.buildQuantity) \(stage.unit.title) a week")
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
        case .openBuilding(let id): return store.isBehind(.building(id)) ? "Back to the building" : "Next: put a business in it"
        case .startLine(let id, _): return store.isBehind(.building(id)) ? "Back to the building" : "Next: start the line"
        case .workLine: return "Next: machine and workers"
        }
    }

    private func follow(_ action: PlanAction) {
        MBHaptics.play(.tick)
        switch action {
        case .buyPlot(let kind): store.push(.findLand(kind))
        case .build(let plotID, _): store.push(.plot(plotID))
        case .waitForBuild(let projectID): store.push(.buildProject(projectID))
        case .openBuilding(let id): store.push(.building(id))
        case .startLine(let buildingID, _): store.push(.building(buildingID))
        case .workLine(_, let lineID): store.push(.factory(lineID))
        }
    }
}
