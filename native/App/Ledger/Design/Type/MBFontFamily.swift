import CoreGraphics

enum MBFontFamily: String, CaseIterable, Sendable {
    case game, system, schibsted, figtree, plexSans, plexMono, bodoni, jost, sourceSerif, barlow, bricolage, jetBrains, overpass, barlowText

    func postScriptName(weight: CGFloat) -> String? {
        switch self {
        case .game: return MBFont.postScriptName
        case .system: return nil
        case .schibsted: return "SchibstedGrotesk-Regular"
        case .figtree: return "Figtree-Light"
        case .plexSans: return "IBMPlexSans-Regular"
        case .plexMono: return "IBMPlexMono-Medium"
        case .bodoni: return "BodoniModa-Regular"
        case .jost: return "Jost-Regular"
        case .sourceSerif: return "SourceSerif4Roman-Regular"
        case .barlow: return weight >= 750 ? "BarlowCondensed-ExtraBold" : "BarlowCondensed-Bold"
        case .bricolage: return "BricolageGrotesque-96ptExtraBold"
        case .jetBrains: return "JetBrainsMono-Regular"
        case .overpass: return "Overpass-Regular"
        case .barlowText: return MBFontFamily.barlowFace(weight)
        }
    }

    private static func barlowFace(_ weight: CGFloat) -> String {
        if weight >= 650 { return "Barlow-Bold" }
        if weight >= 550 { return "Barlow-SemiBold" }
        return weight >= 450 ? "Barlow-Medium" : "Barlow-Regular"
    }

    var isVariable: Bool {
        switch self {
        case .system, .plexMono, .barlow, .barlowText: return false
        default: return true
        }
    }

    var hasOpticalSize: Bool {
        switch self {
        case .bodoni, .sourceSerif, .bricolage: return true
        default: return false
        }
    }

    func drawn(weight: CGFloat) -> CGFloat {
        self == .bodoni ? min(weight, 500) : weight
    }
}

struct MBLookFonts: Equatable, Sendable {
    var title: MBFontFamily
    var body: MBFontFamily
    var figure: MBFontFamily

    init(title: MBFontFamily, body: MBFontFamily, figure: MBFontFamily) {
        self.title = title
        self.body = body
        self.figure = figure
    }

    init(_ all: MBFontFamily) {
        self.init(title: all, body: all, figure: all)
    }

    func family(for role: MBTextRole) -> MBFontFamily {
        if role.isFigure { return figure }
        return role.isTitle ? title : body
    }
}
