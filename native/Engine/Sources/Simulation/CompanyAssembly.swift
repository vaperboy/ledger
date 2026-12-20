import Foundation
import GameCore
import Businesses

enum CompanyAssembly {
    enum Mode: Equatable {
        case home(opensAtOnce: Bool)
        case firstRun
    }

    struct Built {
        var premises: CompanySetup.PremisesResult?
        var report: CompanySetup.SetupReport
    }

    static func assemble(_ s: inout GameState, data: GameData, companyID id: Int, pick: NewCompanyPlan.Pick?, choices: SetupChoices, mode: Mode) -> Built {
        if let channel = choices.channel { SalesChannel.choose(&s, companyID: id, channel: channel) }
        var premises: CompanySetup.PremisesResult?
        if let pick, let i = s.companyIndex(id), let bd = data.catalog[s.companies[i].type], let k = bd.premisesKind, k != "none", k != "home",
           let l = CompanySetup.listings(for: s.companies[i], bd, World(state: s, data: data)).first(where: { $0.index == pick.listingIndex }) {
            premises = CompanySetup.setPremises(&s, companyID: id, listing: l, buy: pick.buy, data: data)
        }
        if let i = s.companyIndex(id) {
            var f = s.companies[i].value(CompanyKey.flags)
            f["stockShare"] = .number(choices.stock.share)
            s.companies[i].set(CompanyKey.flags, f)
        }
        var options = CompanySetup.SetupOptions(team: choices.team, optionalEquipment: choices.optionalEquipment, payrollMonthsReserve: 2)
        switch mode {
        case .home(let opensAtOnce):
            options.equipmentInPlace = !opensAtOnce
            options.teamInPlace = !opensAtOnce
            options.applyDocuments = false
            options.autoPremises = opensAtOnce && pick == nil
            options.buyProperty = false
        case .firstRun:
            options.autoPremises = pick == nil
        }
        return Built(premises: premises, report: CompanySetup.quickSetupReport(&s, companyID: id, data: data, options: options))
    }
}
