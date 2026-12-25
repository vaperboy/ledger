import CoreGraphics

enum CityMapTones {
    static let ground: UInt32 = 0x739F51
    static let eveningWash: Double = 0.12
    static let road: UInt32 = 0x55595F
    static let pavement: UInt32 = 0xD9D4C7
    static let lineWhite: UInt32 = 0xF4F4F0
    static let lineYellow: UInt32 = 0xF2C230
    static let cycle: UInt32 = 0xB65A4A
    static let stop: UInt32 = 0xE5382B
    static let go: UInt32 = 0x3FCF6A
    static let tuft: UInt32 = 0x4F7C38
    static let block: UInt32 = 0xE6E0D2
    static let bridge: UInt32 = 0xE9E1D0
    static let mown: UInt32 = 0x9FD15A
    static let mownStripe: UInt32 = 0xB0DE69
    static let plotLine: UInt32 = 0xFFA51F
    static let paving: UInt32 = 0xCDC8BD
    static let card: UInt32 = 0xFBF5E6
    static let glass: UInt32 = 0x10291D
    static let glassInk: UInt32 = 0xF2F6F0
    static let glassLit: UInt32 = 0xF2C55C
    static let coats: [UInt32] = [0x2F5D8C, 0xA33D34, 0x2E6B45, 0x3A3A44]
    static let flat: UInt32 = 0xE9E6DD
    static let flatLine: UInt32 = 0xC5CDB9
    static let mine: UInt32 = 0xE4472F
    static let freeBuilding: UInt32 = 0x2F7FD1
    static let offer: UInt32 = 0xF0B429
    static let sign: UInt32 = 0x1C6B40
    static let quiet: UInt32 = 0x6B7568
    static let usualInk: UInt32 = 0x8A6A0B
    static let well: UInt32 = 0xEAE5D6
    static let soft: UInt32 = 0xE2EEDF
    static let listTop: UInt32 = 0x16372A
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
            r += (232 - r) * 0.72
            g += (237 - g) * 0.72
            b += (240 - b) * 0.72
        }
        if evening {
            r = r * 0.9
            g = g * 0.92 + 2
            b = b * 0.94 + 6
        }
        return CGColor(srgbRed: min(max(r, 0), 255) / 255, green: min(max(g, 0), 255) / 255, blue: min(max(b, 0), 255) / 255, alpha: alpha)
    }
}

enum CityLandTones {
    static let meadow: [UInt32] = [0x6C9B4C, 0x86B161, 0x5E8C45, 0x94B866]
    static let forestFloor: UInt32 = 0x4A7340
    static let crops: [UInt32] = [0xC9B14E, 0x8FB04A, 0xD8C46A, 0x6F9A3E, 0xA98F52, 0xB7BE58]
    static let furrows: [UInt32] = [0xA88F38, 0x6E9035, 0xB7A34C, 0x52782C, 0x866C3A, 0x93993E]
    static let hedge: UInt32 = 0x3F6B33
    static let beach: UInt32 = 0xDCCF9E
    static let rock: UInt32 = 0x9B9A8C
    static let shallows: UInt32 = 0x4F9CB0
    static let water: UInt32 = 0x34789C
    static let deep: UInt32 = 0x26607F
    static let ripple: UInt32 = 0x9CCBDA
    static let paving: UInt32 = 0xB9B5A8
    static let square: UInt32 = 0xC9C2B0
    static let asphalt: UInt32 = 0x8A8D90
    static let stripe: UInt32 = 0xE9E9E2
    static let lawn: UInt32 = 0x5F9447
    static let soil: UInt32 = 0x8D7450
    static let flower: [UInt32] = [0xF2E9D8, 0xE7C04A, 0xD9708A]
    static let gravel: UInt32 = 0xD6C9A4
}
