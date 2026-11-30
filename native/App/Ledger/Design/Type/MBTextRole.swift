import SwiftUI
import UIKit

/// The game's nineteen text roles: size, weight, tracking, line height and how each scales with Dynamic Type.
enum MBTextRole: CaseIterable {
    case displayFigure, heroFigure, bigFigure, cardFigure, rowFigure, smallFigure
    case momentTitle, screenTitle, cardTitle, name, body, bodyStrong
    case caption, micro, overline, buttonL, button, buttonS, pill

    var size: CGFloat {
        switch self {
        case .displayFigure: return 40
        case .heroFigure: return 30
        case .bigFigure: return 24
        case .cardFigure: return 18
        case .rowFigure: return 15
        case .smallFigure: return 12
        case .momentTitle: return 26
        case .screenTitle: return 17
        case .cardTitle: return 15
        case .name: return 13
        case .body: return 13
        case .bodyStrong: return 13
        case .caption: return 12
        case .micro: return 11
        case .overline: return 11
        case .buttonL: return 15
        case .button: return 13
        case .buttonS: return 12
        case .pill: return 11
        }
    }

    var weight: CGFloat {
        switch self {
        case .displayFigure, .heroFigure: return 300
        case .bigFigure, .cardFigure, .body: return 400
        case .rowFigure, .cardTitle, .caption: return 500
        case .smallFigure, .momentTitle, .screenTitle, .bodyStrong, .micro, .pill: return 600
        case .name, .overline, .button, .buttonS: return 700
        case .buttonL: return 800
        }
    }

    /// Letter spacing in em.
    var tracking: CGFloat {
        switch self {
        case .displayFigure: return -0.04
        case .heroFigure: return -0.035
        case .bigFigure: return -0.03
        case .cardFigure: return -0.03
        case .rowFigure: return -0.02
        case .smallFigure: return 0
        case .momentTitle: return -0.03
        case .screenTitle: return -0.02
        case .cardTitle: return -0.015
        case .name: return -0.01
        case .body: return 0
        case .bodyStrong: return 0
        case .caption: return 0
        case .micro: return 0.01
        case .overline: return 0.12
        case .buttonL: return -0.01
        case .button: return 0
        case .buttonS: return 0
        case .pill: return 0
        }
    }

    var lineHeight: CGFloat {
        switch self {
        case .displayFigure: return 44
        case .heroFigure: return 34
        case .bigFigure: return 28
        case .cardFigure: return 22
        case .rowFigure: return 20
        case .smallFigure: return 16
        case .momentTitle: return 32
        case .screenTitle: return 22
        case .cardTitle: return 20
        case .name: return 18
        case .body: return 20
        case .bodyStrong: return 20
        case .caption: return 16
        case .micro: return 14
        case .overline: return 14
        case .buttonL: return 20
        case .button: return 18
        case .buttonS: return 16
        case .pill: return 14
        }
    }

    var uiTextStyle: UIFont.TextStyle {
        switch self {
        case .displayFigure, .heroFigure, .momentTitle: return .largeTitle
        case .bigFigure: return .title1
        case .cardFigure: return .title2
        case .screenTitle: return .title3
        case .cardTitle, .buttonL: return .headline
        case .name, .button: return .subheadline
        case .rowFigure, .body, .bodyStrong: return .body
        case .smallFigure, .buttonS: return .footnote
        case .caption, .pill: return .caption1
        case .micro, .overline: return .caption2
        }
    }

    var maxDynamicType: DynamicTypeSize {
        switch self {
        case .displayFigure, .heroFigure, .momentTitle, .buttonL: return .accessibility1
        case .bigFigure, .cardFigure, .screenTitle, .micro, .overline, .pill, .buttonS: return .accessibility3
        default: return .accessibility5
        }
    }

    /// Figure roles get tabular digits so changing amounts never shift sideways.
    var isFigure: Bool {
        switch self {
        case .displayFigure, .heroFigure, .bigFigure, .cardFigure, .rowFigure, .smallFigure: return true
        default: return false
        }
    }

    var defaultColor: Color {
        switch self {
        case .displayFigure, .heroFigure: return MB.inkBright
        case .caption: return MB.inkSoft
        case .micro: return MB.inkFaint
        case .overline: return MB.brass
        case .buttonL: return MB.brassInk
        default: return MB.ink
        }
    }
}
