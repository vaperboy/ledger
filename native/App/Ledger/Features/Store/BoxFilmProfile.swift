import Foundation
import Simulation

struct BoxFilmProfile {
    let lid: Double
    let back: SIMD3<Double>
    let fit: Double
    let centre: SIMD2<Double>

    static let ground: SIMD3<Double> = SIMD3(9, 8, 7) / 255

    static let table: [String: BoxFilmProfile] = [
        "box.cabinet": BoxFilmProfile(lid: 1.0, back: SIMD3(0.071, 0.067, 0.078), fit: 1.21, centre: SIMD2(0.55, 0.51)),
        "box.cardBasic": BoxFilmProfile(lid: 2.3, back: SIMD3(0.133, 0.141, 0.169), fit: 1.21, centre: SIMD2(0.49, 0.48)),
        "box.cardElite": BoxFilmProfile(lid: 1.0, back: SIMD3(0.110, 0.110, 0.129), fit: 0.91, centre: SIMD2(0.49, 0.56)),
        "box.cardPremium": BoxFilmProfile(lid: 1.5, back: SIMD3(0.133, 0.129, 0.149), fit: 1.02, centre: SIMD2(0.50, 0.50)),
        "box.elite": BoxFilmProfile(lid: 2.2, back: SIMD3(0.047, 0.043, 0.055), fit: 1.09, centre: SIMD2(0.50, 0.52)),
        "box.event.alpine": BoxFilmProfile(lid: 2.4, back: SIMD3(0.000, 0.008, 0.027), fit: 1.03, centre: SIMD2(0.51, 0.49)),
        "box.event.carnival": BoxFilmProfile(lid: 2.3, back: SIMD3(0.020, 0.012, 0.043), fit: 0.98, centre: SIMD2(0.50, 0.51)),
        "box.event.garden": BoxFilmProfile(lid: 2.2, back: SIMD3(0.004, 0.004, 0.016), fit: 1.04, centre: SIMD2(0.50, 0.52)),
        "box.event.harvest": BoxFilmProfile(lid: 1.8, back: SIMD3(0.031, 0.039, 0.055), fit: 1.01, centre: SIMD2(0.50, 0.52)),
        "box.event.hearts": BoxFilmProfile(lid: 1.8, back: SIMD3(0.024, 0.027, 0.055), fit: 1.05, centre: SIMD2(0.50, 0.53)),
        "box.event.heist": BoxFilmProfile(lid: 2.2, back: SIMD3(0.012, 0.024, 0.055), fit: 1.13, centre: SIMD2(0.51, 0.53)),
        "box.event.jungle": BoxFilmProfile(lid: 1.8, back: SIMD3(0.016, 0.027, 0.055), fit: 0.98, centre: SIMD2(0.50, 0.52)),
        "box.event.lunar": BoxFilmProfile(lid: 2.8, back: SIMD3(0.004, 0.008, 0.020), fit: 0.96, centre: SIMD2(0.49, 0.54)),
        "box.event.neon": BoxFilmProfile(lid: 1.8, back: SIMD3(0.024, 0.035, 0.071), fit: 0.86, centre: SIMD2(0.52, 0.52)),
        "box.event.newyear": BoxFilmProfile(lid: 2.2, back: SIMD3(0.000, 0.004, 0.024), fit: 1.04, centre: SIMD2(0.50, 0.50)),
        "box.event.space": BoxFilmProfile(lid: 2.4, back: SIMD3(0.016, 0.027, 0.063), fit: 0.81, centre: SIMD2(0.50, 0.57)),
        "box.event.winter": BoxFilmProfile(lid: 2.4, back: SIMD3(0.000, 0.000, 0.024), fit: 0.95, centre: SIMD2(0.50, 0.51)),
        "box.free": BoxFilmProfile(lid: 0.9, back: SIMD3(0.098, 0.078, 0.067), fit: 1.13, centre: SIMD2(0.47, 0.48)),
        "box.grand": BoxFilmProfile(lid: 0.6, back: SIMD3(0.122, 0.122, 0.141), fit: 1.06, centre: SIMD2(0.50, 0.49)),
    ]

    static func of(_ name: String) -> BoxFilmProfile? { table[name] }
}

struct BoxFilmPlan: Equatable {
    var price: Int
    var lid: Double

    var weight: Double { min(1, Double(price) / 200) }
    var lead: Double { 0.6 + 0.8 * weight }
    var rate: Double { min(2, max(0.7, lid / (0.7 + 1.2 * weight))) }
    var filmLead: Double { lid / rate }
}
