import SwiftUI
import UIKit

enum MBFont {
    static let postScriptName = "PlusJakartaSans-Regular"
    private static let wghtAxis = 2003265652

    @MainActor private static var cache: [String: UIFont] = [:]

    static func scaledSize(_ role: MBTextRole, _ type: DynamicTypeSize) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(type))
        return UIFontMetrics(forTextStyle: role.uiTextStyle).scaledValue(for: role.size, compatibleWith: traits)
    }

    private static let opszAxis = 1869640570

    private static func systemWeight(_ weight: CGFloat) -> UIFont.Weight {
        switch weight {
        case ..<350: return .light
        case ..<450: return .regular
        case ..<550: return .medium
        case ..<650: return .semibold
        case ..<750: return .bold
        default: return .heavy
        }
    }

    private static func make(size: CGFloat, weight: CGFloat, figure: Bool, family: MBFontFamily) -> UIFont {
        var features: [[UIFontDescriptor.FeatureKey: Int]] = []
        if figure {
            features = [[UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
                         UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector]]
        }
        let drawn: CGFloat = family.drawn(weight: weight)
        guard let name = family.postScriptName(weight: drawn) else {
            let system: UIFont = UIFont.systemFont(ofSize: size, weight: systemWeight(drawn))
            return figure ? UIFont(descriptor: system.fontDescriptor.addingAttributes([.featureSettings: features]), size: size) : system
        }
        if family != .game && UIFont(name: name, size: size) == nil {
            return make(size: size, weight: weight, figure: figure, family: .game)
        }
        var attributes: [UIFontDescriptor.AttributeName: Any] = [.name: name]
        if family.isVariable {
            var axes: [Int: CGFloat] = [wghtAxis: drawn]
            if family.hasOpticalSize { axes[opszAxis] = size }
            attributes[UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)] = axes
        }
        if figure { attributes[.featureSettings] = features }
        return UIFont(descriptor: UIFontDescriptor(fontAttributes: attributes), size: size)
    }

    private static func scaled(_ base: UIFont, _ style: UIFont.TextStyle, _ type: DynamicTypeSize) -> UIFont {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(type))
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base, compatibleWith: traits)
    }

    @MainActor static func width(_ text: String, size: CGFloat, weight: CGFloat) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: make(size: size, weight: weight, figure: false, family: .game)]).width
    }

    @MainActor static func uiFont(_ role: MBTextRole, _ type: DynamicTypeSize, family: MBFontFamily = .game) -> UIFont {
        let key = "\(family.rawValue)|\(role)|\(type)"
        if let hit = cache[key] { return hit }
        let f = scaled(make(size: role.size, weight: role.weight, figure: role.isFigure, family: family), role.uiTextStyle, type)
        cache[key] = f
        return f
    }

    @MainActor static func font(_ role: MBTextRole, _ type: DynamicTypeSize, family: MBFontFamily = .game) -> Font {
        Font(uiFont(role, type, family: family))
    }

    @MainActor static func custom(size: CGFloat, weight: CGFloat, figure: Bool,
                                  relativeTo style: UIFont.TextStyle, type: DynamicTypeSize, family: MBFontFamily = .game) -> Font {
        let key = "\(family.rawValue)|\(size)|\(weight)|\(figure)|\(style.rawValue)|\(type)"
        if let hit = cache[key] { return Font(hit) }
        let f = scaled(make(size: size, weight: size < 24 ? max(weight, 400) : weight, figure: figure, family: family), style, type)
        cache[key] = f
        return Font(f)
    }

    @MainActor static func fixed(size: CGFloat, weight: CGFloat) -> Font {
        let key = "fixed|\(size)|\(weight)"
        if let hit = cache[key] { return Font(hit) }
        let f = make(size: size, weight: weight, figure: false, family: .game)
        cache[key] = f
        return Font(f)
    }

    static func classic(size: CGFloat) -> Font { Font.custom("Georgia-Bold", fixedSize: size) }

    static func hand(size: CGFloat) -> Font { Font.custom("Noteworthy-Bold", fixedSize: size) }

    static func checkInstalled() {
        #if DEBUG
        assert(UIFont(name: postScriptName, size: 12) != nil, "Plus Jakarta Sans is not registered")
        #endif
    }
}
