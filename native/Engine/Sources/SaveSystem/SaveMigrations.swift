import Foundation
import GameCore

public struct SaveMigration: Sendable {
    public let name: String
    public let apply: @Sendable ([String: JSONValue]) -> [String: JSONValue]

    public init(_ name: String, _ apply: @escaping @Sendable ([String: JSONValue]) -> [String: JSONValue]) {
        self.name = name
        self.apply = apply
    }
}

public enum SaveMigrations {
    public static let steps: [SaveMigration] = [
        SaveMigration("cap growing lists", SaveGrowth.capped),
        SaveMigration("retire old progression", ProgressionMigration.retiredProgressionMigrated),
        SaveMigration("release held week money", HeldMoneyMigration.released),
    ]
}
