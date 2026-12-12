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

    private static func scaled(_ base: UIFont, _ style: UIFont.TextStyle, _ type: DynamicTypeSize) -> UIFont {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(type))
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base, compatibleWith: traits)
    }

    @MainActor static func uiFont(_ role: MBTextRole, _ type: DynamicTypeSize) -> UIFont {
        let key = "\(role)|\(type)"
        if let hit = cache[key] { return hit }
        let f = scaled(make(size: role.size, weight: role.weight, figure: role.isFigure), role.uiTextStyle, type)
        cache[key] = f
        return f
    }

    @MainActor static func font(_ role: MBTextRole, _ type: DynamicTypeSize) -> Font {
        Font(uiFont(role, type))
    }

    @MainActor static func custom(size: CGFloat, weight: CGFloat, figure: Bool,
                                  relativeTo style: UIFont.TextStyle, type: DynamicTypeSize) -> Font {
        let key = "\(size)|\(weight)|\(figure)|\(style.rawValue)|\(type)"
        if let hit = cache[key] { return Font(hit) }
        let f = scaled(make(size: size, weight: size < 24 ? max(weight, 500) : weight, figure: figure), style, type)
        cache[key] = f
        return Font(f)
    }

    @MainActor static func fixed(size: CGFloat, weight: CGFloat) -> Font {
        let key = "fixed|\(size)|\(weight)"
        if let hit = cache[key] { return Font(hit) }
        let f = make(size: size, weight: weight, figure: false)
        cache[key] = f
        return Font(f)
    }

    static func checkInstalled() {
        #if DEBUG
        assert(UIFont(name: postScriptName, size: 12) != nil, "Plus Jakarta Sans is not registered")
        #endif
    }
}
