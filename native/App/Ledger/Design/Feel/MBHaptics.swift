import CoreHaptics
import CoreFoundation
import Foundation

struct MBHapticGate {
    private var requests: [MBFeel] = []
    private var busyUntil: TimeInterval = 0
    private var busyFeel: MBFeel?
    var holdLength: Double = 1.10

    var hasPending: Bool { !requests.isEmpty }

    mutating func request(_ f: MBFeel) {
        requests.append(f)
    }

    mutating func release() {
        busyUntil = 0
        busyFeel = nil
    }

    mutating func flush(now: TimeInterval) -> MBFeel? {
        var best: MBFeel?
        for feel in requests where best == nil || feel.priority > best!.priority {
            best = feel
        }
        requests.removeAll()
        guard let feel = best else { return nil }
        if feel == .holdLand || feel == .holdCancel, busyFeel == .holdClimb {
            release()
        }
        if busyUntil > now, let playing = busyFeel, feel.priority < playing.priority {
            return nil
        }
        if feel.isLong {
            busyUntil = now + (feel == .holdClimb ? holdLength : feel.length)
            busyFeel = feel
        } else if busyUntil <= now {
            release()
        }
        return feel
    }
}

@MainActor
enum MBHaptics {
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "hapticsEnabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "hapticsEnabled") }
    }

    private static var engine: CHHapticEngine?
    private static var players: [String: CHHapticPatternPlayer] = [:]
    private static var holdPlayer: CHHapticAdvancedPatternPlayer?
    private static var gate = MBHapticGate()
    private static var holdDuration = 1.10
    private static var observer: CFRunLoopObserver?

    static func play(_ feel: MBFeel) {
        guard enabled else { return }
        queue(feel)
    }

    static func play(_ feel: MBFeel, duration: Double) {
        guard enabled else { return }
        if feel == .holdClimb { holdDuration = duration }
        queue(feel)
    }

    static func preview(_ feel: MBFeel) {
        queue(feel)
    }

    static func stop(_ feel: MBFeel) {
        guard feel == .holdClimb else { return }
        try? holdPlayer?.stop(atTime: CHHapticTimeImmediate)
        holdPlayer = nil
        gate.release()
    }

    static func startHold(duration: Double) {
        play(.holdClimb, duration: duration)
    }

    static func stopHold(landed: Bool) {
        stop(.holdClimb)
        play(landed ? .holdLand : .holdCancel)
    }

    static func money(_ change: Double, netWorthBefore: Double, duringDayTurn: Bool) {
        guard !duringDayTurn,
              let size = MBMoneySize.of(change: change, netWorthBefore: netWorthBefore) else { return }
        play(change > 0 ? .moneyIn(size) : .moneyOut(size))
    }

    private static func queue(_ feel: MBFeel) {
        gate.request(feel)
        installObserver()
    }

    private static func installObserver() {
        guard observer == nil else { return }
        let made = CFRunLoopObserverCreateWithHandler(
            nil, CFRunLoopActivity.beforeWaiting.rawValue, true, Int.max - 1
        ) { _, _ in
            MainActor.assumeIsolated { flush() }
        }
        observer = made
        CFRunLoopAddObserver(CFRunLoopGetMain(), made, .commonModes)
    }

    private static func flush() {
        guard gate.hasPending else { return }
        gate.holdLength = holdDuration
        guard let feel = gate.flush(now: CFAbsoluteTimeGetCurrent()) else { return }
        if feel == .holdLand || feel == .holdCancel {
            try? holdPlayer?.stop(atTime: CHHapticTimeImmediate)
            holdPlayer = nil
        }
        guard let engine = makeEngine() else { return }
        do {
            try engine.start()
            if feel == .holdClimb, holdDuration != 1.10 {
                let pattern = try feel.pattern(holdDuration: holdDuration)
                let player = try engine.makeAdvancedPlayer(with: pattern)
                try? holdPlayer?.stop(atTime: CHHapticTimeImmediate)
                holdPlayer = player
                try player.start(atTime: CHHapticTimeImmediate)
                return
            }
            let player: CHHapticPatternPlayer
            if let cached = players[feel.name] {
                player = cached
            } else {
                player = try engine.makePlayer(with: try feel.pattern())
                players[feel.name] = player
            }
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            players[feel.name] = nil
        }
    }

    private static func makeEngine() -> CHHapticEngine? {
        if let engine { return engine }
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        guard let made = try? CHHapticEngine() else { return nil }
        made.playsHapticsOnly = true
        made.isAutoShutdownEnabled = true
        made.resetHandler = { Task { @MainActor in rebuild() } }
        made.stoppedHandler = { _ in Task { @MainActor in rebuild() } }
        engine = made
        return made
    }

    private static func rebuild() {
        players = [:]
        holdPlayer = nil
        gate.release()
        try? engine?.start()
    }
}
