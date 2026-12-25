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

struct RankCaptionRow: View {
    let caption: String

    var body: some View {
        HStack(spacing: MB.Space.s) {
            Text(caption).mbText(.caption, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            MBAppTools(place: "Rankings")
        }
        .frame(minHeight: MB.Space.touch)
    }
}

private struct RankBreathe: ViewModifier {
    @Environment(\.mbMotion) private var motion
    @State private var dim = false

    func body(content: Content) -> some View {
        content
            .opacity(dim ? 0.55 : 1)
            .onAppear {
                guard !motion.reduceMotion, !motion.lowPower, !TestHooks.shared.calm else { return }
                withAnimation(MBMotion.breathe(MBMotion.pulseFast)) { dim = true }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading")
    }
}

private struct RankBlock: View {
    var width: CGFloat? = nil
    let height: CGFloat
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Rectangle().fill(palette.well).frame(width: width, height: height)
    }
}

struct RankHeroSkeleton: View {
    let caption: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            RankCaptionRow(caption: caption)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                RankBlock(width: 180, height: 100)
                RankBlock(width: 220, height: MB.Space.l)
                RankBlock(height: MB.Space.s)
            }
            .modifier(RankBreathe())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.bottom, MB.Space.page)
    }
}

struct RankRowsSkeleton: View {
    var rows = 5
    @Environment(\.mbPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RankBlock(width: 140, height: MB.Space.l)
                .padding(.top, MB.Space.page)
                .padding(.bottom, MB.Space.s)
                .padding(.horizontal, MB.Space.stageSide)
            ForEach(0..<rows, id: \.self) { (_: Int) in
                HStack(spacing: MB.Space.m) {
                    RankBlock(width: MB.Space.xxl, height: MB.Space.l)
                    RankBlock(width: 150, height: MB.Space.l)
                    Spacer(minLength: MB.Space.s)
                    RankBlock(width: 64, height: MB.Space.l)
                }
                .padding(.horizontal, MB.Space.stageSide)
                .frame(maxWidth: .infinity, minHeight: MB.Space.stageFoot + MB.Space.stageSide)
                .overlay(alignment: .bottom) { Rectangle().fill(palette.hair).frame(height: MB.Stroke.hair) }
            }
        }
        .modifier(RankBreathe())
    }
}
