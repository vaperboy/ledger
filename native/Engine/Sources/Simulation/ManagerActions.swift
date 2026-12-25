import Foundation
import GameCore
import Countries
import Employees
import Finance
import Businesses

public extension GameEngine {
    func managerQuality(companyID: Int) -> Double {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return 0 }
        return ManagerModel.quality(co, bd, people: state.people)
    }

    mutating func searchManagers(companyID: Int) -> [Person]? {
        var out: [Person]?
        update { s, data, _ in out = ManagerModel.search(&s, companyID: companyID, data: data) }
        return out
    }

    @discardableResult
    mutating func findSuccessor(companyID: Int) -> [Person]? {
        var out: [Person]?
        update { s, data, _ in out = ManagerModel.findSuccessor(&s, companyID: companyID, data: data) }
        return out
    }
    func successorCandidates(companyID: Int) -> [Person] { ManagerModel.successorCandidates(state, companyID: companyID) }
    func hasManagerShortlist(companyID: Int) -> Bool { ManagerModel.hasShortlist(state, companyID: companyID) }

    mutating func interviewManager(personID: Int, skill: String) -> Double? {
        var out: Double?
        update { s, _, _ in out = ManagerModel.interview(&s, personID: personID, key: skill) }
        return out
    }

    mutating func checkManagerReferences(personID: Int, companyID: Int) -> Bool {
        var ok = false
        update { s, data, _ in ok = ManagerModel.referenceCheck(&s, personID: personID, companyID: companyID, data: data) }
        return ok
    }

    mutating func hireManager(personID: Int, companyID: Int, monthlyWage: Double, profitBonus: Double = 0) -> ManagerModel.HireResult {
        var r = ManagerModel.HireResult.refused
        update { s, data, _ in r = ManagerModel.hire(&s, personID: personID, companyID: companyID, monthlyWage: monthlyWage, profitBonus: profitBonus, data: data) }
        return r
    }

    @discardableResult
    mutating func dismissManager(companyID: Int) -> Double {
        var sev = 0.0
        update { s, data, _ in sev = ManagerModel.fire(&s, companyID: companyID, data: data) }
        return sev
    }

    @discardableResult
    mutating func setManagerAuthority(companyID: Int, authority: Authority) -> SettingResult {
        applySetting(refuse: { $0.company(companyID) == nil ? "That company no longer exists." : nil }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in ManagerModel.setAuthority(&s, companyID: companyID, authority: authority) }
    }

    @discardableResult
    mutating func setWeeklyBudget(companyID: Int, amount: Double) -> SettingResult {
        applySetting(refuse: { $0.company(companyID) == nil ? "That company no longer exists." : nil }, probe: { $0.companySnapshot(companyID) }) { s, data, _ in ManagerModel.setWeeklyBudget(&s, companyID: companyID, amount: amount, data: data) }
    }

    @discardableResult
    mutating func setProfitTarget(companyID: Int, amount: Double) -> SettingResult {
        applySetting(refuse: { $0.company(companyID) == nil ? "That company no longer exists." : nil }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in ManagerModel.setProfitTarget(&s, companyID: companyID, amount: amount) }
    }

    @discardableResult
    mutating func setRatingTarget(companyID: Int, rating: Double) -> SettingResult {
        applySetting(refuse: { $0.company(companyID) == nil ? "That company no longer exists." : nil }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in ManagerModel.setRatingTarget(&s, companyID: companyID, rating: rating) }
    }

    func managerWeeklyLimit(toAllow messageID: Int, companyID: Int) -> Double? {
        ManagerModel.weeklyLimit(toAllow: messageID, state, companyID: companyID, data: data)
    }

    @discardableResult
    mutating func judgeManagerAction(companyID: Int, actionID: Int, verdict: ManagerVerdict) -> Bool {
        var done = false
        update { s, _, _ in done = ManagerModel.judge(&s, companyID: companyID, actionID: actionID, verdict: verdict) }
        if done { markOwnerAction(companyID) }
        return done
    }

    @discardableResult
    mutating func letManagerDecide(companyID: Int, messageID: Int) -> Bool {
        guard let weekly = managerWeeklyLimit(toAllow: messageID, companyID: companyID) else { return false }
        update { s, d, _ in ManagerModel.allow(&s, companyID: companyID, weekly: weekly, data: d) }
        return answer(messageID: messageID, option: 0)
    }

    @discardableResult
    mutating func giveManagerHelp(companyID: Int, kind: ManagerHelp.Kind) -> Bool {
        var done = false
        update { s, d, _ in done = ManagerModel.giveHelp(&s, companyID: companyID, kind: kind, data: d, weekProfit: Self.tradedWeekProfit(s, companyID)) }
        if done { markOwnerAction(companyID) }
        return done
    }

    func managerDesk(companyID: Int) -> ManagerDesk? {
        ManagerModel.desk(state, companyID: companyID, data: data, weekProfit: Self.tradedWeekProfit(state, companyID))
    }

    internal static func tradedWeekProfit(_ s: GameState, _ companyID: Int) -> Double? {
        guard let co = s.company(companyID) else { return nil }
        let week = DayAccrual.lastSevenDays(co)
        return week != 0 || (co.activity.total["rev"] ?? 0) > 0 ? week : nil
    }

    func managerWeekProfit(companyID: Int) -> Double {
        Self.tradedWeekProfit(state, companyID) ?? state.company(companyID).map { ManagerModel.weeklyProfit($0) } ?? 0
    }

    mutating func searchAssistants(companyID: Int) -> [Person]? {
        var out: [Person]?
        update { s, data, _ in out = ManagerModel.searchAssistants(&s, companyID: companyID, data: data) }
        return out
    }

    mutating func appointAssistant(companyID: Int, personID: Int) -> Bool {
        var ok = false
        update { s, d, _ in ok = Appointments.appoint(&s, companyID: companyID, personID: personID, data: d) }
        if ok { markOwnerAction(companyID) }
        return ok
    }

    func assistantWage(companyID: Int) -> Double {
        state.company(companyID).map { ManagerModel.assistantWage(company: $0, state: state, data: data) } ?? 0
    }

    func assistantExit(companyID: Int) -> ManagerModel.AssistantExit? { ManagerModel.assistantExit(state, companyID: companyID, data: data) }

    mutating func hireAssistant(personID: Int, companyID: Int, monthlyWage: Double) -> ManagerModel.OfferResult {
        var r = ManagerModel.OfferResult.refused
        update { s, d, _ in r = ManagerModel.hireAssistant(&s, personID: personID, companyID: companyID, monthlyWage: monthlyWage, data: d) }
        return r
    }

    @discardableResult
    mutating func toggleAssistantDuty(companyID: Int, duty: String) -> Bool {
        var ok = false
        update { s, _, _ in ok = ManagerModel.toggleAssistantDuty(&s, companyID: companyID, duty: duty) }
        return ok
    }

    mutating func dismissAssistant(companyID: Int) { update { s, data, _ in ManagerModel.fireAssistant(&s, companyID: companyID, data: data) } }

    func managerWarning(companyID: Int) -> String? {
        ManagerModel.managerWarning(state, companyID: companyID, data: data)
    }

    func managerVoiceCard(companyID: Int) -> ManagerVoice.Scorecard? {
        ManagerVoice.scorecard(state, companyID: companyID, data: data, weekProfit: Self.tradedWeekProfit(state, companyID))
    }
}
