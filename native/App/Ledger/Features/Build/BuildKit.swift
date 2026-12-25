import Countries
import SwiftUI
import GameCore
import Property
import Production
import Simulation

extension BuildingKind {
    var title: String {
        switch self {
        case .dataCentre: return "Data centre"
        default: return rawValue.capitalized
        }
    }

    var icon: MBIcon {
        switch self {
        case .house, .apartments, .mansion: return .home
        case .hotel: return .bed
        case .casino: return .diamond
        case .restaurant: return .cafe
        case .factory: return .factory
        case .warehouse: return .truck
        case .farm: return .sun
        case .shop: return .storefront
        case .office, .parking: return .building
        case .dataCentre: return .laptop
        }
    }
}

extension BuildingUsage {
    var title: String {
        switch self {
        case .business(_, let name): return "Used by \(name)"
        case .townTenants: return "Rented to the town"
        case .empty: return "Empty"
        case .livedIn: return "You live here"
        case .rentedToPlayer: return "Rented to a player"
        }
    }
}

extension ProductionLimit {
    var title: String {
        switch self {
        case .noRecipe: return "No recipe chosen"
        case .noMachines: return "Needs a working machine"
        case .noWorkers: return "Needs more workers"
        case .noInputs: return "Waiting for inputs"
        case .noStorage: return "Storage is full"
        case .machines: return "Limited by machines"
        case .workers: return "Limited by workers"
        case .inputs: return "Limited by inputs"
        case .storage: return "Limited by storage"
        case .demand: return "Limited by demand"
        }
    }

    var isStuck: Bool {
        switch self {
        case .noRecipe, .noMachines, .noWorkers, .noInputs, .noStorage: return true
        case .machines, .workers, .inputs, .storage, .demand: return false
        }
    }
}

extension ProductionMachineKind {
    var title: String {
        switch self {
        case .wireDrawer: return "Wire drawer"
        case .assemblyLine: return "Assembly line"
        default: return rawValue.capitalized
        }
    }
}

extension BuildProjectRead {
    var statusText: String {
        switch wait {
        case .permit: return "Waiting for the permit, \(permitWeeksLeft) \(permitWeeksLeft == 1 ? "week" : "weeks")"
        case .materials: return "Waiting for materials"
        case .crew: return "Needs a builder crew"
        case .none: return "Building"
        }
    }

    var weeksText: String { weeksLeft == 1 ? "1 week left" : "\(weeksLeft) weeks left" }
}

extension GameStore {
    @discardableResult
    func buildAction<T>(_ done: String, _ body: (inout GameEngine) -> Result<T, BuildRefusal>, then: (T) -> Void = { (_: T) in }) -> Bool {
        guard let result = act(body) else { return false }
        switch result {
        case .success(let value):
            MBHaptics.play(.sealThud)
            show(done, tone: "good")
            then(value)
            return true
        case .failure(let why):
            MBHaptics.play(.refuse)
            show(why.message, tone: "warn")
            return false
        }
    }
}

struct BuildSection<Content: View>: View {
    var title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.overline, color: MB.inkFaint).padding(.horizontal, MB.Space.xxs)
            VStack(alignment: .leading, spacing: MB.Space.s) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MB.Space.l)
                .mbGlassPanel(radius: MB.Radius.card)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BuildFigureLine: View {
    var label: String
    var value: String
    var tint: Color = MB.ink

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).mbText(.body, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.rowFigure, color: tint).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

extension BuildBuildingRead {
    var unitLabel: String {
        switch unitName {
        case "squareMetres": return "m\u{00B2}"
        case "parkingSpaces": return "parking spaces"
        default: return unitName
        }
    }

    var unitCountText: String { "\(units) \(units == 1 ? unitSingular : unitLabel)" }

    var unitSingular: String {
        switch unitName {
        case "squareMetres": return "m\u{00B2}"
        case "parkingSpaces": return "parking space"
        case "homes": return "home"
        case "rooms": return "room"
        case "racks": return "rack"
        default: return unitName
        }
    }
}

extension Double {
    var buildQuantity: String { formatted(.number.precision(.fractionLength(0...1))) }
}

extension BuildBuildingRead {
    var conditionText: String { Figures.percentPoints(Double(Int(saturating: condition.rounded())), decimals: 0) }
    var finishText: String { BuildText.finish(luxury) }
}

enum BuildText {
    static let longestFullAmount = 11

    static func money(_ value: Double, _ currency: Currency) -> String {
        let full: String = currency.amount(value)
        return full.count > longestFullAmount ? currency.compact(value) : full
    }

    static func finish(_ luxury: Int) -> String {
        luxury <= 1 ? "Basic" : (luxury == 2 ? "Comfort" : "Luxury")
    }

    static func size(_ squareMetres: Double) -> String { "\(Int(saturating: squareMetres.rounded())) m\u{00B2}" }

    static func weeks(_ count: Int) -> String { count == 1 ? "1 week" : "\(count) weeks" }

    static func months(days: Int) -> Int { max(1, Int((Double(days) / 30.4).rounded())) }

    static func monthsText(_ count: Int) -> String { count == 1 ? "1 month" : "\(count) months" }

    static func floors(_ count: Int) -> String { count == 1 ? "1 floor" : "\(count) floors" }

    static func floorRange(_ low: Int, _ high: Int) -> String { high > low ? "\(low) to \(high) floors" : floors(low) }

    static func unitTitle(_ unit: String?) -> String {
        switch unit {
        case "homes": return "Homes"
        case "rooms": return "Rooms"
        case "racks": return "Racks"
        case "parkingSpaces": return "Spaces"
        default: return "Floor space"
        }
    }

    static func room(_ count: Int, unit: String?) -> String {
        unit == nil || unit == "squareMetres" ? "\(count) m\u{00B2}" : "\(count)"
    }

    static func day(_ contractDay: Int) -> String { GameCalendar.dateString(week: contractDay / 7, dayOffset: contractDay % 7) }
}

extension GameStore {
    func buildMoney(_ value: Double) -> String {
        engine.map { (e: GameEngine) -> String in BuildText.money(value, e.homeCurrency) } ?? String(Int(saturating: value))
    }
}

struct BuildPageModifier: ViewModifier {
    var print: Bool

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { if print { MBPrintGround() } }
            .mbAppPage()
    }
}

extension View {
    func buildPage(print: Bool = false) -> some View { modifier(BuildPageModifier(print: print)) }
}

struct BuildHeader: View {
    var title: String
    var trailing: String = ""
    var place: String = "Map"
    var subtitle: String = ""

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            MBAppBack()
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .mbFace(16, 800, MB.ink, .title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                if !subtitle.isEmpty { Text(subtitle).mbFace(12, 500, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.8) }
            }
            Spacer(minLength: MB.Space.s)
            if !trailing.isEmpty { Text(trailing).mbFace(13, 500, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7) }
            MBAppTools(place: place)
        }
        .mbHeaderRow(inset: MB.Space.s)
    }
}

enum BuildButtonKind { case main, outline }

struct BuildButtonStyle: ButtonStyle {
    var kind: BuildButtonKind = .main

    func makeBody(configuration: Configuration) -> some View {
        BuildButtonFace(configuration: configuration, kind: kind)
    }
}

private struct BuildButtonFace: View {
    let configuration: ButtonStyleConfiguration
    let kind: BuildButtonKind
    @Environment(\.mbPalette) private var palette
    @Environment(\.isEnabled) private var enabled

    private var accent: Color { palette.player?.accent ?? palette.look.accent }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: palette.look.radii.button, style: .continuous)
        configuration.label
            .mbFace(14, 700, kind == .main ? MB.brassInk : MB.brass)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, MB.Space.l)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(shape.fill(kind == .main ? accent : Color.clear))
            .overlay(shape.strokeBorder(accent, lineWidth: kind == .main ? 0 : MB.Stroke.rim))
            .opacity(enabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
            .contentShape(shape)
    }
}

struct BuildNote: View {
    var text: String
    var color: Color = MB.inkSoft

    var body: some View {
        Text(text)
            .mbFace(13, 500, color)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BuildLine: View {
    var label: String
    var value: String
    var tint: Color = MB.ink
    var ruled = true
    var mark: ClockMark? = nil
    @Environment(\.mbPalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                if let mark { ClockMarkView(mark: mark) }
                Text(label).mbFace(13, 500, MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(value).mbFace(13, 700, tint).multilineTextAlignment(.trailing).lineLimit(2).minimumScaleFactor(0.6)
            }
            .frame(minHeight: MB.Space.touch)
            if ruled { Rectangle().fill(palette.hair).frame(height: MB.Stroke.hair) }
        }
        .accessibilityElement(children: .combine)
    }
}

struct BuildChip: View {
    var title: String
    var selected: Bool
    var identifier: String
    var action: () -> Void
    @Environment(\.mbPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: palette.look.radii.segment, style: .continuous)
        let inverted: Bool = palette.player == nil && !palette.look.isLight
        let accent: Color = palette.player?.accent ?? palette.look.accent
        let fill: Color = selected ? (inverted ? palette.look.ink : accent) : (inverted ? Color.clear : palette.surface)
        let chosen: Color = palette.player == nil ? (inverted ? palette.look.ground : palette.look.onAccent) : MB.brassInk
        Button {
            MBHaptics.play(.select)
            action()
        } label: {
            Text(title)
                .mbFace(13, 700, selected ? chosen : MB.ink)
                .lineLimit(1)
                .padding(.horizontal, MB.Space.page)
                .frame(minHeight: MB.Space.touch)
                .background(shape.fill(fill))
                .overlay(shape.strokeBorder(selected ? Color.clear : palette.edge, lineWidth: MB.Stroke.hair))
                .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

struct BuildSquareButton: View {
    var icon: MBIcon
    var label: String
    var identifier: String
    var action: () -> Void
    @Environment(\.mbPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: palette.look.radii.control, style: .continuous)
        Button {
            MBHaptics.play(.select)
            action()
        } label: {
            MBIconView(icon, size: MB.Icon.l, color: MB.ink)
                .frame(width: 48, height: 48)
                .background(shape.fill(palette.look.isLight ? palette.surface : Color.clear))
                .overlay(shape.strokeBorder(palette.edge, lineWidth: MB.Stroke.hair))
                .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

struct BuildReveal: ViewModifier {
    var edge: Edge = .bottom
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .mask {
                Rectangle()
                    .scaleEffect(x: edge == .leading && !(shown || reduceMotion) ? 0 : 1,
                                 y: edge == .bottom && !(shown || reduceMotion) ? 0 : 1,
                                 anchor: edge == .leading ? .leading : .bottom)
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(MBMotion.enter) { shown = true }
            }
    }
}

struct BuildFloatingBack: View {
    static let arrow = MB.mapArrow
    static let plate = MB.mapPlate

    var body: some View {
        MBAppBack(color: Self.arrow)
            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(Self.plate))
            .mbMapShadow()
            .padding(.horizontal, MB.Space.page)
            .padding(.top, MB.Space.s)
    }
}

struct BuildWayRow: View {
    var icon: MBIcon
    var title: String
    var detail: String
    var value: String
    var main = false
    var identifier: String
    var action: () -> Void
    @Environment(\.mbPalette) private var palette
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        let ink: Color = main ? MB.brassInk : MB.ink
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: MB.Space.page) {
                MBIconView(icon, size: MB.Icon.l, color: ink)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbFace(15, 700, ink)
                    Text(detail).mbFace(12, 500, ink).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                Text(value).mbFace(13, 700, ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
            .background(shape.fill(main ? palette.look.accent : palette.surface))
            .opacity(enabled ? 1 : 0.5)
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

extension GameStore {
    var buildOverviewNow: BuildOverview? { memo("build.overview") { (e: GameEngine) -> BuildOverview in e.buildOverview() } }

    func buildPlotNow(_ id: Int) -> BuildPlotRead? { buildOverviewNow?.plots.first { (p: BuildPlotRead) -> Bool in p.id == id } }

    func buildBuildingNow(_ id: Int) -> BuildBuildingRead? {
        memo("build.building.\(id)") { (e: GameEngine) -> BuildBuildingRead? in e.buildBuilding(id) } ?? nil
    }

    func buildProjectNow(_ id: Int) -> BuildProjectRead? {
        memo("build.project.\(id)") { (e: GameEngine) -> BuildProjectRead? in e.buildProject(id) } ?? nil
    }
}
