import SwiftUI

struct CivicHoldButton: View {
    var title: String
    var tint: Color
    var ink: Color
    var duration: Double = 1.2
    var identifier: String = ""
    var action: () -> Void

    var body: some View {
        MBHoldButton(title: "Hold to \(title)", doneTitle: "Done", tone: .danger, duration: duration, identifier: identifier, action: action)
    }
}
