import SwiftUI

private struct MBLiquidGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let fallback: Color?
    let live: Bool
    @Environment(\.mbPaper) private var paper

    @ViewBuilder private var base: some View {
        if paper {
            shape.fill(fallback ?? MB.glassPanelBase)
        } else if live {
            MBChromeFrost(shape: shape)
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

    var body: some View { content }
}

extension View {
    func mbLiquidGlass<S: InsettableShape>(_ shape: S, fallback: Color? = nil) -> some View {
        modifier(MBLiquidGlassModifier(shape: shape, fallback: fallback, live: false))
    }

    func mbChromeGlass<S: InsettableShape>(_ shape: S, fallback: Color? = nil) -> some View {
        modifier(MBLiquidGlassModifier(shape: shape, fallback: fallback, live: true))
    }
}
