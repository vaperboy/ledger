import SwiftUI

@MainActor
enum MBOrigin {
    static var nextDay: CGRect = .zero
}

struct MBRiseShape: Shape {
    static let slack: CGFloat = 200

    var from: CGRect
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let full: CGRect = rect.insetBy(dx: -Self.slack, dy: -Self.slack)
        let p: CGFloat = min(max(progress, 0), 1)
        let start: CGRect = from.isEmpty ? CGRect(x: rect.midX - 30, y: rect.maxY - 60, width: 60, height: 60) : from
        let box = CGRect(x: start.minX + (full.minX - start.minX) * p,
                         y: start.minY + (full.minY - start.minY) * p,
                         width: start.width + (full.width - start.width) * p,
                         height: start.height + (full.height - start.height) * p)
        let round: CGFloat = min(start.width, start.height) / 2 * (1 - p)
        return Path(roundedRect: box, cornerRadius: round, style: .continuous)
    }
}

private struct MBRiseClip: ViewModifier {
    let from: CGRect
    let progress: CGFloat

    func body(content: Content) -> some View {
        content.mask {
            MBRiseShape(from: from, progress: progress).ignoresSafeArea()
        }
    }
}

extension View {
    func mbRise(from: CGRect, open: Bool) -> some View {
        modifier(MBRiseClip(from: from, progress: open ? 1 : 0))
    }
}

@MainActor
extension AnyTransition {
    static func mbRise(from: CGRect) -> AnyTransition {
        if MBMotionContext.shared.reduceMotion { return .opacity.animation(MBMotion.fade) }
        return .asymmetric(
            insertion: .modifier(active: MBRiseClip(from: from, progress: 0), identity: MBRiseClip(from: from, progress: 1)).animation(MBMotion.enter),
            removal: .opacity.animation(MBMotion.fade)
        )
    }
}
