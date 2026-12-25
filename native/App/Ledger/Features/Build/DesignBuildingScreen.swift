import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct DesignFigures: ScreenSummary {
    var kinds: [PlotChoiceRead] = []
    var kind: BuildingKind = .house
    var floors: Int = 1
    var floorsLow: Int = 1
    var floorsHigh: Int = 1
    var price: Double?
    var days: Int = 0
    var capacity: Int?
    var unit: String?
    var refusal: String?
    var missing = false
    var district: String = ""
    var size: BuildingSize?
    var worth: BuildWorthRead?
    var tooSmall: String?

    static func make(_ e: GameEngine, plot: Int, kind asked: BuildingKind?, floors wanted: Int, luxury: Int) -> DesignFigures {
        var s = DesignFigures()
        let ref = AssetRef(kind: .plot, id: plot)
        guard let land = e.buildPlot(plot) else {
            s.missing = true
            return s
        }
        s.district = land.district
        s.kinds = PlotTrial.choices(e, plot: ref)
        let outgrown: BuildKindRead? = e.buildKinds(forPlot: ref).filter { !$0.fitsPlot && $0.allowedOnPlot }.min { $0.plotSizeM2 < $1.plotSizeM2 }
        s.tooSmall = outgrown.map { "\($0.kind.title) needs \(Int($0.plotSizeM2)) m², this plot is \(Int(land.sizeM2)) m²." }
        let preferred: BuildingKind = asked ?? land.intendedKind
        let found: PlotChoiceRead? = s.kinds.first { $0.kind == preferred } ?? s.kinds.first
        s.kind = found?.kind ?? preferred
        s.floorsLow = found?.floorsLow ?? 1
        s.floorsHigh = max(found?.floorsHigh ?? 1, s.floorsLow)
        s.floors = min(max(wanted, s.floorsLow), s.floorsHigh)
        if let owned = e.state.plot(ref) { s.size = BuildingSize.make(owned, kind: s.kind, floors: s.floors) }
        s.worth = e.buildWorth(plot: ref, kind: s.kind, floors: s.floors, luxury: luxury)
        switch e.quoteConstructionContract(plot: ref, kind: s.kind, floors: s.floors, luxury: luxury) {
        case .success(let q):
            s.price = q.cashPrice
            s.days = q.buildDays ?? 0
            s.capacity = q.capacity
                s.unit = q.capacityUnit
        case .failure:
            if let own = e.buildQuote(plot: ref, kind: s.kind, floors: s.floors, luxury: luxury, mode: .selfManaged) {
                s.price = own.materialCost + own.crewCost + own.permitFee
                s.days = (own.permitWeeks + own.weeks) * 7
            }
        }
        s.refusal = ContractWords.worksRefusal(e, plot: ref, kind: s.kind, floors: s.floors, luxury: luxury)
        return s
    }
}

struct DesignNumbers: View {
    var room: String
    var roomTitle: String
    var days: Int
    var price: String

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            if !room.isEmpty { figure(roomTitle, room, "design-room") }
            figure("Ready in", BuildText.monthsText(BuildText.months(days: days)), "design-months")
            figure("Price", price, "design-price")
        }
    }

    private func figure(_ title: String, _ value: String, _ identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).mbFace(12, 500, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
            Text(value).mbFace(21, 700, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

struct FinishLevel: Hashable {
    var value: Int
}

struct DesignFinishPicker: View {
    @Binding var luxury: Int
    var levels: [Int] = [1, 2, 3]

    var body: some View {
        MBSegmented(selection: Binding<FinishLevel>(get: { FinishLevel(value: luxury) }, set: { (level: FinishLevel) in luxury = level.value }),
                    items: levels.map { (level: Int) -> FinishLevel in FinishLevel(value: level) },
                    title: { (level: FinishLevel) -> String in BuildText.finish(level.value) }, style: .range, label: "Finish",
                    identifier: { (level: FinishLevel) -> String in "build-luxury-\(level.value)" })
    }
}

struct DesignCountRow: View {
    var title: String
    var caption: String = ""
    @Binding var value: Double
    var range: ClosedRange<Double>

    var body: some View {
        HStack(spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).mbFace(15, 600)
                if !caption.isEmpty { Text(caption).mbFace(11, 500, MB.inkSoft) }
            }
            Spacer(minLength: MB.Space.s)
            MBStepper(value: $value, range: range, label: title)
        }
    }
}

struct DesignBuildingScreen: View {
    let plotID: Int
    @Environment(GameStore.self) private var store
    @State private var kind: BuildingKind?
    @State private var floors = 1.0
    @State private var luxury = 1

    var body: some View {
        let plot: Int = plotID
        let chosen: BuildingKind? = kind
        let count: Int = Int(floors.rounded())
        let finish: Int = luxury
        let look: String = store.engine?.buildStyle(of: AssetRef(kind: .plot, id: plot))?.style ?? ""
        let s: DesignFigures = store.summary("build.design.\(plot).\(chosen?.rawValue ?? "").\(count).\(finish).\(look)") { (e: GameEngine) -> DesignFigures in
            DesignFigures.make(e, plot: plot, kind: chosen, floors: count, luxury: finish)
        } ?? DesignFigures()
        VStack(spacing: 0) {
            BuildHeader(title: "New building", trailing: s.district)
            MBScroll {
                if s.missing {
                    MBEmptyState.nothingYet(title: "This plot is no longer in your list.")
                } else {
                    if let home = store.engine?.wantedHomeDesign(plotID: plot) { HomeDesignBuild(plotID: plot, design: home) }
                    if let art = store.buildingPicture(AssetRef(kind: .plot, id: plot), kind: s.kind, floors: s.floors) {
                        BuildingPicture(art: art)
                    } else {
                        TowerDrawing(floors: s.floors, look: .design(finish: finish))
                    }
                    if let size = s.size {
                        BuildNote(text: "\(size.footprintText), \(size.heightText)")
                        BuildNote(text: size.areaText)
                    }
                    kinds(s)
                    if let why = s.tooSmall { BuildNote(text: why) }
                    DesignStylePicker(plotID: plot, chosen: look)
                    if s.floorsHigh > s.floorsLow {
                        DesignCountRow(title: "Floors",
                                       value: Binding(get: { Double(s.floors) }, set: { (v: Double) in floors = v }),
                                       range: Double(s.floorsLow)...Double(s.floorsHigh))
                    }
                    DesignFinishPicker(luxury: $luxury)
                    DesignNumbers(room: s.capacity.map { BuildText.room($0, unit: s.unit) } ?? "", roomTitle: BuildText.unitTitle(s.unit),
                                  days: s.days, price: s.price.map { store.buildMoney($0) } ?? "No price")
                    if let worth = s.worth { BuildWorthCard(worth: worth, title: "What it earns", identifier: "design-worth") }
                    if let why = s.refusal { BuildNote(text: why, color: MB.caution) }
                    Button("Choose who builds it") {
                        MBHaptics.play(.tick)
                        store.push(.whoBuilds(.construction(plot: plotID, kind: s.kind, floors: s.floors, luxury: finish)))
                    }
                    .buttonStyle(BuildButtonStyle())
                    .disabled(s.refusal != nil)
                    .accessibilityIdentifier("build-continue")
                }
            }
        }
        .buildPage(print: true)
    }

    private func kinds(_ s: DesignFigures) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) {
                ForEach(s.kinds) { (c: PlotChoiceRead) in
                    BuildChip(title: c.kind.title, selected: c.kind == s.kind, identifier: "build-kind-\(c.kind.rawValue)") { kind = c.kind }
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

struct DesignStylePicker: View {
    let plotID: Int
    var chosen: String
    @Environment(GameStore.self) private var store

    var body: some View {
        let ref = AssetRef(kind: .plot, id: plotID)
        let styles: [CityTuning.Style] = store.engine?.buildStyleChoices(plot: ref) ?? []
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(styles) { (style: CityTuning.Style) in
                        BuildChip(title: style.name, selected: style.id == chosen, identifier: "build-style-\(style.id)") {
                            store.act { (e: inout GameEngine) in e.setBuildStyle(plot: ref, style: style.id) }
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            if let style = styles.first(where: { $0.id == chosen }), let cap = style.floorsMax {
                BuildNote(text: "\(style.name) ends at \(cap) floors.")
            }
        }
    }
}
