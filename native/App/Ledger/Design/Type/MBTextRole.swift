import SwiftUI
import UIKit

enum MBTextRole: CaseIterable {
    case displayFigure, heroFigure, bigFigure, cardFigure, rowFigure, smallFigure
    case momentTitle, screenTitle, cardTitle, name, body, bodyStrong
    case caption, micro, overline, buttonL, button, buttonS, pill
    case storyTitle, dashFigure, pageTitle, barLabel, pageFigure, scoreFigure

    var size: CGFloat {
        switch self {
        case .displayFigure: return 24
        case .heroFigure: return 20
        case .bigFigure: return 18
        case .cardFigure: return 15
        case .rowFigure: return 14
        case .smallFigure: return 12
        case .momentTitle: return 18
        case .screenTitle: return 15
        case .cardTitle: return 14
        case .name: return 14
        case .body: return 13
        case .bodyStrong: return 13
        case .caption: return 11
        case .micro: return 11
        case .overline: return 11
        case .buttonL: return 14
        case .button: return 13
        case .buttonS: return 12
        case .pill: return 11
        case .storyTitle: return 22
        case .dashFigure: return 30
        case .pageFigure: return 40
        case .scoreFigure: return 96
        case .pageTitle: return 22
        case .barLabel: return 12
        }
    }

    var weight: CGFloat {
        switch self {
        case .displayFigure, .heroFigure, .pageFigure: return 300
        case .bigFigure, .cardFigure, .body: return 400
        case .rowFigure, .cardTitle, .caption: return 500
        case .dashFigure, .pageTitle: return 600
        case .scoreFigure: return 800
        case .smallFigure, .momentTitle, .screenTitle, .bodyStrong, .micro, .pill, .barLabel: return 600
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
        case .micro, .barLabel: return 0.01
        case .overline: return 0.12
        case .buttonL: return -0.01
        case .button: return 0
        case .buttonS: return 0
        case .pill: return 0
        case .storyTitle: return -0.03
        case .dashFigure: return -0.028
        case .pageFigure: return -0.035
        case .scoreFigure: return -0.02
        case .pageTitle: return -0.02
        }
    }

    var lineHeight: CGFloat {
        switch self {
        case .displayFigure: return 28
        case .heroFigure: return 24
        case .bigFigure: return 22
        case .cardFigure: return 18
        case .rowFigure: return 18
        case .smallFigure: return 16
        case .momentTitle: return 23
        case .screenTitle: return 20
        case .cardTitle: return 18
        case .name: return 18
        case .body: return 18
        case .bodyStrong: return 18
        case .caption: return 15
        case .micro: return 14
        case .overline: return 14
        case .buttonL: return 18
        case .button: return 17
        case .buttonS: return 16
        case .pill: return 14
        case .storyTitle: return 27
        case .dashFigure: return 36
        case .pageFigure: return 46
        case .scoreFigure: return 100
        case .pageTitle: return 27
        case .barLabel: return 16
        }
    }

    var uiTextStyle: UIFont.TextStyle {
        switch self {
        case .displayFigure, .heroFigure, .momentTitle, .storyTitle, .dashFigure, .pageTitle, .pageFigure, .scoreFigure: return .largeTitle
        case .bigFigure: return .title1
        case .cardFigure: return .title2
        case .screenTitle: return .title3
        case .cardTitle, .buttonL: return .headline
        case .name, .button: return .subheadline
        case .rowFigure, .body, .bodyStrong: return .body
        case .smallFigure, .buttonS: return .footnote
        case .caption, .pill: return .caption1
        case .micro, .overline, .barLabel: return .caption2
        }
    }

    var isFigure: Bool {
        switch self {
        case .displayFigure, .heroFigure, .bigFigure, .cardFigure, .rowFigure, .smallFigure, .dashFigure, .pageFigure, .scoreFigure: return true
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
        case .displayFigure, .heroFigure, .dashFigure, .pageFigure, .scoreFigure: return MB.inkBright
        case .caption: return MB.inkSoft
        case .micro: return MB.inkFaint
        case .overline: return MB.brass
        case .buttonL: return MB.brassInk
        default: return MB.ink
        }
    }
}
