import UIKit

@MainActor
enum TapTrace {
    private static var lines: [String] = []
    private static var origin: CFTimeInterval = 0
    private static var button: UIButton?
    private static var link: CADisplayLink?
    private static var lastFrame: CFTimeInterval = 0

    static func reset() {
        lines = []
        origin = CACurrentMediaTime()
        lastFrame = 0
        if link == nil {
            let l = CADisplayLink(target: Watcher.shared, selector: #selector(Watcher.tick(_:)))
            l.add(to: .main, forMode: .common)
            link = l
        }
    }

    static func mark(_ name: String) {
        if origin == 0 { reset() }
        lines.append(String(format: "%@@%.0fms", name, (CACurrentMediaTime() - origin) * 1000))
        publish()
    }

    fileprivate static func frame(_ t: CFTimeInterval) {
        if lastFrame > 0, t - lastFrame > 0.08, origin > 0, lines.count > 0 { lines.append(String(format: "STALL%.0fms@%.0fms", (t - lastFrame) * 1000, (CACurrentMediaTime() - origin) * 1000)) }
        lastFrame = t
    }

    private static func publish() {
        if button == nil {
            let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows }.flatMap { $0 }
            guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { return }
            let b = UIButton(type: .custom)
            b.frame = CGRect(x: 2, y: 1, width: 30, height: 10)
            b.alpha = 0.02
            b.accessibilityIdentifier = "trace-mark"
            b.accessibilityLabel = "trace"
            window.addSubview(b)
            button = b
        }
        button?.accessibilityValue = lines.joined(separator: " ")
    }

    private final class Watcher: NSObject {
        static let shared = Watcher()
        @objc func tick(_ l: CADisplayLink) { MainActor.assumeIsolated { TapTrace.frame(l.timestamp) } }
    }
}
