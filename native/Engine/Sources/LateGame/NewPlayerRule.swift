import Foundation

public enum NewPlayerRule {
    public static func isProtected(playerDay: Int, level: Int, tuning: LateTuning = .bundled) -> Bool {
        playerDay < tuning.newPlayer.days && level < tuning.newPlayer.level
    }

    public static func reservedFactor(taken: Double, tuning: LateTuning = .bundled) -> Double {
        guard taken > 0, taken < 1 else { return 1 }
        return (taken + tuning.newPlayer.reservedShare * (1 - taken)) / taken
    }

    public static func mayTakeStarterPlace(playerDay: Int, level: Int, starterPlacesHeld: Int, tuning: LateTuning = .bundled) -> Bool {
        isProtected(playerDay: playerDay, level: level, tuning: tuning) && starterPlacesHeld < tuning.newPlayer.starterPlaces
    }

    public static func mayResellStarterPlace(daysHeld: Int, tuning: LateTuning = .bundled) -> Bool {
        daysHeld >= tuning.newPlayer.starterResaleDays
    }
}
