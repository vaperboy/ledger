import UIKit

@MainActor
final class HitchRecorder: NSObject {
    static let shared = HitchRecorder()

    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var started: CFTimeInterval = 0
    private var frames = 0
    private var hitchSeconds: Double = 0
    private var worst: Double = 0
    private var over25 = 0

    private var marks = 0

    private var markedAt: CFTimeInterval = 0

    func mark() {
        let now = CACurrentMediaTime()
        guard now - markedAt > 0.5 else { return }
        markedAt = now
        marks += 1
        let span = max(0.001, now - started)
        let text = String(format: "mark=%d frames=%d seconds=%.2f hitchMsPerS=%.1f worstMs=%.1f over25=%d", marks, frames, span, hitchSeconds / span * 1000, worst * 1000, over25)
        show(text)
        stop()
        frames = 0
        hitchSeconds = 0
        worst = 0
        over25 = 0
        last = 0
        started = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    private func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        if last > 0 {
            let gap = now - last
            let expected = link.targetTimestamp - link.timestamp
            frames += 1
            if gap > expected * 1.5 { hitchSeconds += gap - expected }
            if gap > 0.025 { over25 += 1 }
            worst = max(worst, gap)
        }
        last = now
    }

    private var button: UIButton?

    func install() {
        guard button == nil else { return }
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows }.flatMap { $0 }
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { return }
        let b = UIButton(type: .custom)
        b.frame = CGRect(x: window.bounds.midX - 40, y: 1, width: 80, height: 14)
        b.alpha = 0.02
        b.backgroundColor = .white
        b.accessibilityIdentifier = "hitch-mark"
        b.accessibilityLabel = "hitch"
        b.addTarget(self, action: #selector(tapped), for: .touchUpInside)
        window.addSubview(b)
        button = b
        mark()
    }

    @objc private func tapped() { mark() }

    private func show(_ text: String) {
        button?.accessibilityValue = text
    }
}
