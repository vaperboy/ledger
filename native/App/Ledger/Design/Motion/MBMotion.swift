/// The game's one set of motion curves; Reduce Motion turns movement into a short cross-fade.
import Foundation
import Observation
import SwiftUI
import UIKit

/// Reads the system Reduce Motion and Low Power settings, and the test override, for every motion curve.
@MainActor @Observable
final class MBMotionContext {
    static let shared = MBMotionContext()

    private(set) var systemReduceMotion: Bool = UIAccessibility.isReduceMotionEnabled
    private(set) var lowPower: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled

    /// The test switch wins so a recorded clip shows the Reduce Motion version on any device.
    var reduceMotion: Bool { TestHooks.shared.reduceMotion ?? systemReduceMotion }

    // The shared context lives for the whole app run, so the observers are never removed.
    private init() {
        NotificationCenter.default.addObserver(
            forName: UIAccessibility.reduceMotionStatusDidChangeNotification,
            object: nil, queue: .main
        ) { _ in
            Task { @MainActor in MBMotionContext.shared.systemReduceMotion = UIAccessibility.isReduceMotionEnabled }
        }
        NotificationCenter.default.addObserver(
            forName: Notification.Name.NSProcessInfoPowerStateDidChange,
            object: nil, queue: .main
        ) { _ in
            Task { @MainActor in
                MBMotionContext.shared.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }
}

private struct MBMotionKey: EnvironmentKey {
    static var defaultValue: MBMotionContext { MainActor.assumeIsolated { MBMotionContext.shared } }
}

extension EnvironmentValues {
    var mbMotion: MBMotionContext {
        get { self[MBMotionKey.self] }
        set { self[MBMotionKey.self] = newValue }
    }
}

/// Named motion curves; read them through the static members, which apply Reduce Motion.
@MainActor
enum MBMotion {
    enum Curve: CaseIterable {
        case enter, exit, pressDown, release, zoom, pill, tabContent, roll
        case gauge, reward, flashIn, flashOut, delta, draw, fade

        var animation: Animation {
            switch self {
            case .enter: return .spring(response: 0.40, dampingFraction: 0.94)
            case .exit: return .spring(response: 0.32, dampingFraction: 1.0)
            case .pressDown: return .easeOut(duration: 0.09)
            case .release: return .spring(response: 0.30, dampingFraction: 1.0)
            case .zoom: return .spring(response: 0.42, dampingFraction: 0.86)
            case .pill: return .spring(response: 0.38, dampingFraction: 0.92)
            case .tabContent: return .spring(response: 0.40, dampingFraction: 0.90)
            case .roll: return .spring(response: 0.50, dampingFraction: 0.82)
            case .gauge: return .spring(response: 0.60, dampingFraction: 0.90)
            case .reward: return .spring(response: 0.45, dampingFraction: 0.65)
            case .flashIn: return .easeOut(duration: 0.12)
            case .flashOut: return .easeInOut(duration: 0.48)
            case .delta: return .easeOut(duration: 0.90)
            case .draw: return .easeOut(duration: 0.60)
            case .fade: return .easeInOut(duration: 0.15)
            }
        }
    }

    /// Colour flashes and press feedback keep their own timing, because they are feedback rather than movement.
    static func resolved(_ c: Curve, context: MBMotionContext = .shared) -> Animation {
        if context.reduceMotion {
            switch c {
            case .flashIn, .flashOut, .pressDown, .release: break
            default: return Curve.fade.animation
            }
        }
        return c.animation
    }

    static var enter: Animation { resolved(.enter) }
    static var exit: Animation { resolved(.exit) }
    static var pressDown: Animation { resolved(.pressDown) }
    static var release: Animation { resolved(.release) }
    static var zoom: Animation { resolved(.zoom) }
    static var pill: Animation { resolved(.pill) }
    static var tabContent: Animation { resolved(.tabContent) }
    static var roll: Animation { resolved(.roll) }
    static var gauge: Animation { resolved(.gauge) }
    static var reward: Animation { resolved(.reward) }
    static var flashIn: Animation { resolved(.flashIn) }
    static var flashOut: Animation { resolved(.flashOut) }
    static var delta: Animation { resolved(.delta) }
    static var draw: Animation { resolved(.draw) }
    static var fade: Animation { resolved(.fade) }

    /// Delay between the contents of consecutive rows, in seconds.
    static let stagger: Double = 0.035
}
