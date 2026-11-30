import SwiftUI
import UIKit

extension MB {
    enum Space {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let gutter: CGFloat = 12
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let page: CGFloat = 20
        static let xl: CGFloat = 32
        static let xxl: CGFloat = 40
        static let touch: CGFloat = 44
        static let row: CGFloat = 52
        /// Bottom inset a screen leaves for the tab bar, on top of the safe area.
        static let tabBarClearance: CGFloat = 80
    }

    /// Corner radii, all drawn `.continuous`; a pill is a `Capsule()`, not a token.
    enum Radius {
        static let card: CGFloat = 18
        static let stage: CGFloat = 26
        static let well: CGFloat = 14
        static let control: CGFloat = 12
        static let thumb: CGFloat = 9
        static let slot: CGFloat = 6
        static let tick: CGFloat = 4
    }

    enum Stroke {
        static let hair: CGFloat = 1
        static let rim: CGFloat = 2
        static let gauge: CGFloat = 4
        static let chart: CGFloat = 2.2
        static let spark: CGFloat = 1.6
        static let icon: CGFloat = 1.6
        static let thread: CGFloat = 1.8
    }

    enum Icon {
        static let s: CGFloat = 14
        static let m: CGFloat = 18
        static let l: CGFloat = 22
    }

    static var windowInsets: UIEdgeInsets {
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene: UIWindowScene? = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        return scene?.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets ?? .zero
    }
}
