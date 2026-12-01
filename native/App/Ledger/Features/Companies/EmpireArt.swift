import Foundation
import Simulation

enum EmpireArt {
    static func trade(_ tradeID: String) -> MBArtKey { .file("trade." + tradeID) }

    static func logo(_ logoID: String) -> MBArtKey? {
        logoID.isEmpty ? nil : .cell(sheet: "logos", cell: ArtLibrary.logoKey(for: logoID) ?? logoID)
    }

    static func company(_ id: Int, in e: GameEngine) -> MBArtKey {
        logo(e.companyLogoID(companyID: id)) ?? trade(e.state.company(id)?.type ?? "")
    }
}

enum EmpireBuyerGlyph {
    static func icon(forBuyer name: String) -> MBIcon {
        let n: String = name.lowercased()
        if ["fund", "capital", "partners", "equity"].contains(where: { n.contains($0) }) { return .bank }
        if n.contains("rival") { return .flag }
        if n.contains("angel") || n.contains("investor") { return .star }
        return .person
    }
}
