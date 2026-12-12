import SwiftUI
import UIKit

enum MBTextRole: CaseIterable {
    case displayFigure, heroFigure, bigFigure, cardFigure, rowFigure, smallFigure
    case momentTitle, screenTitle, cardTitle, name, body, bodyStrong
    case caption, micro, overline, buttonL, button, buttonS, pill

    var size: CGFloat {
        switch self {
        case .displayFigure: return 40
        case .heroFigure: return 30
        case .bigFigure: return 25
        case .cardFigure: return 21
        case .rowFigure: return 18
        case .smallFigure: return 15
        case .momentTitle: return 26
        case .screenTitle: return 17
        case .cardTitle: return 17
        case .name: return 17
        case .body: return 17
        case .bodyStrong: return 17
        case .caption: return 15
        case .micro: return 14
        case .overline: return 13
        case .buttonL: return 17
        case .button: return 16
        case .buttonS: return 14
        case .pill: return 13
        }
    }

    var weight: CGFloat {
        switch self {
        case .displayFigure, .heroFigure: return 500
        case .bigFigure, .cardFigure: return 600
        case .body, .rowFigure, .cardTitle, .caption: return 600
        case .smallFigure, .momentTitle, .screenTitle, .bodyStrong, .micro, .pill: return 700
        case .name, .overline, .button, .buttonS: return 700
        case .buttonL: return 800
        }
    }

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
        case .bigFigure: return 29
        case .cardFigure: return 25
        case .rowFigure: return 23
        case .smallFigure: return 20
        case .momentTitle: return 32
        case .screenTitle: return 22
        case .cardTitle: return 22
        case .name: return 22
        case .body: return 23
        case .bodyStrong: return 23
        case .caption: return 20
        case .micro: return 18
        case .overline: return 17
        case .buttonL: return 22
        case .button: return 20
        case .buttonS: return 18
        case .pill: return 16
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

    var isFigure: Bool {
        switch self {
        case .displayFigure, .heroFigure, .bigFigure, .cardFigure, .rowFigure, .smallFigure: return true
        default: return false
        }
    }

    var defaultColor: Color {
        switch self {
        case .displayFigure, .heroFigure, .bigFigure, .cardFigure, .rowFigure, .smallFigure: return MB.inkBright
        case .caption: return MB.inkSoft
        case .micro: return MB.inkSoft
        case .overline: return MB.brass
        case .buttonL: return MB.brassInk
        default: return MB.ink
        }
    }
}
