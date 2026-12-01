import SwiftUI

struct DrawInOnce: ViewModifier {
    var duration: Double = Motion.revealSeconds
    @State private var progress: CGFloat = 0
    @State private var started: Bool = false
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .mask(alignment: .leading) {
                Rectangle().scaleEffect(x: reduceMotion ? 1 : max(progress, 0.001), y: 1, anchor: .leading)
            }
            .onAppear {
                guard !started else { return }
                started = true
                if reduceMotion { progress = 1 } else { Motion.animate(Motion.revealAnimation) { progress = 1 } }
            }
    }
}

extension Motion {
    @MainActor static func fill(_ reduceMotion: Bool) -> Animation? { reduceMotion ? nil : Motion.quickAnimation }
    @MainActor static func count(_ reduceMotion: Bool) -> Animation? { reduceMotion ? nil : Motion.quickAnimation }
}

struct GoldPulse: ViewModifier {
    var trigger: Bool
    func body(content: Content) -> some View { content }
}

struct StaggerReveal: ViewModifier {
    var index: Int
    @State private var shown: Bool = false
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 8)
            .onAppear {
                guard !shown else { return }
                if reduceMotion { shown = true; return }
                Motion.animate(Motion.quickAnimation.delay(Double(min(index, 12)) * 0.04)) { shown = true }
            }
    }
}

extension View {
    func drawsItself(duration: Double = Motion.revealSeconds) -> some View { modifier(DrawInOnce(duration: duration)) }
    func goldPulse(_ trigger: Bool) -> some View { modifier(GoldPulse(trigger: trigger)) }
    func staggerReveal(_ index: Int) -> some View { modifier(StaggerReveal(index: index)) }
}

struct GoldReveal<Content: View>: View {
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown: Bool = false
    var content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous).fill(Theme.surface))
            .opacity(shown || reduceMotion ? 1 : 0)
            .scaleEffect(shown || reduceMotion ? 1 : 0.97)
            .onAppear {
                guard !reduceMotion else { return }
                Motion.animate(Motion.quickAnimation) { shown = true }
            }
    }
}

struct GoldRingMark: View {
    var glyph: String
    var size: CGFloat = 64
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var draw: CGFloat = 0

    var body: some View {
        ZStack {
            Circle().stroke(Theme.gold.opacity(0.18), lineWidth: 3)
            Circle().trim(from: 0, to: reduceMotion ? 1 : draw)
                .stroke(Theme.gold, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            GlyphView(glyph: glyph, size: size * 0.42, weight: 1.6, tint: Theme.gold)
        }
        .frame(width: size, height: size)
        .onAppear {
            guard !reduceMotion else { return }
            Motion.animate(Motion.revealAnimation) { draw = 1 }
        }
    }
}
