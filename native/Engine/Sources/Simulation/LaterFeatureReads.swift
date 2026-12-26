import GameCore
import Businesses

public extension GameEngine {
    func showsMarketResearch(companyID: Int) -> Bool {
        if LaterFeatures.offers(.marketResearch) { return true }
        guard let co = state.company(companyID) else { return false }
        return !MarketResearch.reports(co).isEmpty || !MarketResearch.pending(co).isEmpty
    }

    func showsAssistantManager(companyID: Int) -> Bool {
        LaterFeatures.offers(.assistantManager) || (state.company(companyID)?.value(CompanyKey.assistant)["npc"].int ?? 0) != 0
    }

    func showsFranchising(companyID: Int) -> Bool {
        LaterFeatures.offers(.franchise) && (isFranchisor(companyID: companyID) || canFranchise(companyID: companyID))
    }

    var showsFranchiseAlerts: Bool { LaterFeatures.offers(.franchise) }

    func showsBuildingLooks(companyID: Int) -> Bool {
        if LaterFeatures.offers(.buildingCustomising) { return true }
        guard let record = state.premisesRecord(ofBusiness: companyID) else { return false }
        return record.detail[BuildingDetail.look] != nil && PremisesLooks.look(record) != PremisesLook()
    }

    func showsBuildingStyles(of ref: AssetRef) -> Bool {
        if LaterFeatures.offers(.buildingCustomising) { return true }
        if buildStyle(of: ref)?.style != nil { return true }
        return state.holdings.record(ref)?.detail[BuildingDetail.look] != nil
    }
}

extension GameState {
    mutating func closeHiddenOffers() {
        if !LaterFeatures.offers(.weeklyPlan) { closeQuestions { $0.actionID == WeeklyFocus.action } }
        guard !LaterFeatures.offers(.inventedDayOffers) else { return }
        if DayLoop.offer(self) != nil { DayOffers.skip(&self) }
        closeQuestions { $0.actionID == DailyOrders.action }
    }
}
