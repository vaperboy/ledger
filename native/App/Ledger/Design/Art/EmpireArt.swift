import Simulation

enum EmpireArt {
    static func trade(_ tradeID: String) -> MBArtKey { .file("trade." + tradeID) }

    static func logo(_ logoID: String) -> MBArtKey? {
        if logoID.isEmpty { return nil }
        return .cell(sheet: "logos", cell: ArtLibrary.logoKey(for: logoID) ?? logoID)
    }

    static func company(_ id: Int, in e: GameEngine) -> MBArtKey {
        if let l = logo(e.companyLogoID(companyID: id)) { return l }
        return trade(e.state.company(id)?.type ?? "")
    }
}
