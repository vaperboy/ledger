import SwiftUI
import Simulation

enum SeasonColor {
    static let gold = Color(hex: 0xF0D49A)

    static func of(_ season: Int) -> Color {
        let rewards: [SeasonReward] = SeasonCatalog.all.first { (d: SeasonDef) -> Bool in d.number == season }?.rewards ?? []
        let hex: UInt32 = rewards.first { (r: SeasonReward) -> Bool in r.premium && !r.colors.isEmpty }?.colors.first ?? 0x4B1FA8
        return Color(hex: hex).mix(with: .black, by: 0.4)
    }
}
