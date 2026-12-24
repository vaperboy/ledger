import CoreGraphics

enum CityMapTones {
    static let ground: UInt32 = 0xB2CE97
    static let road: UInt32 = 0x6E737A
    static let pavement: UInt32 = 0xD9D4C7
    static let lineWhite: UInt32 = 0xF4F4F0
    static let lineYellow: UInt32 = 0xF2C230
    static let cycle: UInt32 = 0xB65A4A
    static let stop: UInt32 = 0xE5382B
    static let go: UInt32 = 0x3FCF6A
    static let grass: [UInt32] = [0xA9C78E, 0xBBD5A1]
    static let tuft: UInt32 = 0x739A5A
    static let flowers: [UInt32] = [0xF7F3E8, 0xF2D25A, 0xE79AB0]
    static let path: UInt32 = 0xE4D8B8
    static let block: UInt32 = 0xE6E0D2
    static let suburbBlock: UInt32 = 0xB6D29C
    static let water: UInt32 = 0x5C9DBE
    static let bridge: UInt32 = 0xE9E1D0
    static let fields: [UInt32] = [0xE7D58E, 0xB9D491, 0xCBB98A, 0xA5C98A]
    static let plot: UInt32 = 0xD9C28A
    static let plotLine: UInt32 = 0xE87828
    static let paving: UInt32 = 0xCDC8BD
    static let coats: [UInt32] = [0x2F5D8C, 0xA33D34, 0x2E6B45, 0x3A3A44]
    static let flat: UInt32 = 0xE9E6DD
    static let flatLine: UInt32 = 0xC5CDB9
    static let mine: UInt32 = 0xE4472F
    static let freeBuilding: UInt32 = 0x2F7FD1
    static let offer: UInt32 = 0xF0B429
    static let sign: UInt32 = 0x1C6B40
    static let ink: UInt32 = 0x17261D
    static let paper: UInt32 = 0xFFFFFF
    static let window: UInt32 = 0x54748A
    static let lit: UInt32 = 0xFFD36E
    static let dark: UInt32 = 0x5A6486
    static let site: UInt32 = 0xE7B93F
    static let roofs: [UInt32] = [0xB5523B, 0x7B6A5C, 0x94614A, 0x5F7480]
    static let walls: [[UInt32]] = [
        [0xEDE6DA, 0xC9DCE6, 0xF3EFE6, 0xB9CFDB, 0xE8D3BE],
        [0xE9C7A6, 0xE3A98A, 0xF0DDC2, 0xD98F70, 0xEBD3B0],
        [0xF0EBE0, 0xD8E3E4, 0xE9D9C4, 0xC7D8D9],
        [0xD5DCE0, 0xC2CCD2, 0xDDD3C4],
        [0xFBF8F1, 0xF1E7D8, 0xE6EDEA, 0xF6E3D6],
        [0xF6EBD8],
    ]

    static func colour(_ hex: UInt32, factor: Double = 1, evening: Bool = false, winter: Bool = false, alpha: Double = 1) -> CGColor {
        var r: Double = Double((hex >> 16) & 0xFF) * factor
        var g: Double = Double((hex >> 8) & 0xFF) * factor
        var b: Double = Double(hex & 0xFF) * factor
        if winter && g > r * 1.02 && g > b * 1.08 {
            r += (246 - r) * 0.82
            g += (250 - g) * 0.82
            b += (253 - b) * 0.82
        }
        if evening {
            r = r * 0.34 + 6
            g = g * 0.38 + 14
            b = b * 0.47 + 38
        }
        return CGColor(srgbRed: min(max(r, 0), 255) / 255, green: min(max(g, 0), 255) / 255, blue: min(max(b, 0), 255) / 255, alpha: alpha)
    }
}
