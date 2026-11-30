import SwiftUI
import UIKit

/// Plus Jakarta Sans as one variable font; every size follows Dynamic Type and every figure is tabular.
enum MBFont {
    static let postScriptName = "PlusJakartaSans-Regular"
    private static let wghtAxis = 2003265652            // 'wght'

    @MainActor private static var cache: [String: UIFont] = [:]

    /// Scaled size comes from UIFontMetrics so custom sizes follow Dynamic Type.
    static func scaledSize(_ role: MBTextRole, _ type: DynamicTypeSize) -> CGFloat {
        let capped = min(type, role.maxDynamicType)
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(capped))
        return UIFontMetrics(forTextStyle: role.uiTextStyle).scaledValue(for: role.size, compatibleWith: traits)
    }

    private static func make(size: CGFloat, weight: CGFloat, figure: Bool) -> UIFont {
        var attributes: [UIFontDescriptor.AttributeName: Any] = [
            .name: postScriptName,
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [wghtAxis: weight]
        ]
        if figure {
            attributes[.featureSettings] = [[UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
                                             UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector]]
        }
        return UIFont(descriptor: UIFontDescriptor(fontAttributes: attributes), size: size)
    }

    @MainActor static func uiFont(_ role: MBTextRole, _ type: DynamicTypeSize) -> UIFont {
        let key = "\(role)|\(type)"
        if let hit = cache[key] { return hit }
        let f = make(size: scaledSize(role, type), weight: role.weight, figure: role.isFigure)
        cache[key] = f
        return f
    }

    @MainActor static func font(_ role: MBTextRole, _ type: DynamicTypeSize) -> Font {
        Font(uiFont(role, type))
    }

    /// A raw-size font that still scales with Dynamic Type (capped at accessibility3). Light only from 24 pt up.
    @MainActor static func custom(size: CGFloat, weight: CGFloat, figure: Bool,
                                  relativeTo style: UIFont.TextStyle, type: DynamicTypeSize) -> Font {
        let key = "\(size)|\(weight)|\(figure)|\(style.rawValue)|\(type)"
        if let hit = cache[key] { return Font(hit) }
        let capped = min(type, .accessibility3)
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(capped))
        let scaled = UIFontMetrics(forTextStyle: style).scaledValue(for: size, compatibleWith: traits)
        let f = make(size: scaled, weight: size < 24 ? max(weight, 400) : weight, figure: figure)
        cache[key] = f
        return Font(f)
    }

    static func checkInstalled() {
        #if DEBUG
        assert(UIFont(name: postScriptName, size: 12) != nil, "Plus Jakarta Sans is not registered")
        #endif
    }
}
