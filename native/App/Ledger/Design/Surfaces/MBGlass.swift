import SwiftUI

private let mbGlassIsNative: Bool = !ProcessInfo.processInfo.arguments.contains("-ui-flat-glass")

private struct MBGlassModifier<S: Shape>: ViewModifier {
    let shape: S
    let tint: Color?
    let strong: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(shape.fill(MB.cardBottom))
        } else if mbGlassIsNative, #available(iOS 26, *) {
            content.glassEffect(.regular.tint(tint), in: shape)
        } else {
            content.background {
                ZStack {
                    shape.fill(strong ? MB.glassFillStrong : MB.glassFill)
                    if let tint { shape.fill(tint) }
                }
            }
        }
    }
}

extension View {
    func mbGlass<S: Shape>(_ shape: S, tint: Color? = nil, strong: Bool = false) -> some View {
        modifier(MBGlassModifier(shape: shape, tint: tint, strong: strong))
    }
}
