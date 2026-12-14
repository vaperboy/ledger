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
        }
    }

    var isStuck: Bool {
        switch self {
        case .noRecipe, .noMachines, .noWorkers, .noInputs, .noStorage: return true
        case .machines, .workers, .inputs, .storage: return false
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

struct BuildHoldFooter: View {
    var title: String
    var doneTitle: String
    var whyNot: String?
    var action: () -> Void

    var body: some View {
        VStack(spacing: MB.Space.s) {
            if let whyNot {
                Text(whyNot)
                    .mbText(.caption, color: MB.caution)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("build-why-not")
            }
            MBConfirmButton(title: title, doneTitle: doneTitle, action: action).direct()
                .disabled(whyNot != nil)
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

struct BuildPropertyRow: View {
    var icon: MBIcon
    var title: String
    var subtitle: String
    var figure: String
    var note: String
    var progress: Double?
    var warning: Bool
    var identifier: String
    var route: NavRoute
    @Environment(GameStore.self) private var store

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            store.push(route)
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: MB.Space.m) {
                    MBIconView(icon, size: MB.Icon.l, color: warning ? MB.caution : MB.brass)
                        .frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(title).mbText(.name, color: MB.ink).lineLimit(2)
                        Text(subtitle).mbText(.caption, color: warning ? MB.caution : MB.inkSoft).lineLimit(2)
                    }
                    Spacer(minLength: MB.Space.xs)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(figure).mbText(.rowFigure, color: MB.inkBright).lineLimit(1).minimumScaleFactor(0.6)
                        if !note.isEmpty { Text(note).mbText(.micro, color: MB.inkSoft).lineLimit(1) }
                    }
                }
                if let progress { MBProgressBar(fraction: progress, tint: warning ? MB.caution : MB.brass) }
            }
            .padding(.horizontal, MB.Space.m)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.row, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

struct BuildPanel<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.vertical, MB.Space.xs)
            .frame(maxWidth: .infinity)
            .mbGlassPanel(radius: MB.Radius.card)
    }
}

struct BuildRowDivider: View {
    var body: some View {
        MBHairline().padding(.leading, MBRowMetrics.separatorInset + MB.Space.m)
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
