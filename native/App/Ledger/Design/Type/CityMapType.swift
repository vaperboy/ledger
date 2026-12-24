import UIKit

enum CityMapType {
    private static let wghtAxis = 2003265652

    static func font(size: CGFloat, weight: CGFloat) -> UIFont {
        let name = "Overpass-Regular"
        guard UIFont(name: name, size: size) != nil else { return UIFont.systemFont(ofSize: size, weight: weight >= 700 ? .bold : .medium) }
        let axes: [Int: CGFloat] = [wghtAxis: weight]
        let descriptor = UIFontDescriptor(fontAttributes: [.name: name, UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): axes])
        return UIFont(descriptor: descriptor, size: size)
    }
}
