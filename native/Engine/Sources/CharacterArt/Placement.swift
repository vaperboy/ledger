import Foundation

public struct Face: Equatable, Sendable {
    public var pupilL, pupilR, earL, earR, bridge, crown: Point
    public var browY, headL, headR, tilt: Double
}

public enum Placement {
    static let glassesScale: (Double, Double) = (0.92, 1.08)
    static let lensBelowPupil = 0.045
    static let hatSeat = 0.735
    static let maskScale: (Double, Double) = (0.94, 1.06)
    static let scarfFollowsEyes = 0.5
    static let masterHead = (left: 391.0, right: 641.0, bridgeY: 450.5)

    static func point(_ v: [Double]?, _ fallback: Point) -> Point { v.map { Point($0[0], $0[1]) } ?? fallback }

    public static func face(_ manifest: CharacterManifest, person: String) -> Face {
        let a = manifest.entries[person]?.anchors
        let left = point(a?.pupil_l, Point(470, 450)), right = point(a?.pupil_r, Point(579, 452))
        return Face(pupilL: left, pupilR: right, earL: point(a?.ear_l, Point(391, 443)), earR: point(a?.ear_r, Point(641, 450)),
                    bridge: point(a?.bridge, Point((left.x + right.x) / 2, (left.y + right.y) / 2)), crown: point(a?.crown, Point(522, 281)),
                    browY: a?.brow_y ?? 412, headL: a?.head_l ?? 391, headR: a?.head_r ?? 641, tilt: a?.tilt ?? 1.6)
    }

    static func eyePair(_ face: Face, _ first: Point, _ second: Point, range: (Double, Double), below: Double) -> (Affine, Double) {
        let ex = face.pupilR.x - face.pupilL.x, ey = face.pupilR.y - face.pupilL.y
        let lx = second.x - first.x, ly = second.y - first.y
        let eyes = hypot(ex, ey)
        let scale = min(max(eyes / hypot(lx, ly), range.0), range.1)
        let turn = (atan2(ey, ex) - atan2(ly, lx)) * 180 / Double.pi
        let from = Point((first.x + second.x) / 2, (first.y + second.y) / 2)
        let to = Point((face.pupilL.x + face.pupilR.x) / 2, (face.pupilL.y + face.pupilR.y) / 2 + below * eyes)
        return (Affine.similarity(from, to, scale: scale, turn: turn), scale)
    }

    public static func glasses(_ manifest: CharacterManifest, person: String, item: String) -> (Affine, Double)? {
        guard let a = manifest.entries[item]?.anchors, let l = a.lens_l, let r = a.lens_r else { return nil }
        return eyePair(face(manifest, person: person), Point(l[0], l[1]), Point(r[0], r[1]), range: glassesScale, below: lensBelowPupil)
    }

    public static func mask(_ manifest: CharacterManifest, person: String, item: String) -> Affine? {
        guard let a = manifest.entries[item]?.anchors, let l = a.eye_l, let r = a.eye_r else { return nil }
        return eyePair(face(manifest, person: person), Point(l[0], l[1]), Point(r[0], r[1]), range: maskScale, below: 0).0
    }

    public static func scarf(_ manifest: CharacterManifest, person: String) -> Affine {
        let f = face(manifest, person: person)
        let scale = (f.headR - f.headL) / (masterHead.right - masterHead.left)
        let down = (0.5 * (f.pupilL.y + f.pupilR.y) - masterHead.bridgeY) * scarfFollowsEyes
        return Affine.similarity(Point(CharacterRules.headCentre, CharacterRules.chinY), Point(CharacterRules.headCentre, CharacterRules.chinY + down),
                                 scale: scale, turn: 0)
    }

    public static func rule(_ manifest: CharacterManifest, hat: String) -> HatRule {
        HatRule.all[manifest.entries[hat]?.rule ?? "brim"] ?? HatRule.all["brim"]!
    }

    public static func brimPoints(_ manifest: CharacterManifest, hat: String, _ m: Affine) -> [Point] {
        (manifest.entries[hat]?.brim_line ?? []).map { m.apply(Point($0[0], $0[1])) }
    }

    static func line(_ points: [Point], at x: Double) -> Double {
        guard let first = points.first, let last = points.last else { return 0 }
        if x <= first.x { return first.y }
        if x >= last.x { return last.y }
        var lo = 0, hi = points.count - 1
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if points[mid].x <= x { lo = mid } else { hi = mid }
        }
        let span = points[hi].x - points[lo].x
        return span <= 0 ? points[lo].y : points[lo].y + (points[hi].y - points[lo].y) * (x - points[lo].x) / span
    }

    public static func hat(_ manifest: CharacterManifest, person: String, hat: String) -> Affine? {
        guard let seat = manifest.entries[hat]?.anchors, let at = seat.seat, let headWidth = seat.head_w else { return nil }
        let f = face(manifest, person: person)
        let r = rule(manifest, hat: hat)
        let scale = (f.headR - f.headL) / headWidth
        let turn = f.tilt - (seat.tilt ?? 1.6)
        let middle = 0.5 * (f.headL + f.headR)
        if r.onSkull {
            var m = Affine.similarity(Point(at[0], at[1]), Point(middle, f.crown.y), scale: scale, turn: turn)
            let brim = brimPoints(manifest, hat: hat, m)
            var low = -Double.greatestFiniteMagnitude
            for x in Int(CharacterRules.headCentre) - 60..<Int(CharacterRules.headCentre) + 60 { low = max(low, Double(Float(line(brim, at: Double(x))))) }
            m.ty -= min(max(low - (f.browY - r.browGap), 0), r.raiseMax)
            return m
        }
        return Affine.similarity(Point(at[0], at[1]), Point(middle, f.crown.y + hatSeat * (f.browY - f.crown.y)), scale: scale, turn: turn)
    }
}
