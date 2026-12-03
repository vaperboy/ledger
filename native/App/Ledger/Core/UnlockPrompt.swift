import SwiftUI
import GameCore
import Businesses
import Simulation

struct UnlockPrompt: Identifiable, Equatable {
    var id: String
    var companyID: Int
    var featureID: String
    var title: String
    var line: String
    var hint: String
    var target: String
}

extension GameStore {
    func unlock(_ id: String, companyID: Int) -> UnlockItem? { engine?.unlockItem(id, companyID: companyID) }

    func isUnlocked(_ id: String, companyID: Int) -> Bool { unlock(id, companyID: companyID)?.unlocked ?? true }

    private func noticeAction(_ target: String) -> (() -> Void)? {
        guard let f = LevelFeature(rawValue: target) else { return nil }
        let first: Int? = engine?.state.companies.first(where: { (c: Company) -> Bool in c.status.isLive })?.id
        switch f {
        case .marketplace: return { self.openApp(.marketplace) }
        case .techpro: return { self.openApp(.techPro) }
        case .insurance: return { self.openApp(.atlas) }
        case .luxury: return { self.openApp(.luxury) }
        case .phone: return { self.selectTab(.phone) }
        case .store: return { self.openStore() }
        case .goals: return { self.openApp(.goals) }
        case .bank: return { self.openApp(.bank) }
        case .profile: return { self.openProfile() }
        case .rankings: return { self.openApp(.rankings) }
        case .invest: return { self.openApp(.market) }
        case .suppliers:
            guard let id = first else { return nil }
            return { self.openCompany(id, section: .operations) }
        case .auctions: return { self.openApp(.marketplace, tab: .auctions) }
        case .desk: return { self.openApp(.desk) }
        case .exchange: return { self.openApp(.market) }
        case .government, .politics: return AdminAccess.isAdmin ? { self.openApp(.admin) } : nil
        case .ventures: return { self.openVentures() }
        case .marketing:
            guard let id = first else { return nil }
            return { self.openCompany(id, section: .marketing) }
        case .management:
            guard let id = first else { return nil }
            return { self.openCompany(id, section: .operations) }
        case .research:
            guard let id = first else { return nil }
            return { self.openMarket(companyID: id) }
        case .chain, .franchise, .abroad:
            guard let id = first else { return nil }
            return { self.openGroupEntity(companyID: id, section: "expansion") }
        case .airStay: return { self.openApp(.airStay) }
        case .group: return { self.selectTab(.group) }
        case .newCompany, .weeklyPlan, .rivals, .jointVentures: return nil
        }
    }

    func hasNoticeTarget(_ target: String) -> Bool { noticeAction(target) != nil }

    private func openNoticeTarget(_ target: String) { noticeAction(target)?() }

    static func unlockLine(_ id: String, _ name: String) -> String {
        switch id {
        case "board": return "Someone could now take a seat on the board of \(name)."
        case "research": return "\(name) is old enough for its market to be researched."
        default: return "\(name) can now use this."
        }
    }

    func goToUnlock(_ p: UnlockPrompt) {
        if p.companyID == 0 { openNoticeTarget(p.target) } else { openUnlockTarget(p.target, companyID: p.companyID) }
    }

    func openUnlockTarget(_ target: String, companyID: Int) {
        switch target {
        case "research": openMarket(companyID: companyID)
        case "marketplace": openMarket(companyID: companyID)
        default: openGroupEntity(companyID: companyID, section: target)
        }
    }
}
