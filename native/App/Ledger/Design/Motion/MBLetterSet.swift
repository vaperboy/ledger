import SwiftUI

struct MBLetterRenderer: TextRenderer {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let slices = layout.flatMap { $0 }.flatMap { $0 }
        let shown = progress * Double(slices.count)
        for (i, slice) in slices.enumerated() {
            var c = context
            c.opacity = min(1, max(0, shown - Double(i)))
            c.draw(slice)
        }
    }
}

extension View {
    func mbLetterSet(progress: Double) -> some View {
        textRenderer(MBLetterRenderer(progress: progress))
    }
}
