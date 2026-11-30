import SwiftUI

/// Whether real glass may be used; the launch argument forces the flat fallback so it can be seen on a new system.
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
    /// The one place glass is drawn: real glass on iOS 26 and later, a flat translucent fill below, opaque with Reduce Transparency.
    func mbGlass<S: Shape>(_ shape: S, tint: Color? = nil, strong: Bool = false) -> some View {
        modifier(MBGlassModifier(shape: shape, tint: tint, strong: strong))
    }
}

/// Wraps neighbouring glass views so they blend and share one sampling region.
struct MBGlassGroup<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    @ViewBuilder
    var body: some View {
        if mbGlassIsNative, #available(iOS 26, *) {
            GlassEffectContainer(spacing: MB.Space.gutter) { content }
        } else {
            Group { content }
        }
    }
}
