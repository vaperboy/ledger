import SwiftUI
import UIKit

final class SwipeBackDelegate: NSObject, UIGestureRecognizerDelegate {
    static let shared = SwipeBackDelegate()

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if SwipeBackSteps.shared.stepIfAny() { return false }
        var responder: UIResponder? = gestureRecognizer.view
        while let r = responder {
            if let nav = r as? UINavigationController { return nav.viewControllers.count > 1 }
            responder = r.next
        }
        return false
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        otherGestureRecognizer is UIPanGestureRecognizer && otherGestureRecognizer.view is UIScrollView
    }
}

extension UINavigationController {
    override open func viewDidLoad() {
        super.viewDidLoad()
        useEdgeSwipeBackOnly()
    }

    func useEdgeSwipeBackOnly() {
        interactivePopGestureRecognizer?.delegate = SwipeBackDelegate.shared
        interactivePopGestureRecognizer?.isEnabled = true
        if #available(iOS 26.0, *) { interactiveContentPopGestureRecognizer?.isEnabled = false }
    }
}

final class SwipeBackSteps {
    static let shared = SwipeBackSteps()
    private var entries: [(token: UUID, canStep: () -> Bool, step: () -> Void, pop: () -> Bool)] = []

    func set(_ token: UUID, canStep: @escaping () -> Bool, step: @escaping () -> Void, pop: @escaping () -> Bool = { false }) {
        entries.removeAll { $0.token == token }
        entries.append((token, canStep, step, pop))
    }
    func remove(_ token: UUID) { entries.removeAll { $0.token == token } }

    func stepIfAny() -> Bool {
        guard let entry = entries.last(where: { $0.canStep() }) else { return false }
        DispatchQueue.main.async { entry.step() }
        return true
    }

    func leaveOne() -> Bool {
        stepIfAny() || entries.reversed().contains { $0.pop() }
    }
}

private final class SwipeBackHookController: UIViewController {
    let token = UUID()
    var canStep: () -> Bool = { false }
    var step: () -> Void = {}
    var shown = true

    private func popShownPage() -> Bool {
        guard shown, viewIfLoaded?.window != nil, let nav = navigationController, nav.viewControllers.count > 1 else { return false }
        var page: UIViewController = self
        while let parent = page.parent, parent !== nav { page = parent }
        guard page === nav.topViewController else { return false }
        nav.popViewController(animated: true)
        return true
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        navigationController?.useEdgeSwipeBackOnly()
        register()
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        SwipeBackSteps.shared.remove(token)
    }
    func register() {
        guard viewIfLoaded?.window != nil else { return }
        let asked: () -> Bool = canStep
        SwipeBackSteps.shared.set(token, canStep: { [weak self] in self?.viewIfLoaded?.window != nil && asked() }, step: step,
                                pop: { [weak self] in self?.popShownPage() ?? false })
    }
}

private struct SwipeBackHook: UIViewControllerRepresentable {
    var canStep: () -> Bool
    var step: () -> Void
    func makeUIViewController(context: Context) -> UIViewController {
        let c = SwipeBackHookController()
        c.canStep = gated(context); c.step = step
        c.shown = context.environment.mbTabActive
        return c
    }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        guard let c = uiViewController as? SwipeBackHookController else { return }
        c.canStep = gated(context); c.step = step
        c.shown = context.environment.mbTabActive
        c.register()
    }
    private func gated(_ context: Context) -> () -> Bool {
        let shown: Bool = context.environment.mbTabActive
        let asks: () -> Bool = canStep
        return { shown && asks() }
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

enum ZoomGesture: Equatable {
    case blocked, edge, other

    static let prefix = "com.apple.UIKit.ZoomInteractiveDismiss"

    static func kind(_ name: String?) -> ZoomGesture {
        guard let name, name.hasPrefix(prefix) else { return .other }
        return name.contains("Edge") ? .edge : .blocked
    }
}

final class ZoomEdgeDelegate: NSObject, UIGestureRecognizerDelegate {
    nonisolated(unsafe) private weak var original: UIGestureRecognizerDelegate?

    init(original: UIGestureRecognizerDelegate?) {
        self.original = original
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if SwipeBackSteps.shared.stepIfAny() { return false }
        return original?.gestureRecognizerShouldBegin?(gestureRecognizer) ?? true
    }

    override func responds(to aSelector: Selector!) -> Bool {
        super.responds(to: aSelector) || (original?.responds(to: aSelector) ?? false)
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? { original }
}

nonisolated(unsafe) private var zoomEdgeKey: UInt8 = 0

private final class ZoomGestureGuardController: UIViewController {
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        keepEdgeOnly()
        DispatchQueue.main.async { [weak self] in self?.keepEdgeOnly() }
    }

    private func keepEdgeOnly() {
        var view: UIView? = viewIfLoaded
        while let current = view {
            for gesture in current.gestureRecognizers ?? [] {
                switch ZoomGesture.kind(gesture.name) {
                case .blocked: gesture.isEnabled = false
                case .edge: wrap(gesture)
                case .other: break
                }
            }
            view = current.superview
        }
    }

    private func wrap(_ gesture: UIGestureRecognizer) {
        guard !(gesture.delegate is ZoomEdgeDelegate) else { return }
        let proxy = ZoomEdgeDelegate(original: gesture.delegate)
        objc_setAssociatedObject(gesture, &zoomEdgeKey, proxy, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        gesture.delegate = proxy
    }
}

private struct ZoomGestureGuard: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController { ZoomGestureGuardController() }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

extension View {
    func mbEdgeCloseOnly() -> some View {
        background(ZoomGestureGuard().frame(width: 0, height: 0))
    }
}
