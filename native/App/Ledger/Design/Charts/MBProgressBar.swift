import SwiftUI

struct MBProgressBar: View {
    var fraction: Double
    var tint: Color = MB.brass
    var height: CGFloat = 4

    @Environment(\.mbScrolling) private var scrolling
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    @State private var armed = MBMotionContext.shared.reduceMotion

    private var thickness: CGFloat { palette.isPhone ? max(height, MBPhoneGlass.barHeight) : height }

    var body: some View {
        let f: Double = armed ? min(1, max(0, fraction)) : 0
        GeometryReader { (g: GeometryProxy) in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.track)
                Capsule().fill(palette.ink(tint, accent)).frame(width: f <= 0 ? 0 : max(thickness, g.size.width * CGFloat(f)))
            }
        }
        .frame(height: thickness)
        .animation(MBMotion.gauge, value: fraction)
        .onAppear {
            guard !armed else { return }
            if scrolling {
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) { armed = true }
            } else {
                withAnimation(MBMotion.fillIn) { armed = true }
            }
        }
        .accessibilityHidden(true)
    }
}
