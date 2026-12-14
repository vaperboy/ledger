import SwiftUI

private struct MBLiquidGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let fallback: Color?
    let real: Bool
    @Environment(\.mbPaper) private var paper

    @ViewBuilder private var base: some View {
        if paper {
            shape.fill(fallback ?? MB.glassPanelBase)
        } else if real {
            control
        } else {
            MBFrost(shape: shape)
        }
    }

    @ViewBuilder private var control: some View {
        if #available(iOS 26.0, *) {
            Color.clear.glassEffect(.regular, in: shape)
        } else {
            MBFrost(shape: shape)
        }
    }

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    base
                    shape.fill(MB.glassPanelSheen)
                }
            }
            .overlay { shape.strokeBorder(MB.glassPanelRim, lineWidth: MB.Stroke.hair).allowsHitTesting(false) }
    }
}

struct MBGlassGroup<Content: View>: View {
    let spacing: CGFloat
    let content: Content

    init(spacing: CGFloat, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

extension View {
    func mbLiquidGlass<S: InsettableShape>(_ shape: S, fallback: Color? = nil, real: Bool = false) -> some View {
        modifier(MBLiquidGlassModifier(shape: shape, fallback: fallback, real: real))
    }
}
