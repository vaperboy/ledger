import SwiftUI
import UIKit

enum Motion {
    @MainActor static var tapAnimation: Animation { .easeOut(duration: 0.12).speed(MBMotion.speed) }
    @MainActor static var quickAnimation: Animation { .easeInOut(duration: 0.22).speed(MBMotion.speed) }
    @MainActor static var moveAnimation: Animation { .spring(response: 0.32, dampingFraction: 0.86).speed(MBMotion.speed) }
    @MainActor static var revealAnimation: Animation { .easeOut(duration: 0.6).speed(MBMotion.speed) }
    @MainActor static var sizeAnimation: Animation { .spring(response: 0.38, dampingFraction: 0.82).speed(MBMotion.speed) }
    static let quickSeconds: Double = 0.22
    static let sheetLeaveSeconds: Double = 0.45
    static let hiddenScale: CGFloat = 0.94

    static let celebrateSeconds: Double = 1.5
    static let revealSeconds: Double = 0.6
    static let pulseSeconds: Double = 1.2

    /// A choreography pause that the slow-motion switch stretches.
    @MainActor static func sleep(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * TestHooks.shared.slow * 1_000_000_000))
    }

    /// Seconds of animation time, which the slow-motion switch stretches.
    @MainActor static func elapsed(_ now: Date, since start: Date) -> Double {
        now.timeIntervalSince(start) / TestHooks.shared.slow
    }

    static func animate<R>(_ animation: Animation?, _ body: () throws -> R) rethrows -> R {
        try SwiftUI.withAnimation(animation, body)
    }

    @MainActor static func still(_ rm: Bool) -> Bool { rm || MBMotionContext.shared.lowPower }

    @MainActor static func standard(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : quickAnimation }
    @MainActor static func arrive(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : moveAnimation }
    @MainActor static func tap(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : tapAnimation }
    @MainActor static func quick(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : quickAnimation }
    @MainActor static func move(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : moveAnimation }
    @MainActor static func size(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : sizeAnimation }
    @MainActor static func reveal(_ rm: Bool) -> Animation? { rm ? MBMotion.resolved(.fade) : revealAnimation }
    @MainActor static func run(_ rm: Bool, _ body: () -> Void) {
        SwiftUI.withAnimation(rm ? MBMotion.resolved(.fade) : quickAnimation, body)
    }
}

struct PressableStyle: ButtonStyle {
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(Motion.tap(reduceMotion), value: configuration.isPressed)
    }
}

final class SwipeBackDelegate: NSObject, UIGestureRecognizerDelegate {
    static let shared = SwipeBackDelegate()

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if Self.pagerPastFirst(under: gestureRecognizer) { return false }
        if SwipeBackSteps.shared.stepIfAny() { return false }
        var responder: UIResponder? = gestureRecognizer.view
        while let r = responder {
            if let nav = r as? UINavigationController { return nav.viewControllers.count > 1 }
            responder = r.next
        }
        return false
    }

    /// A sideways pager under the finger that is past its first page takes the swipe to go back a page; on its first page the edge swipe goes back.
    private static func pagerPastFirst(under g: UIGestureRecognizer) -> Bool {
        guard let root = g.view else { return false }
        var v: UIView? = root.hitTest(g.location(in: root), with: nil)
        while let cur = v, cur !== root {
            if let sv = cur as? UIScrollView, sv.isPagingEnabled, sv.contentSize.width > sv.bounds.width + 1, sv.contentOffset.x > 1 { return true }
            v = cur.superview
        }
        return false
    }

    /// Scroll views and sideways pagers wait for the edge swipe, so a drag from the left edge always goes back first.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        otherGestureRecognizer is UIPanGestureRecognizer && otherGestureRecognizer.view is UIScrollView
    }
}

extension UINavigationController {
    /// Every stack takes the same back swipe, also on screens that hide the bar or draw their own back button.
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = SwipeBackDelegate.shared
        interactivePopGestureRecognizer?.isEnabled = true
    }
}

final class SwipeBackSteps {
    static let shared = SwipeBackSteps()
    private var entries: [(token: UUID, canStep: () -> Bool, step: () -> Void)] = []

    func set(_ token: UUID, canStep: @escaping () -> Bool, step: @escaping () -> Void) {
        entries.removeAll { $0.token == token }
        entries.append((token, canStep, step))
    }
    func remove(_ token: UUID) { entries.removeAll { $0.token == token } }

    func stepIfAny() -> Bool {
        guard let entry = entries.last(where: { $0.canStep() }) else { return false }
        DispatchQueue.main.async { entry.step() }
        return true
    }
}

private final class SwipeBackHookController: UIViewController {
    let token = UUID()
    var canStep: () -> Bool = { false }
    var step: () -> Void = {}

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        navigationController?.interactivePopGestureRecognizer?.delegate = SwipeBackDelegate.shared
        navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        register()
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        SwipeBackSteps.shared.remove(token)
    }
    func register() {
        guard viewIfLoaded?.window != nil else { return }
        SwipeBackSteps.shared.set(token, canStep: canStep, step: step)
    }
}

private struct SwipeBackHook: UIViewControllerRepresentable {
    var canStep: () -> Bool
    var step: () -> Void
    func makeUIViewController(context: Context) -> UIViewController {
        let c = SwipeBackHookController()
        c.canStep = canStep; c.step = step
        return c
    }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        guard let c = uiViewController as? SwipeBackHookController else { return }
        c.canStep = canStep; c.step = step
        c.register()
    }
}

extension View {
    func swipeBackEnabled(canStep: @escaping () -> Bool = { false }, step: @escaping () -> Void = {}) -> some View {
        background(SwipeBackHook(canStep: canStep, step: step).frame(width: 0, height: 0))
    }
}

extension View {
    func noSidewaysDrag() -> some View {
        scrollBounceBehavior(.basedOnSize, axes: .horizontal).clipped()
    }
}

/// Rolls the digits when a money value changes. No colour flash: it needed an offscreen pass on every figure.
struct MoneyFlash: ViewModifier {
    var value: Double
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .contentTransition(Motion.still(reduceMotion) ? .identity : .numericText(value: value))
            .animation(Motion.reveal(reduceMotion), value: value)
    }
}

struct LiveFigure: View {
    var value: Double
    var text: String
    var body: some View {
        Text(text).monospacedDigit().moneyFlash(value)
    }
}

extension View {
    func moneyFlash(_ value: Double) -> some View { modifier(MoneyFlash(value: value)) }
}
