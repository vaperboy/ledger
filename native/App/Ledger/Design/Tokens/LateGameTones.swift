import SwiftUI

enum LateGameTones {
    static let posters: [UInt32] = [0xD9462F, 0x2563A8, 0x1F7A52, 0x6E3178, 0xC98A1E, 0x232830, 0xA8324A, 0x0F6E78,
                                    0x7A4A2B, 0x4252A8, 0x5C7A2E, 0xB0552A, 0x32525C, 0x8A2F6B, 0x1C4532, 0x55504A]
    static let shown = 6

    static func poster(_ index: Int) -> Color { Color(hex: posters[max(0, min(posters.count - 1, index))]) }

    static let posterInk = Color(hex: 0xFFFFFF)
    static let wall = Color(hex: 0x7A2E45)
    static let floor = Color(hex: 0x5A3320)
    static let gold = Color(hex: 0xC79A45)
    static let plinth = Color(hex: 0xF0E6D2)
}
