import SwiftUI

struct PersonaFact: View {
    var label: String
    var value: String
    var tint: Color? = nil

    var body: some View {
        MBRow(title: label, trailing: {
            Text(value).mbText(.rowFigure, color: tint ?? MB.ink).multilineTextAlignment(.trailing).lineLimit(2)
        })
    }
}
