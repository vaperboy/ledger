import SwiftUI

enum LootLight {
    static let brass: (red: Double, green: Double, blue: Double) = (red: 0.941, green: 0.831, blue: 0.604)

    static func shade(_ k: Double) -> Color {
        let x: Double = min(1, max(0, k))
        return Color(red: ClipGrade.smokeRed + (brass.red - ClipGrade.smokeRed) * x,
                     green: ClipGrade.smokeGreen + (brass.green - ClipGrade.smokeGreen) * x,
                     blue: ClipGrade.smokeBlue + (brass.blue - ClipGrade.smokeBlue) * x)
    }
}
