import Countries
import SwiftUI
import GameCore
import Property
import Simulation

struct ProjectScreen: View {
    let projectID: Int
    @Environment(GameStore.self) private var store
    @State private var showingCrew = false

    var body: some View {
        let project: BuildProjectRead? = store.engine?.buildProject(projectID)
        let overview: BuildOverview? = store.engine?.buildOverview()
        MBScroll {
            if let project {
                content(project, overview)
            } else {
                finished
            }
        }
        .mbScreen(title: project.map { $0.isUpgrade ? "\($0.kind.title) upgrade" : "New \($0.kind.title.lowercased())" } ?? "Build", subtitle: project.map { "\($0.district), \($0.cityName)" } ?? "")
        .mbSheet(isPresented: $showingCrew, title: "Builder crew", detent: .full) { BuilderCrewSheet() }
    }

    private var finished: some View {
        VStack(spacing: MB.Space.l) {
            MBEmptyState.nothingYet(title: "This build is finished. Find the building in your list.")
            Button("Back to Build") { store.selectTab(.build, resetRoot: true) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("project-done-back")
        }
    }

    private func content(_ project: BuildProjectRead, _ overview: BuildOverview?) -> some View {
        VStack(spacing: MB.Space.l) {
            progressCard(project)
            ContractRowsCard(source: .project(projectID))
            if project.mode == .selfManaged {
                materialsCard(project)
                crewCard(project, overview?.builders ?? [])
            } else {
                managerCard(project)
            }
            BuildSection(title: "Cost") {
                BuildFigureLine(label: "Build cost", value: store.compact(project.buildCost))
                if project.mode == .projectManager { BuildFigureLine(label: "Contractor's fee", value: store.compact(project.managerFee)) }
                BuildFigureLine(label: "Delayed so far", value: project.delayedWeeks == 1 ? "1 week" : "\(project.delayedWeeks) weeks", tint: project.delayedWeeks > 0 ? MB.caution : MB.ink)
            }
        }
    }

    private func progressCard(_ project: BuildProjectRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Figures.percent(project.progress, decimals: 0))").mbText(.heroFigure, color: MB.inkBright)
                Spacer()
                Text(project.weeksText).mbText(.rowFigure)
            }
            MBProgressBar(fraction: project.progress, tint: project.wait == .none ? MB.brass : MB.caution, height: 8)
            Text(project.statusText).mbText(.body, color: project.wait == .none ? MB.inkSoft : MB.caution)
                .accessibilityIdentifier("project-status")
            if project.wait == .materials { Text("Work stops where the delivered materials run out. Buy the missing ones below.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            if project.wait == .crew { Text("With fewer builders than the job needs, the work goes slower. Assign builders below.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(MB.Space.l)
        .mbGlassPanel(radius: MB.Radius.card)
    }

    private func managerCard(_ project: BuildProjectRead) -> some View {
        BuildSection(title: "Contractor") {
            Text("The contractor buys every material and brings a crew of \(project.crewNeeded). You only wait.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func materialsCard(_ project: BuildProjectRead) -> some View {
        let missing: [BuildMaterialRead] = project.materials.filter { (m: BuildMaterialRead) -> Bool in m.missing > 0 }
        let cost: Double = project.missingMaterialsCost
        let cash: Double = store.engine?.state.cash ?? 0
        return BuildSection(title: "Materials") {
            ForEach(project.materials) { (m: BuildMaterialRead) in
                BuildFigureLine(label: m.name, value: "\(m.delivered) / \(m.needed)", tint: m.missing > 0 ? MB.caution : MB.gain)
            }
            if !missing.isEmpty {
                Text("Import from the government, or buy from other players on the market. Imports take five days. Materials in your yard are delivered to the site every week.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                MBConfirmButton(title: "Buy the rest \u{00B7} \(store.compact(cost))", doneTitle: "Bought") { buy(missing) }
                    .disabled(cost > cash)
                if cost > cash { Text(BuildRefusal.notEnoughCash.message).mbText(.caption, color: MB.caution).accessibilityIdentifier("build-why-not") }
            }
        }
    }

    private func buy(_ missing: [BuildMaterialRead]) {
        store.buildAction("Materials ordered. They arrive in five days.", { (e: inout GameEngine) -> Result<Double, BuildRefusal> in
            var total: Double = 0
            for m in missing {
                switch e.importGoods(m.good, quantity: m.missing) {
                case .success(let quote): total += quote.total
                case .failure: return .failure(.notEnoughCash)
                }
            }
            return .success(total)
        })
    }

    private func crewCard(_ project: BuildProjectRead, _ builders: [BuilderRead]) -> some View {
        BuildSection(title: "Builders \u{00B7} \(project.crewAssigned) of \(project.crewNeeded)") {
            if builders.isEmpty {
                Text("You have no builders. Hire some to work on this build.").mbText(.body, color: MB.inkSoft)
            }
            ForEach(builders) { (b: BuilderRead) in
                let here: Bool = project.crewIDs.contains(b.id)
                let elsewhere: Bool = b.projectID != nil && !here
                HStack {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(b.name).mbText(.name)
                        Text(elsewhere ? "Works on another build" : "\(store.compact(b.monthlyWage)) a month").mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer()
                    MBSwitch(isOn: Binding(get: { here }, set: { (on: Bool) in assign(project, b.id, on) }), label: "Assign \(b.name)")
                        .disabled(elsewhere)
                }
                .accessibilityIdentifier("project-builder-\(b.id)")
            }
            Button("Hire or dismiss builders") { showingCrew = true }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("project-manage-crew")
        }
    }

    private func assign(_ project: BuildProjectRead, _ builderID: Int, _ on: Bool) {
        var ids: [Int] = project.crewIDs.filter { (id: Int) -> Bool in id != builderID }
        if on { ids.append(builderID) }
        let chosen: [Int] = ids
        store.buildAction(on ? "Builder assigned." : "Builder released.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.assignBuildCrew(projectID: project.id, personIDs: chosen)
        })
    }
}

struct BuilderCrewSheet: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        let overview: BuildOverview? = store.engine?.buildOverview()
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("Builders are on your payroll every week, whether they work or not. Self-run builds need them. A project manager brings his own crew.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if let overview {
                if overview.builders.isEmpty {
                    MBEmptyState.nothingYet(title: "No builders yet.")
                }
                ForEach(overview.builders) { (b: BuilderRead) in
                    HStack {
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(b.name).mbText(.name)
                            Text("\(store.compact(b.monthlyWage)) a month \u{00B7} \(b.projectID == nil ? "free" : "on a build")").mbText(.caption, color: MB.inkSoft)
                        }
                        Spacer()
                        Button("Dismiss") { dismiss(b) }
                            .buttonStyle(MBQuietButtonStyle(role: .cancel))
                            .accessibilityIdentifier("crew-dismiss-\(b.id)")
                    }
                }
                Button("Hire a builder \u{00B7} \(store.compact(overview.newBuilderMonthlyWage)) a month") { hire(overview.builders.count + 1) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("crew-hire")
            }
        }
    }

    private func hire(_ number: Int) {
        if store.act({ (e: inout GameEngine) -> Int in e.hireBuilder(name: "Builder \(number)") }) != nil {
            MBHaptics.play(.personJoin)
            store.show("Builder hired.", tone: "good")
        }
    }

    private func dismiss(_ builder: BuilderRead) {
        if store.act({ (e: inout GameEngine) -> Bool in e.dismissBuilder(personID: builder.id) }) == true {
            MBHaptics.play(.personLeave)
            store.show("Builder dismissed.", tone: "n")
        }
    }
}
