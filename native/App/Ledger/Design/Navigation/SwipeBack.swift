import SwiftUI
import UIKit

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
