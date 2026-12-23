import SwiftUI

@MainActor
enum MBManagerMotion {
    static var pose: Animation { Animation.spring(response: 0.46, dampingFraction: 0.62).speed(MBMotion.speed) }
    static var blink: Animation { Animation.spring(response: 0.14, dampingFraction: 0.9).speed(MBMotion.speed) }
    static var sparkle: Animation { Animation.spring(response: 0.5, dampingFraction: 0.55).speed(MBMotion.speed) }
    static var hop: Spring { Spring(response: 0.24, dampingRatio: 0.5) }
    static var settle: Spring { Spring(response: 0.34, dampingRatio: 0.55) }
    static var gesture: Spring { Spring(response: 0.20, dampingRatio: 0.6) }
    static var breath: Animation { MBMotion.breathe(MBMotion.pulseSlow) }
    static var sway: Animation { MBMotion.breathe(MBMotion.pulseDrift) }
    static var twinkle: Animation { MBMotion.breathe(MBMotion.pulseFast) }
    static var drip: Animation { Animation.easeIn(duration: 1.4).repeatForever(autoreverses: false) }

    static func pause(minimum: Double, maximum: Double) async {
        await MBMotion.sleep(Double.random(in: minimum...maximum))
    }
}
