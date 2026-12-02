import Foundation
import SwiftUI


/// Drawn icon paths on a 24-unit grid, read by `SVGPathData`; stroked round-capped like SF Symbols light.
enum MBGlyph {
    static let ledgerMark = "M7 3.5 V17.5 C7 18.83 7.67 19.5 9 19.5 H21"
    static let rocket = "M12 3 C14.8 5 16.3 8.2 16.3 11.8 L14.8 16 H9.2 L7.7 11.8 C7.7 8.2 9.2 5 12 3 Z M12 8.3 A1.7 1.7 0 1 0 12 11.7 A1.7 1.7 0 1 0 12 8.3 M9.2 16 L7.5 19.5 L12 18 L16.5 19.5 L14.8 16"
    static let coin = "M11 4 A6 8 0 1 0 11 20 A6 8 0 1 0 11 4 M11 4 H13 A6 8 0 0 1 13 20 H11 M11 8.5 V15.5"
    static let coinIn = "M12 3 A3 3 0 1 0 12 9 A3 3 0 1 0 12 3 M12 11 V16 M9.5 13.5 L12 16 L14.5 13.5 M4 15 V20 H20 V15"
    static let coinOut = "M12 3 A3 3 0 1 0 12 9 A3 3 0 1 0 12 3 M12 16 V11 M9.5 13.5 L12 11 L14.5 13.5 M4 15 V20 H20 V15"
    static let crest = "M12 3 L19.5 5.5 V11 C19.5 15.8 16.4 19.3 12 21 C7.6 19.3 4.5 15.8 4.5 11 V5.5 Z"
    static let gavel = "M5 20 H13 M9 20 V15 M6 9 L12 3 L16 7 L10 13 Z M14 9 L19 14"
    static let scales = "M12 4 V20 M8 20 H16 M5 7 H19 M5 7 L2.5 13 M5 7 L7.5 13 M2.5 13 C3 15.5 7 15.5 7.5 13 Z M19 7 L16.5 13 M19 7 L21.5 13 M16.5 13 C17 15.5 21 15.5 21.5 13 Z"
    static let ballotBox = "M4 12 H20 V20 H4 Z M8 12 L6 5 H18 L16 12 M10 8 H14"
    static let podium = "M3 20 H21 M8 20 V12 H16 V20 M12 12 V6 M12 6 L16 8 L12 10"
    static let dome = "M4 20 H20 M6 20 V11 M10 20 V11 M14 20 V11 M18 20 V11 M3 11 H21 L12 4 Z"
    static let boardTable = "M8 8 H16 A2 2 0 0 1 18 10 V14 A2 2 0 0 1 16 16 H8 A2 2 0 0 1 6 14 V10 A2 2 0 0 1 8 8 Z M9 3.7 A1.3 1.3 0 1 0 9 6.3 A1.3 1.3 0 1 0 9 3.7 M15 3.7 A1.3 1.3 0 1 0 15 6.3 A1.3 1.3 0 1 0 15 3.7 M9 17.7 A1.3 1.3 0 1 0 9 20.3 A1.3 1.3 0 1 0 9 17.7 M15 17.7 A1.3 1.3 0 1 0 15 20.3 A1.3 1.3 0 1 0 15 17.7 M3.5 10.7 A1.3 1.3 0 1 0 3.5 13.3 A1.3 1.3 0 1 0 3.5 10.7 M20.5 10.7 A1.3 1.3 0 1 0 20.5 13.3 A1.3 1.3 0 1 0 20.5 10.7"
    static let handshake = "M2.5 9 L6.5 7 L10 10.5 M21.5 9 L17.5 7 L12.5 8.5 L9.5 11.5 C8.8 12.2 9.8 13.6 10.8 13 L13 11.5 M6.5 7 V14.5 L11 18.5 C11.7 19.1 12.8 18.6 12.6 17.7 M17.5 7 V14.5 L13.5 18"
    static let stamp = "M9 3.5 H15 V7 C15 9 13.5 9.5 13.5 11 H10.5 C10.5 9.5 9 9 9 7 Z M5 11 H19 V15 H5 Z M5 18.5 H19"
    static let till = "M4 11 H20 V20 H4 Z M6 11 V7 H14 V11 M15 11 V5 H19 V11 M7 14 H9 M11 14 H13 M15 14 H17 M7 17 H17"
    static let forSale = "M6 21 V4 M6 5 H19 M9 5 V8 M16 5 V8 M8 8 H18 V15 H8 Z M11 11.5 H15"
    static let lockedScreen = "M3 4.5 H21 V16 H3 Z M9 20 H15 M12 16 V20 M10 9.5 V8.5 A2 2 0 0 1 14 8.5 V9.5 M9 9.5 H15 V13.5 H9 Z"
    static let tornPaper = "M5 3 H11 L10 7 L12 10 L10.5 14 L12 18 L11 21 H5 Z M14 3 H19 V21 H15 L16 18 L14.5 14 L16 10 L14 7 Z"
    static let licence = "M10.5 15 H3.5 V4 H20.5 V15 H18.5 M7 8 H17 M7 11 H11 M14.5 11.5 A2.5 2.5 0 1 0 14.5 16.5 A2.5 2.5 0 1 0 14.5 11.5 M13 16 L12 21 L14.5 19.5 L17 21 L16 16"
    static let chartDown = "M4 6 L9 12 L13 9 L20 18 M15 18 H20 V13"
    static let factory = "M3 20 V11 L8 14 V11 L13 14 V11 L18 14 V4 H21 V20 Z M7 17 H9 M12 17 H14 M16 17 H18"
    static let emptyTray = "M3 13 L6 6 H18 L21 13 V19 H3 Z M3 13 H8.5 L10 15.5 H14 L15.5 13 H21"
    static let brokenLink = "M10 14 L7.5 16.5 A3.2 3.2 0 0 1 3 12 L5.5 9.5 M14 10 L16.5 7.5 A3.2 3.2 0 0 1 21 12 L18.5 14.5 M8 6 L9 3.5 M5 7.5 L3 6 M16 18 L15 20.5 M19 16.5 L21 18"
    static let contactless = "M6.83 9.17 A4 4 0 0 1 6.83 14.83 M8.95 7.05 A7 7 0 0 1 8.95 16.95 M11.07 4.93 A10 10 0 0 1 11.07 19.07 M13.19 2.81 A13 13 0 0 1 13.19 21.19"
    static let emptySearch = "M10.5 4 A6.5 6.5 0 1 0 10.5 17 A6.5 6.5 0 1 0 10.5 4 M15.3 15.3 L20.5 20.5"
    static let emptyTeam = "M9 8.5 A3 3 0 1 0 9 2.5 A3 3 0 1 0 9 8.5 M3 20 V17 A4 4 0 0 1 7 13 H11 A4 4 0 0 1 15 17 V20 M17 4 A3 3 0 0 1 17 10 M18.5 13.5 A4 4 0 0 1 21 17 V20"
    static let emptyApplicants = "M5 3 H15 L19 7 V21 H5 Z M15 3 V7 H19 M9 12 A2 2 0 1 0 9 16 A2 2 0 1 0 9 12 M13 16 H16 M13 12.5 H16 M8 20 V19 A1 1 0 0 1 9 18 H9"
    static let emptyContracts = "M5 3 H19 V21 H5 Z M8.5 8 H15.5 M8.5 11.5 H15.5 M8.5 15 H12 M13 18.5 C14 16.5 15 16.5 15.5 18 C16 19 17 17.5 17.5 17"
    static let emptyProjects = "M3 20 H21 M5 20 V9 L12 4 L19 9 V20 M9 20 V14 H15 V20 M12 4 V2"
    static let emptyLicences = "M3 5 H21 V19 H3 Z M6 9 H11 M6 12 H11 M6 15 H9 M14 9 A2.5 2.5 0 1 0 14 14 A2.5 2.5 0 1 0 14 9 M12.5 14 L12 18 L14 17 L16 18 L15.5 14"
}


enum SVGPathData {
    private static let lock = NSLock()
    private static var parsed: [String: Path] = [:]

    /// Glyph paths are parsed once per string; icons redraw often and parsing allocates.
    static func cached(_ d: String) -> Path {
        lock.lock()
        let hit: Path? = parsed[d]
        lock.unlock()
        if let hit { return hit }
        let p: Path = parse(d)
        lock.lock()
        parsed[d] = p
        lock.unlock()
        return p
    }

    static func parse(_ d: String) -> Path {
        let toks: [String] = tokens(d)
        var path = Path()
        var i = 0
        var cmd = ""
        var cur = CGPoint.zero
        var start = CGPoint.zero

        func num() -> CGFloat {
            guard i < toks.count else { return 0 }
            let v = Double(toks[i]) ?? 0
            i += 1
            return CGFloat(v)
        }

        while i < toks.count {
            if let f = toks[i].first, f.isLetter {
                cmd = toks[i]
                i += 1
                if cmd == "Z" || cmd == "z" {
                    path.closeSubpath()
                    cur = start
                    continue
                }
            }
            switch cmd {
            case "M", "m":
                let x = num(), y = num()
                let p = cmd == "M" ? CGPoint(x: x, y: y) : CGPoint(x: cur.x + x, y: cur.y + y)
                path.move(to: p); cur = p; start = p
                cmd = cmd == "M" ? "L" : "l"
            case "L", "l":
                let x = num(), y = num()
                let p = cmd == "L" ? CGPoint(x: x, y: y) : CGPoint(x: cur.x + x, y: cur.y + y)
                path.addLine(to: p); cur = p
            case "H", "h":
                let x = num()
                let p = CGPoint(x: cmd == "H" ? x : cur.x + x, y: cur.y)
                path.addLine(to: p); cur = p
            case "V", "v":
                let y = num()
                let p = CGPoint(x: cur.x, y: cmd == "V" ? y : cur.y + y)
                path.addLine(to: p); cur = p
            case "C", "c":
                let rel = cmd == "c"
                let ox: CGFloat = rel ? cur.x : 0
                let oy: CGFloat = rel ? cur.y : 0
                let x1 = num(), y1 = num(), x2 = num(), y2 = num(), x = num(), y = num()
                let c1 = CGPoint(x: ox + x1, y: oy + y1)
                let c2 = CGPoint(x: ox + x2, y: oy + y2)
                let p = CGPoint(x: ox + x, y: oy + y)
                path.addCurve(to: p, control1: c1, control2: c2); cur = p
            case "A", "a":
                let rel = cmd == "a"
                let rx = num(), ry = num()
                _ = num()
                let large = num() != 0
                let sweep = num() != 0
                let x = num(), y = num()
                let p = CGPoint(x: rel ? cur.x + x : x, y: rel ? cur.y + y : y)
                addArc(&path, from: cur, rx: rx, ry: ry, large: large, sweep: sweep, to: p)
                cur = p
            default:
                i += 1
            }
        }
        return path
    }

    private static func tokens(_ d: String) -> [String] {
        var out: [String] = []
        var cur = ""
        for ch in d {
            if ch.isLetter {
                if !cur.isEmpty { out.append(cur); cur = "" }
                out.append(String(ch))
            } else if ch == " " || ch == "," {
                if !cur.isEmpty { out.append(cur); cur = "" }
            } else if ch == "-" {
                if !cur.isEmpty { out.append(cur) }
                cur = "-"
            } else {
                cur.append(ch)
            }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    private static func addArc(_ path: inout Path, from p0: CGPoint, rx rx0: CGFloat, ry ry0: CGFloat, large: Bool, sweep: Bool, to p1: CGPoint) {
        if p0 == p1 { return }
        var rx: Double = Double(abs(rx0)), ry: Double = Double(abs(ry0))
        if rx == 0 || ry == 0 { path.addLine(to: p1); return }
        let x0 = Double(p0.x), y0 = Double(p0.y), x1 = Double(p1.x), y1 = Double(p1.y)
        let dx2: Double = (x0 - x1) / 2
        let dy2: Double = (y0 - y1) / 2
        let lambda: Double = (dx2 * dx2) / (rx * rx) + (dy2 * dy2) / (ry * ry)
        if lambda > 1 { let s = lambda.squareRoot(); rx *= s; ry *= s }
        let rx2: Double = rx * rx, ry2: Double = ry * ry
        let num: Double = rx2 * ry2 - rx2 * dy2 * dy2 - ry2 * dx2 * dx2
        let den: Double = rx2 * dy2 * dy2 + ry2 * dx2 * dx2
        let sign: Double = large == sweep ? -1 : 1
        let coef: Double = den == 0 ? 0 : sign * max(0, num / den).squareRoot()
        let cxp: Double = coef * rx * dy2 / ry
        let cyp: Double = -coef * ry * dx2 / rx
        let cx: Double = cxp + (x0 + x1) / 2
        let cy: Double = cyp + (y0 + y1) / 2
        let theta1: Double = atan2((dy2 - cyp) / ry, (dx2 - cxp) / rx)
        let theta2: Double = atan2((-dy2 - cyp) / ry, (-dx2 - cxp) / rx)
        var delta: Double = theta2 - theta1
        if !sweep && delta > 0 { delta -= 2 * Double.pi }
        if sweep && delta < 0 { delta += 2 * Double.pi }
        let n: Int = min(8, max(1, Int(saturating: (abs(delta) / (Double.pi / 2)).rounded(.up))))
        let step: Double = delta / Double(n)
        let k: Double = 4.0 / 3.0 * tan(step / 4)
        for j in 0..<n {
            let a1: Double = theta1 + Double(j) * step
            let a2: Double = a1 + step
            let c1 = CGPoint(x: cx + rx * (cos(a1) - k * sin(a1)), y: cy + ry * (sin(a1) + k * cos(a1)))
            let c2 = CGPoint(x: cx + rx * (cos(a2) + k * sin(a2)), y: cy + ry * (sin(a2) - k * cos(a2)))
            let end = CGPoint(x: cx + rx * cos(a2), y: cy + ry * sin(a2))
            path.addCurve(to: end, control1: c1, control2: c2)
        }
    }
}
