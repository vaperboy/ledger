import SwiftUI
import UIKit

enum Theme {
    /// Old colour names, each forwarded to its Midnight Brass token until its call sites move to MB.
    static let page = MB.ground
    static let pageLift = MB.ground
    static let surface = MB.cardTop
    static let surfaceRaised = MB.chromeTop
    static let inset = MB.well
    static let line = MB.hair
    static let lineStrong = MB.hairStrong
    static let ink = MB.ink
    static let inkSoft = MB.inkSoft
    static let inkFaint = MB.inkFaint
    static let accent = MB.brass
    static let accentInk = MB.brassInk
    static let accentWash = MB.selectedTop
    static let gain = MB.gain
    static let loss = MB.loss
    static let warn = MB.caution
    static let alert = MB.loss
    static let focus = MB.brassHi
    static let scrim = MB.scrim
    static let slateBlue = MB.info
    static let roseGold = MB.brass

    static let walnut = page
    static let leather = page
    static let walnutRaised = surfaceRaised
    static let surfaceTable = surface
    static let glass = surfaceRaised
    static let pill = inset
    static let pillOn = accentWash
    static let hairline = line
    static let border = line
    static let divider = line
    static let tableLine = line
    static let borderStrong = lineStrong
    static let ivory = ink
    static let cream = ink
    static let ivoryMuted = inkSoft
    static let ivoryFaint = inkFaint
    static let ivoryDim = inkFaint
    static let gold = accent
    static let goldDeep = MB.lit4
    static let goldLight = MB.brassPale
    static let onGold = accentInk
    static let caution = warn
    static let goldWash = accentWash
    static let goldSelected = accentWash
    static let goldGradient = MB.litBrass
    static let background = LinearGradient(colors: [MB.ground, MB.ground], startPoint: .top, endPoint: .bottom)

    enum Space {
        static let xxs: CGFloat = MB.Space.xxs, xs: CGFloat = MB.Space.xs, s: CGFloat = MB.Space.s, m: CGFloat = MB.Space.m
        static let l: CGFloat = MB.Space.l, xl: CGFloat = MB.Space.xl, xxl: CGFloat = MB.Space.xxl
        static let page: CGFloat = MB.Space.page
        static let margin: CGFloat = MB.Space.page
    }
    enum Radius {
        static let small: CGFloat = MB.Radius.thumb, s: CGFloat = MB.Radius.thumb, m: CGFloat = MB.Radius.thumb, table: CGFloat = MB.Radius.thumb
        static let medium: CGFloat = MB.Radius.control, l: CGFloat = MB.Radius.control, row: CGFloat = MB.Radius.control, appIcon: CGFloat = MB.Radius.control
        static let large: CGFloat = MB.Radius.well, hero: CGFloat = MB.Radius.well
        static let card: CGFloat = MB.Radius.card
    }
    enum Icon {
        static let small: CGFloat = MB.Icon.s, medium: CGFloat = MB.Icon.m, large: CGFloat = MB.Icon.l
        static let stroke: CGFloat = MB.Stroke.icon
    }

    enum Elevation { case flat, raised }
    enum Shadow { static let color = Color.black.opacity(0.32); static let radius: CGFloat = 16; static let y: CGFloat = 8 }

    static func tone(_ name: String) -> Color {
        switch name { case "good": return gain; case "bad": return loss; case "warn": return warn; default: return inkSoft }
    }
    static func change(_ v: Double) -> Color { v > 0.0000001 ? gain : v < -0.0000001 ? loss : inkSoft }

    static var windowInsets: UIEdgeInsets { MB.windowInsets }
}

extension Color {
    func inPalette(_ p: OutsidePalette) -> Color {
        if self == Theme.ivory { return p.ink }
        if self == Theme.ivoryMuted { return p.inkSoft }
        if self == Theme.ivoryFaint { return p.inkFaint }
        if self == Theme.ivoryDim { return p.inkDim }
        if self == Theme.gold { return p.accent }
        if self == Theme.gain { return p.gain }
        if self == Theme.loss { return p.loss }
        if self == Theme.caution { return p.caution }
        if self == Theme.line { return p.hairline }
        if self == Theme.lineStrong { return p.lineStrong }
        return self
    }
}

enum TextStep {
    case display
    case title
    case figure
    case headline
    case body
    case caption
    case label

    var role: MBTextRole {
        switch self {
        case .display: return .heroFigure
        case .title: return .screenTitle
        case .figure: return .cardFigure
        case .headline: return .name
        case .body: return .body
        case .caption, .label: return .caption
        }
    }

    var size: CGFloat { role.size }

    var relativeTo: Font.TextStyle {
        switch self {
        case .display: return .largeTitle
        case .title: return .title2
        case .figure: return .title3
        case .headline: return .subheadline
        case .body: return .body
        case .caption: return .caption
        case .label: return .caption2
        }
    }

    var weight: Font.Weight {
        switch role.weight {
        case ..<350: return .light
        case ..<450: return .regular
        case ..<550: return .medium
        case ..<650: return .semibold
        case ..<750: return .bold
        default: return .heavy
        }
    }

    var design: Font.Design { .default }

    var isNumeric: Bool { self == .display || self == .figure }
    var tracking: CGFloat { role.tracking * role.size }

    func ink(_ p: OutsidePalette) -> Color {
        switch self {
        case .caption: return p.inkSoft
        case .label: return p.inkSoft
        default: return p.ink
        }
    }

    @MainActor var fixedFont: Font { font(size: size, numeric: isNumeric, weight: nil) }

    /// The variable-font weight axis value for a SwiftUI weight.
    static func weightNumber(_ w: Font.Weight) -> CGFloat {
        switch w {
        case .ultraLight, .thin, .light: return 300
        case .regular: return 400
        case .medium: return 500
        case .semibold: return 600
        case .bold: return 700
        default: return 800
        }
    }

    @MainActor func font(size s: CGFloat, numeric: Bool, weight w: Font.Weight?, type: DynamicTypeSize = .large) -> Font {
        let number: CGFloat = Self.weightNumber(w ?? weight)
        return MBFont.custom(size: max(11, s), weight: number, figure: numeric || isNumeric, relativeTo: uiTextStyle, type: type)
    }
}

extension TextStep {
    var uiTextStyle: UIFont.TextStyle {
        switch self {
        case .display: return .largeTitle
        case .title: return .title2
        case .figure: return .title3
        case .headline: return .subheadline
        case .body: return .body
        case .caption: return .caption1
        case .label: return .caption2
        }
    }

    func scaledSize(_ dynamicType: DynamicTypeSize? = nil) -> CGFloat {
        let metrics = UIFontMetrics(forTextStyle: uiTextStyle)
        guard let dynamicType else { return metrics.scaledValue(for: size) }
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicType))
        return metrics.scaledValue(for: size, compatibleWith: traits)
    }

    @MainActor func scaledFont(_ dynamicType: DynamicTypeSize? = nil, numeric: Bool = false, weight: Font.Weight? = nil) -> Font {
        font(size: scaledSize(dynamicType), numeric: numeric, weight: weight)
    }
}

extension Font {
    @MainActor static func step(_ step: TextStep, dynamicType: DynamicTypeSize? = nil, numeric: Bool = false, weight: Font.Weight? = nil) -> Font {
        step.scaledFont(dynamicType, numeric: numeric, weight: weight)
    }
}

struct TextStepStyle: ViewModifier {
    var step: TextStep
    var tint: Color?
    var numeric: Bool
    var weight: Font.Weight?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.outsidePalette) private var P
    @Environment(\.containerInk) private var containerInk

    init(step: TextStep, tint: Color? = nil, numeric: Bool = false, weight: Font.Weight? = nil) {
        self.step = step
        self.tint = tint
        self.numeric = numeric
        self.weight = weight
    }

    func body(content: Content) -> some View {
        let color: Color = containerInk ?? tint.map { (c: Color) -> Color in c.inPalette(P) } ?? step.ink(P)
        return content
            .font(step.font(size: TextStepSizes.size(step, typeSize), numeric: numeric, weight: weight, type: typeSize))
            .tracking(step.tracking)
            .textCase(nil)
            .foregroundStyle(color)
    }
}

enum TextStepSizes {
    private struct Key: Hashable { var step: TextStep; var size: DynamicTypeSize }
    private static var table: [Key: CGFloat] = [:]

    static func size(_ step: TextStep, _ typeSize: DynamicTypeSize) -> CGFloat {
        let k = Key(step: step, size: typeSize)
        if let v = table[k] { return v }
        let v: CGFloat = step.scaledSize(typeSize)
        table[k] = v
        return v
    }
}

private struct ContainerInkKey: EnvironmentKey { static let defaultValue: Color? = nil }
extension EnvironmentValues {
    var containerInk: Color? {
        get { self[ContainerInkKey.self] }
        set { self[ContainerInkKey.self] = newValue }
    }
}

extension View {
    func textStyle(_ step: TextStep, tint: Color? = nil, numeric: Bool = false, weight: Font.Weight? = nil) -> some View {
        modifier(TextStepStyle(step: step, tint: tint, numeric: numeric, weight: weight))
    }

    func containerInk(_ ink: Color) -> some View {
        environment(\.containerInk, ink).foregroundStyle(ink)
    }

    /// Raised surfaces are drawn flat: a soft shadow over a whole card is an offscreen pass on every frame.
    /// Surfaces already separate from the page by their fill and hairline.
    func elevation(_ level: Theme.Elevation) -> some View { self }
}

@MainActor extension Font {
    static func figure(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        MBFont.custom(size: size, weight: TextStep.weightNumber(weight), figure: true, relativeTo: .body, type: .large)
    }
    static func hero(_ size: CGFloat) -> Font { MBFont.custom(size: size, weight: 300, figure: true, relativeTo: .largeTitle, type: .large) }
    static func serifTitle(_ size: CGFloat) -> Font { MBFont.custom(size: size, weight: 600, figure: false, relativeTo: .title3, type: .large) }
    static var heading: Font { MBFont.custom(size: 14, weight: 700, figure: false, relativeTo: .subheadline, type: .large) }
    static var label: Font { MBFont.custom(size: 12, weight: 500, figure: false, relativeTo: .caption1, type: .large) }
    static var bodyText: Font { MBFont.custom(size: 15, weight: 400, figure: false, relativeTo: .body, type: .large) }
    static var caps: Font { MBFont.custom(size: 11, weight: 600, figure: false, relativeTo: .caption2, type: .large) }
}

extension View {
    func capsLabel(_ tint: Color? = nil) -> some View {
        modifier(CapsLabelStyle(tint: tint))
    }
}

struct CapsLabelStyle: ViewModifier {
    var tint: Color?
    func body(content: Content) -> some View {
        content.textStyle(.label, tint: tint)
    }
}

struct Hairline: View {
    @Environment(\.outsidePalette) private var palette
    var body: some View { Rectangle().fill(palette.hairline).frame(height: MB.Stroke.hair) }
}
