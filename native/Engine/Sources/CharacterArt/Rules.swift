import Foundation

public struct RGB: Equatable, Sendable {
    public var r: Float, g: Float, b: Float
    public init(_ r: Float, _ g: Float, _ b: Float) { self.r = r; self.g = g; self.b = b }
}

public struct Shadow: Equatable, Sendable {
    public var dx: Double, dy: Double, blur: Float, strength: Float
    init(_ dx: Double, _ dy: Double, _ blur: Float, _ strength: Float) { self.dx = dx; self.dy = dy; self.blur = blur; self.strength = strength }
}

public struct HatRule: Equatable, Sendable {
    public var onSkull: Bool
    public var browGap: Double = 0
    public var raiseMax: Double = 0
    public var pressReach: Double
    public var pressRoom: Double
    public var pressLeast: Double
    public var fall: Double?
    public var wide: Double?
    public var inset: Double = 0
    public var besideHead: Bool = false
    public var shadow: [Shadow]?

    static let peak: [Shadow] = [Shadow(0, 2, 1.6, 0.46), Shadow(1, 9, 5, 0.36), Shadow(3, 24, 11, 0.34)]
    static let small: [Shadow] = [Shadow(0, 2, 1.6, 0.42), Shadow(1, 7, 5, 0.34)]
    static let ring: [Shadow] = [Shadow(0, 2, 1.6, 0.46), Shadow(1, 7, 5, 0.36)]

    public static let all: [String: HatRule] = [
        "brim": HatRule(onSkull: false, pressReach: 190, pressRoom: 26, pressLeast: 0.82),
        "brimslim": HatRule(onSkull: false, pressReach: 190, pressRoom: 26, pressLeast: 0.80, fall: 100),
        "cap": HatRule(onSkull: true, browGap: 9, raiseMax: 24, pressReach: 120, pressRoom: 18, pressLeast: 0.80, fall: 100, shadow: peak),
        "beanie": HatRule(onSkull: true, browGap: 16, raiseMax: 12, pressReach: 120, pressRoom: 22, pressLeast: 0.80, fall: 100, shadow: small),
        "high": HatRule(onSkull: true, browGap: 14, raiseMax: 12, pressReach: 120, pressRoom: 18, pressLeast: 0.80, fall: 100, shadow: small),
        "ring": HatRule(onSkull: true, browGap: 14, raiseMax: 0, pressReach: 120, pressRoom: 18, pressLeast: 0.80, shadow: ring),
        "helmet": HatRule(onSkull: true, browGap: 8, raiseMax: 8, pressReach: 330, pressRoom: 12, pressLeast: 0.55, fall: 150, wide: 34, inset: 36,
                          besideHead: true, shadow: small),
    ]
}

struct UnderHat {
    var reach: Double, round: Float, drop: Double, most: Double

    static let short = UnderHat(reach: 190, round: 0, drop: 26, most: 200)
    static let byHair: [String: UnderHat] = [
        "curly": UnderHat(reach: 170, round: 0.5, drop: 0, most: 92),
        "afro": UnderHat(reach: 70, round: 0.8, drop: 26, most: 26),
        "waves": UnderHat(reach: 200, round: 0.45, drop: 0, most: 110),
        "bun": UnderHat(reach: 190, round: 0.5, drop: 14, most: 300),
        "tail": UnderHat(reach: 190, round: 0.5, drop: 14, most: 300),
    ]
    static let shortStyles: Set<String> = ["short", "side", "swept", "buzz", "pompadour", "undercut", "pixie", "topknot", "mohawk"]

    static func of(_ style: String) -> UnderHat {
        shortStyles.contains(style) ? short : byHair[style] ?? UnderHat(reach: 190, round: 0.5, drop: 0, most: 300)
    }
}

public enum CharacterRules {
    static let canvasWidth: Double = 1024
    static let headWidth: Double = 298
    static let headCentre: Double = 512
    static let chinY: Double = 636
    static let bodyPivotX: Double = 511.6

    public static let stackOrder: [String] = ["outfit.back", "hat.back", "hair.back", "person", "brows", "beard", "neck", "outfit", "neck.over", "scarf",
                                              "mask", "hair", "glasses", "hat"]
    static let behindScarf: Set<String> = ["hair.bun", "hair.tail"]

    public static let hairColourNames: [String] = ["black", "brown", "chestnut", "blond", "auburn", "grey", "white", "teal"]

    static let hairStops: [Float] = [0, 0.45, 0.80, 1]
    static let hairColours: [String: [RGB]] = [
        "black": [RGB(5, 3, 2), RGB(31, 23, 19), RGB(64, 50, 41), RGB(120, 94, 76)],
        "brown": [RGB(17, 10, 6), RGB(66, 44, 30), RGB(112, 78, 54), RGB(178, 134, 100)],
        "auburn": [RGB(24, 9, 5), RGB(88, 42, 25), RGB(142, 78, 48), RGB(210, 142, 100)],
        "chestnut": [RGB(20, 11, 6), RGB(84, 54, 34), RGB(138, 94, 62), RGB(202, 154, 114)],
        "white": [RGB(84, 78, 70), RGB(172, 165, 154), RGB(222, 216, 205), RGB(252, 248, 240)],
        "teal": [RGB(6, 24, 23), RGB(28, 78, 74), RGB(62, 134, 126), RGB(140, 200, 190)],
        "blond": [RGB(52, 32, 18), RGB(142, 104, 64), RGB(194, 154, 104), RGB(232, 202, 154)],
        "grey": [RGB(38, 32, 27), RGB(114, 103, 92), RGB(182, 169, 153), RGB(238, 228, 211)],
    ]
    static let hairBackShade: Float = 0.78
    static let hairHelmetShade: Float = 0.86
    static let hairWarmLight = RGB(0.170, 0.085, 0.015)
    static let hairCoolLight = RGB(-0.015, 0.000, 0.026)
    static let hairLightReach: Double = 170
    static let hairLightEase: Float = 1.3
    static let rootsTakeSkin: [String: Float] = ["chestnut": 0.34, "white": 0.30, "teal": 0.30, "black": 0.18, "brown": 0.30, "auburn": 0.36, "blond": 0.48, "grey": 0.30]
    static let rootsSkinShade: Float = 0.52
    static let browFollowsHair: [String: Float] = ["chestnut": 0.45, "white": 0.45, "teal": 0, "black": 0.25, "brown": 0.45, "auburn": 0.45, "blond": 0.40, "grey": 0.55]
    static let browToneOfHair: Float = 0.62
    static let browSilver: [String: (RGB, Float)] = ["white": (RGB(0.64, 0.52, 0.40), 0.45), "grey": (RGB(0.48, 0.38, 0.29), 0.40)]
    static let beardToneChannel: [String: Int] = ["white": 0, "grey": 0]
    static let beardTone: [String: (Float, Float)] = ["white": (0.17, 0.82), "grey": (0.17, 0.82), "blond": (0.16, 0.66)]
    static let beardStubble: [String: Float] = ["white": 0.40, "grey": 0.60, "blond": 0.55]

    static let shadowTint = RGB(0.30, 0.15, 0.10)
    static let beardShadow: [Shadow] = [Shadow(0, 1, 5, 0.30), Shadow(1, 5, 5, 0.14)]
    static let outfitShadow: [Shadow] = [Shadow(0, 0, 8, 0.46), Shadow(1, 3, 3, 0.42), Shadow(5, 13, 11, 0.42)]
    static let hairShadow: [Shadow] = [Shadow(2, 4, 2.6, 0.36), Shadow(6, 15, 9, 0.44)]
    static let chinShadow: [Shadow] = [Shadow(0, 44, 15, 0.42)]
    static let glassesShadow: [Shadow] = [Shadow(1, 3, 1.8, 0.42), Shadow(3, 9, 5, 0.34)]
    static let armShadow: [Shadow] = [Shadow(0, 3, 2, 0.40)]
    static let maskShadow: [Shadow] = [Shadow(0, 2, 1.6, 0.44), Shadow(2, 7, 5, 0.34)]
    static let scarfShadow: [Shadow] = [Shadow(0, 0, 3, 0.34), Shadow(2, 6, 7, 0.40)]
    static let jewelShadow: [Shadow] = [Shadow(1, 2, 1.2, 0.46), Shadow(2, 5, 3, 0.30)]

    static let collarLiftFade: (Double, Double) = (760, 1100)
    static let clothWarm = RGB(1.20, 1.13, 1.04)
    static let clothCool = RGB(0.90, 0.93, 1.02)
    static let clothLightReach: Double = 330
    static let clothContrast: Float = 0.35
    static let clothContrastBlur: Float = 3
    static let rimWarm = RGB(0.115, 0.075, 0.035)
    static let rimCool = RGB(0.010, 0.016, 0.024)
    static let rimOffset: Double = 7
    static let rimBlur: Float = 4.5
    static let gradeLight: (Float, Float) = (1.04, 0.96)
}
