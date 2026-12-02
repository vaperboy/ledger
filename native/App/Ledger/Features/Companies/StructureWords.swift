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

    static func tone(_ h: StructureNode.Health) -> AcctPill.Tone {
        switch h {
        case .thriving, .healthy: return .good
        case .tight: return .warn
        case .struggling: return .bad
        case .setup: return .neutral
        }
    }

    static func glyph(_ k: StructureNode.Kind) -> String {
        switch k {
        case .you: return Glyph.person
        case .chain, .headOffice, .branch: return Glyph.group
        case .company: return Glyph.home
        }
    }
}
