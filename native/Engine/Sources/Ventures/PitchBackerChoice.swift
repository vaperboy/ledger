import GameCore

public struct PitchBackerPick: Equatable, Sendable {
    public var pitchID: Int
    public var amount: Double
}

public enum PitchBackerChoice {
    public static let cashShareLimit = 0.05
    public static let goalShareWanted = 0.15
    public static let weeklyChancePerScore = 0.006
    public static let chanceCeiling = 0.4

    public static func attractiveness(_ pitch: Pitch) -> Double {
        pitch.style.appeal * (0.6 + pitch.progress)
    }

    public static func ticket(pitch: Pitch, cash: Double, leastBacking: Double) -> Double {
        let wanted = max(leastBacking, pitch.goal * goalShareWanted)
        let affordable = cash * cashShareLimit
        let size = min(wanted, affordable, pitch.room)
        let cents = VentureCents.cents(size)
        guard cents >= min(VentureCents.cents(leastBacking), VentureCents.cents(pitch.room)), cents > 0 else { return 0 }
        return VentureCents.amount(cents)
    }

    public static func costWeight(pitch: Pitch, cash: Double) -> Double {
        guard cash > 0 else { return 0 }
        return 1 / (1 + pitch.goal / (cash * 0.5))
    }

    public static func score(pitch: Pitch, cash: Double) -> Double {
        attractiveness(pitch) * costWeight(pitch: pitch, cash: cash)
    }

    public static func chance(pitch: Pitch, cash: Double) -> Double {
        min(chanceCeiling, weeklyChancePerScore * score(pitch: pitch, cash: cash))
    }

    public static func choose(backer: OwnerRef, cash: Double, pitches: [Pitch], week: Int, leastBacking: Double) -> PitchBackerPick? {
        let candidates = pitches.filter { $0.status == .open && $0.founder != backer && week < $0.deadlineWeek && $0.room > 0 }
        let ranked = candidates.sorted { score(pitch: $0, cash: cash) != score(pitch: $1, cash: cash) ? score(pitch: $0, cash: cash) > score(pitch: $1, cash: cash) : $0.id < $1.id }
        for pitch in ranked {
            guard roll(backer: backer, pitch: pitch.id, week: week) < chance(pitch: pitch, cash: cash) else { continue }
            let amount = ticket(pitch: pitch, cash: cash, leastBacking: leastBacking)
            if amount > 0 { return PitchBackerPick(pitchID: pitch.id, amount: amount) }
        }
        return nil
    }

    public static func roll(backer: OwnerRef, pitch: Int, week: Int) -> Double {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in "\(backer)|\(pitch)|\(week)".utf8 {
            hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211
        }
        hash ^= hash >> 33
        hash = hash &* 0xff51afd7ed558ccd
        hash ^= hash >> 33
        return Double(hash % 1_000_000) / 1_000_000
    }
}
