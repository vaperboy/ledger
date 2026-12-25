import Foundation
import Observation
import SwiftUI
import UIKit

@MainActor @Observable
final class MBMotionContext {
    static let shared = MBMotionContext()

    var reduceMotion: Bool = false
    var lowPower: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled
    var decorates: Bool { !reduceMotion && !lowPower }

    init() {
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSProcessInfoPowerStateDidChange,
            object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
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

@MainActor
enum MBMotion {
    enum Curve: CaseIterable {
        case enter, exit, pressDown, release, zoom, pill, tabContent, roll
        case gauge, reward, flashIn, flashOut, delta, draw, fade, reveal, dim
    }

    nonisolated static let tabStiffness: Double = 400
    nonisolated static let tabDamping: Double = 40
    nonisolated static let tabStretchPerSpeed: Double = 0.087
    nonisolated static let loopStart: Double = 0.05

    static let slide: Animation = .spring(response: 0.26, dampingFraction: 0.9)
    static let slideSeconds: Double = 0.5

    static func base(_ c: Curve) -> Animation {
        switch c {
        case .enter: return .spring(response: 0.40, dampingFraction: 0.94)
        case .exit: return .spring(response: 0.32, dampingFraction: 1.0)
        case .pressDown: return .easeOut(duration: 0.09)
        case .release: return .spring(response: 0.30, dampingFraction: 1.0)
        case .zoom: return .spring(response: 0.42, dampingFraction: 0.86)
        case .pill: return slide
        case .tabContent: return slide
        case .roll: return .spring(response: 0.50, dampingFraction: 0.82)
        case .gauge: return .spring(response: 0.60, dampingFraction: 0.90)
        case .reward: return .spring(response: 0.45, dampingFraction: 0.65)
        case .flashIn: return .easeOut(duration: 0.12)
        case .flashOut: return .easeInOut(duration: 0.48)
        case .delta: return .easeOut(duration: 0.90)
        case .draw: return .easeOut(duration: 0.60)
        case .fade: return .easeInOut(duration: 0.15)
        case .reveal: return .easeOut(duration: 0.25)
        case .dim: return .easeInOut(duration: 0.40)
        }
    }

    enum Ease { case linear, easeIn, easeOut, easeInOut }

    nonisolated static let quick: Double = 0.15
    nonisolated static let short: Double = 0.25
    nonisolated static let medium: Double = 0.4
    nonisolated static let long: Double = 0.6
    nonisolated static let sweep: Double = 1.2
    nonisolated static let ambient: Double = 2.0

    nonisolated static let pulseFast: Double = 0.9
    nonisolated static let pulseCalm: Double = 1.6
    nonisolated static let pulseSlow: Double = 2.6
    nonisolated static let pulseDrift: Double = 4.2

    static func timed(_ ease: Ease, _ seconds: Double, _ ctx: MBMotionContext = .shared) -> Animation {
        shared(curve(ease, seconds), ctx)
    }

    static func breathe(_ seconds: Double, _ ctx: MBMotionContext = .shared) -> Animation {
        shared(.easeInOut(duration: seconds).repeatForever(autoreverses: true), ctx)
    }

    static func cycle(_ seconds: Double, _ ctx: MBMotionContext = .shared) -> Animation {
        shared(.linear(duration: seconds).repeatForever(autoreverses: false), ctx)
    }

    nonisolated static func clock(_ seconds: Double) -> Animation {
        .linear(duration: seconds)
    }

    private static func shared(_ animation: Animation, _ ctx: MBMotionContext) -> Animation {
        ctx.reduceMotion ? base(.fade) : animation
    }

    private static func curve(_ ease: Ease, _ seconds: Double) -> Animation {
        switch ease {
        case .linear: return .linear(duration: seconds)
        case .easeIn: return .easeIn(duration: seconds)
        case .easeOut: return .easeOut(duration: seconds)
        case .easeInOut: return .easeInOut(duration: seconds)
        }
    }

    static let stagger: Double = 0.035
    static let staggerSteps: Int = 4

    static func staggerDelay(index: Int, reduceMotion: Bool) -> Double {
        reduceMotion ? 0 : Double(min(max(index, 0), staggerSteps)) * stagger
    }

    static let sheetOutSeconds: Double = 0.45

    static var speed: Double { 1 / TestHooks.shared.slow }

    static func resolved(_ c: Curve, _ ctx: MBMotionContext = .shared) -> Animation {
        var curve = c
        if ctx.reduceMotion {
            switch c {
            case .flashIn, .flashOut, .pressDown, .release: break
            default: curve = .fade
            }
        }
        return base(curve).speed(speed)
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
    static var reveal: Animation { resolved(.reveal) }
    static var dim: Animation { resolved(.dim) }
    @MainActor static func sleep(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * TestHooks.shared.slow * 1_000_000_000))
    }

    @MainActor static func elapsed(_ now: Date, since start: Date) -> Double {
        now.timeIntervalSince(start) / TestHooks.shared.slow
    }

}
