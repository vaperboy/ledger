import SwiftUI

struct MBLetterSet: TextRenderer, Animatable {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        var n = 0
        for line in layout { for run in line { n += run.count } }
        var i = 0
        for line in layout {
            for run in line {
                for slice in run {
                    let t = min(1, max(0, progress * Double(n) - Double(i)))
                    var c = ctx
                    c.opacity = t
                    c.translateBy(x: 0, y: (1 - t) * 6)
                    c.draw(slice)
                    i += 1
                }
            }
        }
    }
}

extension View {
    func mbLetterSet(_ progress: Double) -> some View { textRenderer(MBLetterSet(progress: progress)) }
}
