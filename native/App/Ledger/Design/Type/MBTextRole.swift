import SwiftUI
import UIKit

/// The game's nineteen text roles: size, weight, tracking, line height and how each scales with Dynamic Type.
enum MBTextRole: CaseIterable {
    case displayFigure, heroFigure, bigFigure, cardFigure, rowFigure, smallFigure
    case momentTitle, screenTitle, cardTitle, name, body, bodyStrong
    case caption, micro, overline, buttonL, button, buttonS, pill

    var size: CGFloat {
        switch self {
        case .displayFigure: return 78
        case .heroFigure: return 56
        case .bigFigure: return 30
        case .cardFigure: return 22
        case .rowFigure: return 17
        case .smallFigure: return 13
        case .momentTitle: return 34
        case .screenTitle: return 20
        case .cardTitle: return 16
        case .name: return 14
        case .body, .bodyStrong: return 15
        case .caption: return 12
        case .micro, .overline: return 11
        case .buttonL: return 18
        case .button: return 15
        case .buttonS: return 13
        case .pill: return 12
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
        case .displayFigure: return -0.045
        case .heroFigure: return -0.04
        case .bigFigure, .cardFigure: return -0.03
        case .rowFigure, .screenTitle, .buttonL: return -0.02
        case .smallFigure, .caption, .buttonS, .pill: return 0
        case .momentTitle: return -0.035
        case .cardTitle, .name: return -0.015
        case .body, .bodyStrong: return -0.005
        case .micro: return 0.01
        case .overline: return 0.12
        case .button: return -0.01
        }
    }

    var lineHeight: CGFloat {
        switch self {
        case .displayFigure: return 82
        case .heroFigure: return 62
        case .bigFigure: return 36
        case .cardFigure: return 26
        case .rowFigure, .buttonL: return 22
        case .smallFigure, .name, .buttonS: return 18
        case .momentTitle: return 44
        case .screenTitle, .cardTitle, .button: return 20
        case .body, .bodyStrong: return 22
        case .caption, .pill: return 16
        case .micro, .overline: return 14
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
