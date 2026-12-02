import SwiftUI
import GameCore
import Businesses
import Simulation

enum StructureWords {
    static func percent(_ p: Double) -> String { "\(Int(saturating: p.rounded()))%" }

    static func actionTitle(_ a: StructureNode.Action) -> String {
        switch a {
        case .decide(let n): return "Decide (\(n))"
        case .appointManager: return "Appoint manager"
        case .fix(let why): return "Fix: " + why
        case .open: return "Open"
        }
    }

    static func glyph(_ k: StructureNode.Kind) -> String {
        switch k {
        case .you: return MBGlyph.person
        case .chain, .headOffice, .branch: return MBGlyph.group
        case .company: return MBGlyph.home
        }
    }
}
