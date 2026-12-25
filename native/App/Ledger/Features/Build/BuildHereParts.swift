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

    static func make(_ e: GameEngine, plot: Int, kind asked: BuildingKind?, floors wanted: Int, luxury: Int) -> DesignFigures {
        var s = DesignFigures()
        let ref = AssetRef(kind: .plot, id: plot)
        guard let land = e.buildPlot(plot) else {
            s.missing = true
            return s
        }
        s.district = land.district
        s.kinds = PlotTrial.choices(e, plot: ref)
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

struct HouseLookPicker: View {
    let plotID: Int
    var looks: [HouseLook]
    var shown: String
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Look").mbFace(15, 600)
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(Array(looks.enumerated()), id: \.element.id) { (i: Int, look: HouseLook) in
                        choice(look, number: i + 1)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func choice(_ look: HouseLook, number: Int) -> some View {
        let picked: Bool = look.art.name == shown
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return Button {
            MBHaptics.play(.select)
            store.act { (e: inout GameEngine) in e.setBuildStyle(plot: AssetRef(kind: .plot, id: plotID), style: look.style) }
        } label: {
            BuildingPicture(art: look.art, height: 72)
                .frame(width: 104, height: 84)
                .overlay { shape.strokeBorder(picked ? MB.brass : MB.hair, lineWidth: picked ? 2 : MB.Stroke.hair) }
                .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("House look \(number)")
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("build-look-\(number)")
    }
}

struct DesignStylePicker: View {
    let plotID: Int
    var chosen: String
    @Environment(GameStore.self) private var store

    var body: some View {
        let ref = AssetRef(kind: .plot, id: plotID)
        let styles: [CityTuning.Style] = store.engine?.buildStyleChoices(plot: ref) ?? []
        let picked: String = styles.contains { $0.id == chosen } ? chosen : styles.first?.id ?? ""
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(styles) { (style: CityTuning.Style) in
                        BuildChip(title: style.name, selected: style.id == picked, identifier: "build-style-\(style.id)") {
                            store.act { (e: inout GameEngine) in e.setBuildStyle(plot: ref, style: style.id) }
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            if let style = styles.first(where: { $0.id == picked }), let cap = style.floorsMax {
                BuildNote(text: "\(style.name) ends at \(cap) floors.")
            }
        }
    }
}
