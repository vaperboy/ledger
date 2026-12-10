import SwiftUI

struct MBSkySweep: View {
    var progress: Double

    private static let dayTop = Color(hex: 0x6E9BC4)
    private static let dayBottom = Color(hex: 0xE9D7B4)
    private static let duskTop = Color(hex: 0x3A3F6B)
    private static let duskBottom = Color(hex: 0xE0875A)
    private static let nightTop = Color(hex: 0x070912)
    private static let nightBottom = Color(hex: 0x1B2140)

    private var top: Color { Self.blend(Self.dayTop, Self.duskTop, Self.nightTop, progress) }
    private var bottom: Color { Self.blend(Self.dayBottom, Self.duskBottom, Self.nightBottom, progress) }

    private static func blend(_ day: Color, _ dusk: Color, _ night: Color, _ p: Double) -> Color {
        let t: Double = min(1, max(0, p))
        if t < 0.55 { return day.mix(with: dusk, by: t / 0.55) }
        return dusk.mix(with: night, by: (t - 0.55) / 0.45)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
            Canvas { (context: inout GraphicsContext, size: CGSize) in
                let lit: Double = max(0, (progress - 0.45) / 0.55)
                var x: CGFloat = 0
                var seed: Int = 7
                while x < size.width {
                    seed = (seed * 31 + 17) % 97
                    let width: CGFloat = 26 + CGFloat(seed % 5) * 9
                    let height: CGFloat = size.height * (0.10 + CGFloat(seed % 11) * 0.028)
                    let rect = CGRect(x: x, y: size.height - height, width: width, height: height)
                    context.fill(Path(rect), with: .color(MB.groundDeep))
                    var wy: CGFloat = rect.minY + 10
                    while wy < size.height - 10 {
                        var wx: CGFloat = rect.minX + 6
                        while wx < rect.maxX - 8 {
                            seed = (seed * 31 + 17) % 97
                            if Double(seed % 10) / 10 < lit * 0.6 {
                                context.fill(Path(CGRect(x: wx, y: wy, width: 4, height: 5)), with: .color(MB.brassHi.opacity(0.85)))
                            }
                            wx += 11
                        }
                        wy += 14
                    }
                    x += width + 2
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
