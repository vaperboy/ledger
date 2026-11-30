import AVFoundation
import Foundation

/// Players built off the main actor and handed over once.
private struct PlayerBatch: @unchecked Sendable {
    let players: [String: [AVAudioPlayer]]
}

/// The game's sound player: silent with the ring switch off, mixes with the player's music.
@MainActor
enum MBSound {
    private static let enabledKey = "soundsEnabled"
    private static let volumeKey = "soundVolume"
    private static let maxVoices = 3
    private static let restartGap: CFTimeInterval = 0.06

    private static var pool: [String: [AVAudioPlayer]] = [:]
    private static var missing: Set<String> = []
    private static var lastStart: [String: CFTimeInterval] = [:]
    private static var levels: [String: Double] = [:]
    private static var sessionReady = false
    private static var preloaded = false

    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// Same switch as `isEnabled`.
    static var enabled: Bool {
        get { isEnabled }
        set { isEnabled = newValue }
    }

    static var volume: Double {
        get {
            let stored = UserDefaults.standard.object(forKey: volumeKey) as? Double ?? 0.7
            return min(1, max(0, stored))
        }
        set {
            let clamped = min(1, max(0, newValue))
            UserDefaults.standard.set(clamped, forKey: volumeKey)
            for players in pool.values {
                for player in players { player.volume = Float(clamped) }
            }
        }
    }

    static func play(_ cue: MBSoundCue) {
        guard isEnabled else { return }
        start(cue)
    }

    /// Plays a cue even with sounds off, for the gallery.
    static func preview(_ cue: MBSoundCue) {
        start(cue)
    }

    /// Fades a running cue out; used for the hold and box-build loops.
    static func stop(_ cue: MBSoundCue) {
        guard let players = pool[cue.fileName] else { return }
        for player in players where player.isPlaying {
            player.setVolume(0, fadeDuration: 0.04)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { player.stop() }
        }
    }

    /// Builds the players for the most used cues off the main actor.
    static func preload() {
        guard !preloaded else { return }
        preloaded = true
        let names = [MBSoundCue.tap, .tapMain, .select, .toast, .coinIn(.s), .coinOut(.s)].map(\.fileName)
        Task.detached(priority: .utility) {
            var built: [String: [AVAudioPlayer]] = [:]
            for name in names {
                let players = makePlayers(name)
                if !players.isEmpty { built[name] = players }
            }
            let batch = PlayerBatch(players: built)
            await MainActor.run {
                for (name, players) in batch.players where pool[name] == nil {
                    pool[name] = players
                }
            }
        }
    }

    private static func start(_ cue: MBSoundCue) {
        prepareSession()
        preload()
        let name = cue.fileName
        let now = CACurrentMediaTime()
        if let last = lastStart[name], now - last < restartGap { return }
        guard let players = players(for: name),
              let free = players.first(where: { !$0.isPlaying }) else { return }
        levels[name] = cue.level
        if playingCount() >= maxVoices {
            guard let quietest = quietestPlaying(below: cue.level) else { return }
            quietest.stop()
        }
        lastStart[name] = now
        free.volume = Float(volume)
        free.currentTime = 0
        free.play()
    }

    private static func prepareSession() {
        guard !sessionReady else { return }
        sessionReady = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    private static func players(for name: String) -> [AVAudioPlayer]? {
        if let existing = pool[name] { return existing }
        guard !missing.contains(name) else { return nil }
        let made = makePlayers(name)
        if made.isEmpty {
            missing.insert(name)
            return nil
        }
        pool[name] = made
        return made
    }

    nonisolated private static func makePlayers(_ name: String) -> [AVAudioPlayer] {
        guard let url = Bundle.main.url(forResource: name, withExtension: "caf") else { return [] }
        var made: [AVAudioPlayer] = []
        for _ in 0..<2 {
            guard let player = try? AVAudioPlayer(contentsOf: url) else { continue }
            if name == "box_build" { player.numberOfLoops = -1 }
            player.prepareToPlay()
            made.append(player)
        }
        return made
    }

    private static func playingCount() -> Int {
        pool.values.reduce(0) { $0 + $1.filter(\.isPlaying).count }
    }

    /// The playing player with the lowest level that is below `level`, if any.
    private static func quietestPlaying(below level: Double) -> AVAudioPlayer? {
        var best: (player: AVAudioPlayer, level: Double)?
        for (name, players) in pool {
            let own = levels[name] ?? 0
            guard own < level else { continue }
            for player in players where player.isPlaying {
                if best == nil || own < best!.level { best = (player, own) }
            }
        }
        return best?.player
    }
}
