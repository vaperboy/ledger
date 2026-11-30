import SwiftUI
import UIKit

extension MB {
    enum Space {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let gutter: CGFloat = 10
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let page: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
        static let touch: CGFloat = 44
        /// Bottom inset a screen leaves for the tab bar, on top of the safe area.
        static let tabBarClearance: CGFloat = 86
    }

    /// Corner radii, all drawn `.continuous`; a pill is a `Capsule()`, not a token.
    enum Radius {
        static let card: CGFloat = 26
        static let stage: CGFloat = 34
        static let well: CGFloat = 20
        static let control: CGFloat = 14
        static let thumb: CGFloat = 11
        static let slot: CGFloat = 7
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
        static let s: CGFloat = 16
        static let m: CGFloat = 22
        static let l: CGFloat = 28
    }

    static var windowInsets: UIEdgeInsets {
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene: UIWindowScene? = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        return scene?.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets ?? .zero
    }
}
