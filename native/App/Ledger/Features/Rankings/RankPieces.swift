import SwiftUI

struct RankSlide: ViewModifier {
    let index: Int
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .offset(x: shown || reduceMotion ? 0 : MB.Space.stageFoot)
            .opacity(shown ? 1 : 0)
            .onAppear {
                let wait: Double = reduceMotion ? 0 : Double(min(index, 10)) * MBMotion.quick / 5
                withAnimation(reduceMotion ? MBMotion.fade : MBMotion.enter.delay(wait)) { shown = true }
            }
    }
}

extension View {
    func rankSlide(_ index: Int) -> some View { modifier(RankSlide(index: index)) }
}

struct RankRule: View {
    var body: some View {
        Rectangle().fill(MBInk(MB.ink)).frame(height: MB.Stroke.gauge - MB.Stroke.hair)
    }
}

struct RankHeading: View {
    let title: String

    var body: some View {
        Text(title)
            .mbText(.momentTitle)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, MB.Space.stageSide)
            .padding(.top, MB.Space.page)
            .padding(.bottom, MB.Space.s)
            .accessibilityAddTraits(.isHeader)
    }
}

struct RankBar: View {
    let fraction: Double
    var height: CGFloat = MB.Space.l
    @Environment(\.mbPalette) private var palette
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            ZStack(alignment: .leading) {
                Rectangle().fill(palette.track)
                Rectangle().fill(MBInk(MB.ink))
                    .frame(width: geo.size.width * CGFloat(min(max(fraction, 0), 1)) * (grown || reduceMotion ? 1 : 0))
            }
        }
        .frame(height: height)
        .onAppear { withAnimation(reduceMotion ? MBMotion.fade : MBMotion.base(.gauge)) { grown = true } }
        .accessibilityHidden(true)
    }
}
