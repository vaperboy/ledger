import SwiftUI

/// A flat translucent surface with a thin light edge. It keeps the frosted look without live blur,
/// Liquid Glass or shadows, which were redrawn on every frame of every scroll and transition.
struct LiquidGlass<S: InsettableShape>: ViewModifier {
    var shape: S
    var tint: Color? = nil
    var interactive = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let fill: Double = reduceTransparency ? 1 : 0.88
        return content
            .background(shape.fill(tint.map { AnyShapeStyle($0.opacity(fill)) } ?? AnyShapeStyle(LinearGradient(colors: [MB.chromeTop, MB.chromeBottom], startPoint: .top, endPoint: .bottom))))
            .overlay(shape.strokeBorder(reduceTransparency ? AnyShapeStyle(MB.hairStrong) : AnyShapeStyle(MB.cardEdge), lineWidth: MB.Stroke.hair))
    }
}

extension View {
    func liquidGlass(cornerRadius: CGFloat = Theme.Radius.m, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(LiquidGlass(shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous), tint: tint, interactive: interactive))
    }
    func liquidGlassCircle(tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(LiquidGlass(shape: Circle(), tint: tint, interactive: interactive))
    }
    func liquidGlassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(LiquidGlass(shape: Capsule(), tint: tint, interactive: interactive))
    }
}

/// Kept for call sites that group glass shapes; with flat surfaces there is nothing to merge.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 0
    @ViewBuilder var content: () -> Content

    var body: some View { content() }
}
