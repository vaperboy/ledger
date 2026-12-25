import Countries
import SwiftUI
import GameCore
import Property
import Simulation

struct SiteExtra: ScreenSummary {
    var floors: Int = 1
    var builtBy: String = ""

    static func make(_ e: GameEngine, projectID: Int) -> SiteExtra {
        var s = SiteExtra()
        if let item = e.propertyMap().items.first(where: { $0.projectID == projectID }) { s.floors = max(item.floors, 1) }
        let signed: [ContractStatus] = e.contractStatuses
        let ids: [Int] = e.state.paymentContracts.filter { $0.projectID == projectID }.map { $0.id }
        s.builtBy = signed.first { ids.contains($0.id) }?.sellerName ?? ""
        return s
    }
}

struct ProjectScreen: View {
    let projectID: Int
    @Environment(GameStore.self) private var store
    @State private var showingCrew = false

    var body: some View {
        let project: BuildProjectRead? = store.buildProjectNow(projectID)
        let overview: BuildOverview? = store.buildOverviewNow
        VStack(spacing: 0) {
            BuildHeader(title: project.map { $0.isUpgrade ? "\($0.kind.title) upgrade" : "\($0.kind.title) in \($0.district)" } ?? "Map")
            MBScroll {
                if let project {
                    content(project, overview)
                } else {
                    finished
                }
            }
        }
        .buildPage(print: true)
        .mbSheet(isPresented: $showingCrew, title: "Builder crew", detent: .page) { BuilderCrewSheet() }
    }

    private var finished: some View {
        VStack(spacing: MB.Space.l) {
            BuildNote(text: "This build is finished. Find the building on your map.")
            if let key = store.engine?.builtHome(), let id = HomeKey.buildingID(key) {
                Button("Open my home") { store.openHome(buildingID: id) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("project-open-home")
            }
            Button("Back to the Map") { store.selectTab(.build, resetRoot: true) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("project-done-back")
        }
    }

    @ViewBuilder private func content(_ project: BuildProjectRead, _ overview: BuildOverview?) -> some View {
        let wanted: Int = projectID
        let extra: SiteExtra = store.summary("build.site.\(wanted)") { (e: GameEngine) -> SiteExtra in SiteExtra.make(e, projectID: wanted) } ?? SiteExtra()
        Group {
            if !project.isUpgrade, let sprite = BuildingArtIndex.bundled.site(progress: project.progress) {
                BuildingPicture(art: BuildingArtIndex.bundled.shape(sprite))
            } else {
                TowerDrawing(floors: SiteSteps.drawnFloors(project, standing: extra.floors), look: SiteSteps.look(project, standing: extra.floors))
            }
        }
            .overlay(alignment: .bottomTrailing) { percent(project) }
        headline(project)
        SiteSteps(stages: project.stages)
        if project.wait != .none { BuildNote(text: project.wait == .permit ? "These dates hold if the work never stops." : "The dates hold only if the work does not stop again.") }
        ContractRowsCard(source: .project(projectID))
        if project.mode == .selfManaged {
            materialsCard(project)
            crewCard(project, overview?.builders ?? [])
        }
        costs(project, builtBy: extra.builtBy)
    }

    private func percent(_ project: BuildProjectRead) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(Figures.percent(project.progress, decimals: 0)).mbFace(38, 700, MB.ink, .figure)
            Text(project.weeksText).mbFace(12, 500, MB.inkSoft)
        }
        .lineLimit(1)
        .padding(.bottom, MB.Space.s)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .combine)
    }

    private func headline(_ project: BuildProjectRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(project.statusText).mbFace(13, 600, project.wait == .none ? MB.inkSoft : MB.caution)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("project-status")
            if project.wait == .materials { BuildNote(text: "Work stops where the delivered materials run out. Buy the missing ones below.") }
            if project.wait == .crew { BuildNote(text: "With fewer builders than the job needs, the work goes slower. Assign builders below.") }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func costs(_ project: BuildProjectRead, builtBy: String) -> some View {
        VStack(spacing: 0) {
            BuildLine(label: "Built by", value: project.mode == .selfManaged ? "You" : (builtBy.isEmpty ? "A contractor" : builtBy))
            BuildLine(label: "Build cost", value: store.buildMoney(project.buildCost))
            if project.managerFee > 0 { BuildLine(label: "Contractor fee", value: store.buildMoney(project.managerFee)) }
            if project.priceFixed { BuildLine(label: "Material prices", value: "Fixed in your contract") }
            if let change = project.marketPriceChange {
                BuildLine(label: "Materials since you started", value: SiteSteps.priceChange(change))
            }
            BuildLine(label: "Delayed so far", value: BuildText.weeks(project.delayedWeeks), tint: project.delayedWeeks > 0 ? MB.caution : MB.ink, ruled: false)
        }
    }

    private func materialsCard(_ project: BuildProjectRead) -> some View {
        let missing: [BuildMaterialRead] = project.materials.filter { (m: BuildMaterialRead) -> Bool in m.toBuy > 0 }
        let cost: Double = project.missingMaterialsCost
        let cash: Double = store.engine?.state.cash ?? 0
        return BuildSection(title: "Materials") {
            ForEach(project.materials) { (m: BuildMaterialRead) in
                BuildFigureLine(label: m.name, value: stockText(m), tint: m.missing > 0 ? MB.caution : MB.gain)
            }
            if !missing.isEmpty {
                Text("Import from the government, or buy from other players on the market. Imports take five days. Materials in your yard are delivered to the site every week.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                MBConfirmButton(title: "Buy the rest \u{00B7} \(store.compact(cost))", doneTitle: "Bought") { buy(missing, countryCode: project.countryCode) }
                    .disabled(cost > cash)
                if cost > cash { Text(BuildRefusal.notEnoughCash.message).mbText(.caption, color: MB.caution).accessibilityIdentifier("build-why-not") }
            }
        }
    }

    private func stockText(_ material: BuildMaterialRead) -> String {
        let held: String = "\(material.delivered) / \(material.needed)"
        return material.ordered > 0 ? held + ", \(material.ordered) on the way" : held
    }

    private func buy(_ missing: [BuildMaterialRead], countryCode: String) {
        store.buildAction("Materials ordered. They arrive in five days.", { (e: inout GameEngine) -> Result<Double, BuildRefusal> in
            var total: Double = 0
            for m in missing {
                switch e.importGoods(m.good, quantity: m.toBuy, countryCode: countryCode) {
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
        let overview: BuildOverview? = store.buildOverviewNow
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

extension BuildStageKind {
    var title: String {
        switch self {
        case .permit: return "Permit"
        case .groundWorks: return "Ground works"
        case .frame: return "Frame"
        case .windowsAndRoof: return "Windows and roof"
        case .insideWork: return "Inside work"
        case .handover: return "Handover"
        }
    }
}

struct SiteSteps: View {
    var stages: [BuildStageRead]
    @Environment(\.mbPalette) private var palette

    static func drawnFloors(_ project: BuildProjectRead, standing: Int) -> Int {
        guard project.isUpgrade else { return max(project.floors, 1) }
        return max(standing + project.floors, 1)
    }

    static func look(_ project: BuildProjectRead, standing: Int) -> TowerLook {
        let stage: BuildStageKind = project.currentStage?.kind ?? .handover
        let below: Int = project.isUpgrade ? standing : 0
        let floor: Int = below + (project.currentStage?.floor ?? 1)
        return .site(stage: stage, floor: floor, progress: project.progress)
    }

    static func priceChange(_ change: Double) -> String {
        let points: Int = Int(saturating: (change * 100).rounded())
        if points == 0 { return "No change" }
        let size: String = Figures.percentPoints(Double(abs(points)), decimals: 0)
        return points > 0 ? "Up \(size)" : "Down \(size)"
    }

    static func note(_ stage: BuildStageRead) -> String {
        switch stage.status {
        case .done: return "Done"
        case .next: return "From \(GameCalendar.dateString(week: stage.startWeek))"
        case .now:
            if let floor = stage.floor { return "Floor \(floor) of \(stage.floors)" }
            return "Until \(GameCalendar.dateString(week: stage.endWeek))"
        }
    }

    var body: some View {
        VStack(spacing: MB.Space.xs) {
            ForEach(stages) { (stage: BuildStageRead) in
                let now: Bool = stage.status == .now
                HStack(spacing: MB.Space.m) {
                    mark(stage.status)
                    Text(stage.kind.title).mbFace(13, now ? 700 : 500)
                    Spacer(minLength: MB.Space.s)
                    Text(Self.note(stage)).mbFace(12, now ? 700 : 500, now ? MB.brass : MB.inkSoft).multilineTextAlignment(.trailing)
                }
                .frame(minHeight: MB.Space.xxl)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func mark(_ status: BuildStageStatus) -> some View {
        ZStack {
            Circle().fill(status == .done ? MBPrintTone.line : Color.clear)
            Circle().strokeBorder(status == .now ? palette.look.accent : MBPrintTone.lineSoft, lineWidth: MB.Stroke.rim)
            if status == .done { MBIconView(.check, size: MB.Icon.s, color: MBPrintTone.cardInk) }
            if status == .now { Circle().fill(palette.look.accent).frame(width: MB.Space.s, height: MB.Space.s) }
        }
        .frame(width: MB.Space.xl, height: MB.Space.xl)
    }
}
