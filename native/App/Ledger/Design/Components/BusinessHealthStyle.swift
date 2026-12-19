import SwiftUI
import GameCore

extension BusinessHealth {
    var pillState: MBStatusPill.State {
        switch tone {
        case .good: return .ok
        case .neutral: return .live
        case .caution: return .tight
        case .bad: return .bad
        }
    }

    var tint: Color {
        switch tone {
        case .good: return MB.gain
        case .neutral: return MB.inkSoft
        case .caution: return MB.caution
        case .bad: return MB.loss
        }
    }
}

extension MBStatusPill {
    init(health: BusinessHealth, overPicture: Bool = false) {
        self.init(text: health.title, state: health.pillState, overPicture: overPicture)
    }
}
