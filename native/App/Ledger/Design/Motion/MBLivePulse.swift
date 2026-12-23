import SwiftUI

private struct MBScrollingKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var mbScrolling: Bool {
        get { self[MBScrollingKey.self] }
        set { self[MBScrollingKey.self] = newValue }
    }
}

struct MBLivePulse: ViewModifier {
    let active: Bool
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbScrolling) private var scrolling
    @State private var edge = 0.0
    @State private var wash = 0.0

    func body(content: Content) -> some View {
        content
            .background(MBInk(MB.brassWash).opacity(wash))
            .overlay(alignment: .top) {
                Rectangle().fill(MBInk(MB.brassHi)).frame(height: 1).opacity(edge).allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) {
                Rectangle().fill(MBInk(MB.brassHi)).frame(height: 1).opacity(edge).allowsHitTesting(false)
            }
            .onChange(of: active) { _, now in
                if now && !scrolling { play() }
            }
    }

    private func play() {
        if reduceMotion {
            withAnimation(MBMotion.fade) { wash = 1 }
            Task {
                try? await Task.sleep(nanoseconds: 150_000_000)
                withAnimation(MBMotion.fade) { wash = 0 }
            }
        } else {
            withAnimation(MBMotion.flashIn) { edge = 1 }
            Task {
                try? await Task.sleep(nanoseconds: 200_000_000)
                withAnimation(MBMotion.flashOut) { edge = 0 }
            }
        }
    }
}

extension View {
    func mbLivePulse(_ active: Bool) -> some View {
        modifier(MBLivePulse(active: active))
    }
}
