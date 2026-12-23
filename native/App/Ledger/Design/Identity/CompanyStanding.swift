import SwiftUI
import GameCore

struct CompanyStanding: Equatable, Sendable {
    static let unknown = CompanyStanding(shown: nil)

    let shown: BusinessHealth?

    private init(shown: BusinessHealth?) {
        self.shown = shown
    }

    init(health: BusinessHealth) {
        self.init(shown: health)
    }

    var isKnown: Bool { shown != nil }
    var word: String { shown?.title ?? "" }
    var tone: BusinessHealth.Tone { shown?.tone ?? .neutral }
    var color: Color { shown?.tint ?? MB.inkFaint }
    var pillState: MBStatusPill.State { shown?.pillState ?? .closed }
}
