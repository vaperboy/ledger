public enum AreaCrowds {
    public static func eventTonight(_ venue: AreaNeighbour, day: Int, seed: Int, tuning: AreaTuning = .bundled) -> Bool {
        guard let rule = tuning.crowd.venues[venue.category] else { return false }
        let weekend = tuning.crowd.weekend.contains(((day % 7) + 7) % 7)
        return AreaDraw.mille(seed: seed, key: venue.key, salt: day) < (weekend ? rule.weekendChance : rule.chance)
    }

    public static func footfallPercent(_ neighbours: [AreaNeighbour], day: Int, hour: Int, seed: Int, tuning: AreaTuning = .bundled) -> Int {
        guard tuning.crowd.hours.contains(hour) else { return 100 }
        let boost = neighbours.reduce(0) { (sum: Int, venue: AreaNeighbour) -> Int in
            guard let rule = tuning.crowd.venues[venue.category], venue.distance <= tuning.crowd.reach,
                  eventTonight(venue, day: day, seed: seed, tuning: tuning) else { return sum }
            let size = min(200, max(50, venue.m2 * 100 / max(1, rule.m2)))
            let near = AreaDraw.falloff(venue.distance, reach: tuning.crowd.reach, nextDoor: tuning.nextDoor)
            return sum + rule.percent * size * near / 100_000
        }
        return min(tuning.crowd.maxPercent, 100 + boost)
    }

    public static func earningsPercent(_ category: String, footfallPercent: Int, tuning: AreaTuning = .bundled) -> Int {
        100 + max(0, footfallPercent - 100) * (tuning.crowd.earnShare[category] ?? 0) / 100
    }
}
