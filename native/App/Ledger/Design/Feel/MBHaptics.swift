import CoreHaptics
import QuartzCore
import Foundation

/// Plays `MBFeel` patterns on one Core Haptics engine, one feel per run-loop turn.
@MainActor
enum MBHaptics {
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "hapticsEnabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "hapticsEnabled") }
    }

    private static var engine: CHHapticEngine?
    private static var players: [MBFeel: CHHapticPatternPlayer] = [:]
    private static var holdPlayer: CHHapticAdvancedPatternPlayer?
    private static var pending: MBFeel?
    private static var flushScheduled = false
    private static var busyUntil: CFTimeInterval = 0
    private static var busyPriority = -1

    /// Asks for a feel; of all requests in one run-loop turn only the highest priority plays.
    static func play(_ feel: MBFeel) {
        guard enabled else { return }
        queue(feel)
    }

    /// Plays regardless of the settings switch, for the gallery.
    static func preview(_ feel: MBFeel) {
        queue(feel)
    }

    /// Starts the climbing hold pattern, stretched to the hold's length.
    static func startHold(duration: Double) {
        guard enabled, let engine = makeEngine() else { return }
        do {
            let pattern = try MBFeel.holdClimb.pattern(holdDuration: duration)
            let player = try engine.makeAdvancedPlayer(with: pattern)
            try? holdPlayer?.stop(atTime: CHHapticTimeImmediate)
            holdPlayer = player
            try engine.start()
            try player.start(atTime: CHHapticTimeImmediate)
            busyUntil = CACurrentMediaTime() + pattern.duration
            busyPriority = MBFeel.holdClimb.priority
        } catch {
            holdPlayer = nil
        }
    }

    /// Ends the hold pattern and plays its landing or its cancel.
    static func stopHold(landed: Bool) {
        try? holdPlayer?.stop(atTime: CHHapticTimeImmediate)
        holdPlayer = nil
        busyUntil = 0
        busyPriority = -1
        if enabled { queue(landed ? .holdLand : .holdCancel) }
    }

    private static func queue(_ feel: MBFeel) {
        if let current = pending, current.priority >= feel.priority { return }
        pending = feel
        guard !flushScheduled else { return }
        flushScheduled = true
        DispatchQueue.main.async { flush() }
    }

    private static func flush() {
        flushScheduled = false
        guard let feel = pending else { return }
        pending = nil
        let now = CACurrentMediaTime()
        if busyUntil > now, busyPriority > feel.priority { return }
        guard let engine = makeEngine() else { return }
        do {
            let pattern = try feel.pattern()
            let player: CHHapticPatternPlayer
            if let cached = players[feel] {
                player = cached
            } else {
                player = try engine.makePlayer(with: pattern)
                players[feel] = player
            }
            try engine.start()
            try player.start(atTime: CHHapticTimeImmediate)
            if feel.isLong {
                busyUntil = now + pattern.duration
                busyPriority = feel.priority
            }
        } catch {
            players[feel] = nil
        }
    }

    private static func makeEngine() -> CHHapticEngine? {
        if let engine { return engine }
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        guard let made = try? CHHapticEngine() else { return nil }
        made.playsHapticsOnly = true
        made.isAutoShutdownEnabled = true
        made.resetHandler = { Task { @MainActor in drop() } }
        made.stoppedHandler = { _ in Task { @MainActor in drop() } }
        engine = made
        return made
    }

    /// Forgets the engine and its players so the next play rebuilds them.
    private static func drop() {
        engine = nil
        players = [:]
        holdPlayer = nil
    }
}
