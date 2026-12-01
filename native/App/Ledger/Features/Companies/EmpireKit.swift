import SwiftUI
import Simulation

// One place that turns a company, trade or logo into the picture inside a crest well.
enum EmpireArt {
    static func trade(_ tradeID: String) -> MBArtKey { .file("trade." + tradeID) }

    static func logo(_ logoID: String) -> MBArtKey? {
        logoID.isEmpty ? nil : .cell(sheet: "logos", cell: ArtLibrary.logoKey(for: logoID) ?? logoID)
    }

    static func company(_ id: Int, in e: GameEngine) -> MBArtKey {
        logo(e.companyLogoID(companyID: id)) ?? trade(e.state.company(id)?.type ?? "")
    }
}
