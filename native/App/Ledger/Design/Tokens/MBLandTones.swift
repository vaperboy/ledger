import SwiftUI

struct MBSolid: Sendable {
    var top: Color
    var left: Color
    var right: Color
    var window: Color
}

enum MBLandTone {
    static let outskirts = Color(hex: 0xE1E9DB)
    static let district = Color(hex: 0xD9E3D2)
    static let block = Color(hex: 0xFFFFFF, opacity: 0.5)
    static let road = Color(hex: 0xFFFFFF)
    static let river = Color(hex: 0x9CC4D6)
    static let park = Color(hex: 0xB9D6A8)
    static let border = Color(hex: 0xFFFFFF)
    static let selectedBorder = Color(hex: 0x1C5C3C)
    static let halo = Color(hex: 0xF5F8F2)
    static let label = Color(hex: 0x17261D)
    static let labelSoft = Color(hex: 0x31463A)
    static let ramp: [Color] = [Color(hex: 0xDCE9D4), Color(hex: 0xB7D6B4), Color(hex: 0x94C09A), Color(hex: 0x6FA77E)]

    static let survey = Color(hex: 0xDCE8D2)
    static let contour = Color(hex: 0xC6D8BB)
    static let plotFill = Color(hex: 0xF3F8EC)
    static let plotLine = Color(hex: 0x1C5C3C)
    static let tree = Color(hex: 0x8DB880)
    static let kerb = Color(hex: 0xC7CFC3)
    static let bay = Color(hex: 0xAAB8A4)
    static let cars: [Color] = [Color(hex: 0xE7B93F), Color(hex: 0xFFFFFF), Color(hex: 0x6C8FA8), Color(hex: 0xD8735A)]
    static let crate = Color(hex: 0xC99A2E)

    static let emptyFill = Color(hex: 0xCFE3BF)
    static let crane = Color(hex: 0x8C2F1F)
    static let flats = MBSolid(top: Color(hex: 0xF4EBDD), left: Color(hex: 0xC9AE8C), right: Color(hex: 0xE2CDAF), window: Color(hex: 0x5C4A35))
    static let shop = MBSolid(top: Color(hex: 0xF6E3DC), left: Color(hex: 0xB4533C), right: Color(hex: 0xD8735A), window: Color(hex: 0xFFE9B8))
    static let house = MBSolid(top: Color(hex: 0xFFFFFF), left: Color(hex: 0xC7CCD0), right: Color(hex: 0xE9ECEE), window: Color(hex: 0x50606B))
    static let store = MBSolid(top: Color(hex: 0xDDE3E6), left: Color(hex: 0x8E9BA3), right: Color(hex: 0xB4BFC5), window: Color(hex: 0x5D6B74))
    static let site = MBSolid(top: Color(hex: 0xEFD9A0), left: Color(hex: 0xC99A2E), right: Color(hex: 0xE7B93F), window: Color(hex: 0x7A5B12))
    static let office = MBSolid(top: Color(hex: 0xE3EEF4), left: Color(hex: 0x4E7D99), right: Color(hex: 0x76A3BD), window: Color(hex: 0xEAF6FF))
    static let farm = MBSolid(top: Color(hex: 0xEFE6C8), left: Color(hex: 0x8F4A32), right: Color(hex: 0xB5623F), window: Color(hex: 0xF4E3B0))
    static let roofRight = Color(hex: 0x8A4B3A)
    static let roofLeft = Color(hex: 0x6E3A2C)
}

enum MBPrintTone {
    static let line = Color(hex: 0xFFFFFF)
    static let lineSoft = Color(hex: 0xFFFFFF, opacity: 0.55)
    static let grid = Color(hex: 0xFFFFFF, opacity: 0.07)
    static let fill = Color(hex: 0xFFFFFF, opacity: 0.10)
    static let built = Color(hex: 0xFFFFFF, opacity: 0.26)
    static let night = Color(hex: 0x091E40, opacity: 0.45)
    static let lamp = Color(hex: 0xFFD84A)
    static let card = Color(hex: 0xFFFFFF)
    static let cardInk = Color(hex: 0x12305C)
}

enum MBPaperTone {
    static let desk = Color(hex: 0x34393C)
    static let deskInk = Color(hex: 0xFFFFFF)
    static let sheet = Color(hex: 0xFFFFFF)
    static let seal = Color(hex: 0x1C5C3C)
    static let stamp = Color(hex: 0xA8261C)
    static let pad = Color(hex: 0xF3F5F9)
    static let rule = Color(hex: 0x8C95A4)
    static let dots = Color(hex: 0x9AA0A6)
}

enum MBLandShape {
    static let runOff: CGFloat = 900
    static let sheet: CGFloat = 22
    static let chip: CGFloat = 10
    static let printCard: CGFloat = 8
    static let cell: CGFloat = 3
    static let paper: CGFloat = 3
    static let pad: CGFloat = 8
    static let car: CGFloat = 4
}
