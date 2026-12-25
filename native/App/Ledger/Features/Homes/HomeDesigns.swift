import SwiftUI
import GameCore
import Property
import Simulation

struct HomeDesignRow: Equatable, Sendable, Identifiable {
    var id: HomeClassID
    var design: String
    var title: String
    var line: String
    var cost: String
    var plot: BuildingKind
    var shortage: String?
}

struct HomeDesignsSummary: ScreenSummary {
    var rows: [HomeDesignRow]

    static func make(_ e: GameEngine) -> HomeDesignsSummary {
        let country: String = e.homeCountry.code
        let designs: [HomeDesign] = HomeCatalog.classes.map { HomeCatalog.design(countryCode: country, $0.id) }.sorted { $0.baseCost < $1.baseCost }
        let rows: [HomeDesignRow] = designs.map { (d: HomeDesign) -> HomeDesignRow in
            HomeDesignRow(id: d.classID, design: d.id, title: d.title, line: HomeWords.facts(d) + " \u{00B7} " + HomeWords.plot(d), cost: e.homeCurrency.compact(e.homeBuildCost(d.classID, countryCode: country)),
                          plot: d.buildingKind, shortage: e.homePlotRoom(d) ? nil : "No free plot that large: it needs \(HomeWords.plot(d)).")
        }
        return HomeDesignsSummary(rows: rows)
    }
}

struct HomeDesignsPage: View {
    let pick: (HomeClassID, BuildingKind) -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let s = store.summary("homes.designs", HomeDesignsSummary.make)
        MBScroll {
            ForEach(s?.rows ?? []) { (row: HomeDesignRow) in
                Button { pick(row.id, row.plot) } label: {
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        HomePhoto(source: HomePictures.photo(design: row.design), ratio: 1.6, fills: true)
                        HStack(alignment: .firstTextBaseline) {
                            Text(row.title).mbText(.name, color: MB.ink)
                            Spacer(minLength: MB.Space.s)
                            Text(row.cost).mbText(.rowFigure, color: MB.ink)
                        }
                        Text(row.line).mbText(.caption, color: MB.inkSoft)
                        if let shortage = row.shortage { HomeNotice(text: shortage) }
                    }
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("home-design-" + row.id.rawValue)
            }
        }
        .mbScreen(title: "Build a home")
    }
}

struct HomeDesignBuild: View {
    let plotID: Int
    let design: HomeDesign
    @Environment(GameStore.self) private var store
    @State private var problem: String?
    @State private var pending: PendingAction?

    var body: some View {
        let plot = AssetRef(kind: .plot, id: plotID)
        let quote = store.engine?.quoteHomeBuild(plot: plot, classID: design.classID)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HomePhoto(source: HomePictures.photo(design: design.id), ratio: 1.6, fills: true)
            Text(design.title).mbText(.name, color: MB.ink)
            Text(HomeWords.facts(design) + " \u{00B7} " + HomeWords.plot(design)).mbText(.caption, color: MB.inkSoft)
            if case .success(let q)? = quote {
                HomeFigure(label: "Building cost", value: store.buildMoney(q.cashPrice))
                HomeFigure(label: "To pay now", value: store.buildMoney(q.deposit))
                Button("Build this home") { sign(plot, price: store.buildMoney(q.cashPrice)) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .accessibilityIdentifier("home-design-build")
            } else if case .failure(let why)? = quote {
                HomeNotice(text: why.message)
            }
            HomeNotice(text: problem)
        }
        .mbConfirm($pending)
    }

    private func sign(_ plot: AssetRef, price: String) {
        pending = PendingAction(title: "Build this home", message: price, button: "Sign", alwaysAsk: true) {
            switch store.act({ (e: inout GameEngine) -> Result<Int, ContractRefusal> in e.signHomeBuild(plot: plot, classID: design.classID) }) {
            case .success(let contract)?:
                MBHaptics.play(.sealThud)
                if let project = store.engine?.state.paymentContracts.first(where: { $0.id == contract })?.projectID { store.push(.buildProject(project)) }
            case .failure(let why)?:
                problem = why.message
            case nil:
                break
            }
        }
    }
}
