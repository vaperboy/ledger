import Foundation
import GameCore
import Finance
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

    static func takePickedPremises(_ s: inout GameState, data: GameData, companyID id: Int, pick: NewCompanyPlan.Pick?) -> CompanySetup.PremisesResult? {
        guard let pick, let i = s.companyIndex(id), let bd = data.catalog[s.companies[i].type], let k = bd.premisesKind, k != "none", k != "home" else { return nil }
        let before = s
        let found: CompanySetup.Listing? = pick.place.map { s.seatFoundingPlace($0, companyID: id, buy: pick.buy, data: data) }
            ?? CompanySetup.listings(for: s.companies[i], bd, World(state: s, data: data)).first(where: { $0.index == pick.listingIndex })
        guard let listing = found else { return pick.buy || pick.place != nil ? .bad : nil }
        var contract: PaymentContract?
        if pick.buy, pick.financing == .sellerContract {
            guard case .success(let draft) = PremisesContractDraft.make(s, data: data, companyID: id, listing: listing, cityID: nil, daily: nil) else { return .bad }
            contract = draft.contract
            s.nextID = max(s.nextID, draft.contract.id)
        }
        let result = CompanySetup.setPremises(&s, companyID: id, listing: listing, buy: pick.buy, data: data, sellerContract: contract)
        if result != .ok, pick.place != nil { s = before }
        return result
    }

    static func signFreePapers(_ s: inout GameState, data: GameData, companyID id: Int) {
        guard let co = s.company(id), let bd = data.catalog[co.type] else { return }
        let w = World(state: s, data: data)
        let free: [String] = Documents.needed(co, bd, w).filter { Documents.cost($0, company: co, bd, w) <= 0 }
        for doc in free { _ = Documents.applySigned(doc, companyID: id, state: &s, data: data) }
    }

    static func assemble(_ s: inout GameState, data: GameData, companyID id: Int, pick: NewCompanyPlan.Pick?, choices: SetupChoices, mode: Mode) -> Built {
        if let channel = choices.channel { SalesChannel.choose(&s, companyID: id, channel: channel) }
        if let i = s.companyIndex(id) {
            if !choices.colour.isEmpty { s.companies[i].set("hue", choices.colour) }
            if !choices.sign.isEmpty { s.companies[i].set("sign", choices.sign) }
            if !choices.backdrop.isEmpty { s.companies[i].set("backdrop", choices.backdrop) }
        }
        let premises = takePickedPremises(&s, data: data, companyID: id, pick: pick)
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
            signFreePapers(&s, data: data, companyID: id)
            options.autoPremises = opensAtOnce && pick == nil
            options.buyProperty = false
        case .firstRun:
            options.autoPremises = pick == nil
        }
        return Built(premises: premises, report: CompanySetup.quickSetupReport(&s, companyID: id, data: data, options: options))
    }
}
