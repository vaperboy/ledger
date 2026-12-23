import SwiftUI
import UIKit

enum MBTextRole: CaseIterable {
    case displayFigure, heroFigure, bigFigure, cardFigure, rowFigure, smallFigure
    case momentTitle, screenTitle, cardTitle, name, body, bodyStrong
    case caption, micro, overline, buttonL, button, buttonS, pill
    case storyTitle, dashFigure, pageTitle

    var size: CGFloat {
        switch self {
        case .displayFigure: return 28
        case .heroFigure: return 22
        case .bigFigure: return 20
        case .cardFigure: return 16
        case .rowFigure: return 15
        case .smallFigure: return 12
        case .momentTitle: return 20
        case .screenTitle: return 16
        case .cardTitle: return 15
        case .name: return 15
        case .body: return 14
        case .bodyStrong: return 14
        case .caption: return 12
        case .micro: return 12
        case .overline: return 12
        case .buttonL: return 15
        case .button: return 14
        case .buttonS: return 12
        case .pill: return 12
        case .storyTitle: return 28
        case .dashFigure: return 36
        case .pageTitle: return 26
        }
    }

    var weight: CGFloat {
        switch self {
        case .displayFigure, .heroFigure: return 300
        case .bigFigure, .cardFigure, .body: return 400
        case .rowFigure, .cardTitle, .caption: return 500
        case .dashFigure, .pageTitle: return 600
        case .smallFigure, .momentTitle, .screenTitle, .bodyStrong, .micro, .pill: return 600
        case .name, .overline, .button, .buttonS: return 700
        case .buttonL, .storyTitle: return 800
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
        case .storyTitle: return -0.03
        case .dashFigure: return -0.028
        case .pageTitle: return -0.02
        }
    }

    var lineHeight: CGFloat {
        switch self {
        case .displayFigure: return 32
        case .heroFigure: return 26
        case .bigFigure: return 24
        case .cardFigure: return 20
        case .rowFigure: return 20
        case .smallFigure: return 16
        case .momentTitle: return 26
        case .screenTitle: return 21
        case .cardTitle: return 20
        case .name: return 20
        case .body: return 20
        case .bodyStrong: return 20
        case .caption: return 16
        case .micro: return 16
        case .overline: return 16
        case .buttonL: return 20
        case .button: return 18
        case .buttonS: return 16
        case .pill: return 16
        case .storyTitle: return 33
        case .dashFigure: return 44
        case .pageTitle: return 32
        }
    }

    var uiTextStyle: UIFont.TextStyle {
        switch self {
        case .displayFigure, .heroFigure, .momentTitle, .storyTitle, .dashFigure, .pageTitle: return .largeTitle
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
        case .displayFigure, .heroFigure, .bigFigure, .cardFigure, .rowFigure, .smallFigure, .dashFigure: return true
        default: return false
        }
    }

    var isTitle: Bool {
        switch self {
        case .momentTitle, .screenTitle, .cardTitle, .storyTitle, .pageTitle: return true
        default: return false
        }
    }

    var defaultColor: Color {
        switch self {
        case .displayFigure, .heroFigure, .dashFigure: return MB.inkBright
        case .caption: return MB.inkSoft
        case .micro: return MB.inkFaint
        case .overline: return MB.brass
        case .buttonL: return MB.brassInk
        default: return MB.ink
        }
    }
}
