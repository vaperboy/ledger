import Foundation
import GameCore
import Countries
import Employees
import Finance
import Businesses

public struct TeamOverview: Sendable {
    public struct CompanyLine: Identifiable, Sendable {
        public var id: Int
        public var name: String
        public var managedBy: String
        public var managerTitle: String?
        public var delegated: Bool
        public var authority: Int
        public var staff: Int
        public var monthlyWages: Double
        public var chainID: Int?
        public var issues: Int
        public var chainName: String?
        public var score: Int?
        public var managerQuality: Double?
        public var managerLeaving: Bool
    }

    public struct Vacancy: Identifiable, Sendable {
        public var id: String
        public var title: String
        public var scope: String
        public var place: String
        public var detail: String
        public var companyID: Int?
        public var chainID: Int?
        public var needed: Bool
        public var employer: String = ""
        public var post: String = ""
        public var key: String = ""
    }

    public struct Member: Identifiable, Sendable {
        public var id: String
        public var name: String
        public var role: String
        public var scope: String
        public var employer: String
        public var monthlyWage: Double
        public var companyID: Int?
        public var chainID: Int?
        public var personID: Int? = nil
    }

    public struct GroupOffice: Sendable {
        public var established: Bool
        public var tierName: String?
        public var employer: String
    }

    public struct Issue: Identifiable, Sendable {
        public enum Kind: String, Sendable { case decision, payroll, cash, vacancy, managerLeaving, managerWeak, staffSick, staffLeaving, tired }
        public var id: String
        public var kind: Kind
        public var companyID: Int?
        public var chainID: Int?
        public var messageID: Int?
        public var title: String
        public var detail: String
        public var severity: Int
        public var handledBy: String
        public var beyondAuthority: Bool = false
        public var needsOwner: Bool { handledBy == TeamOverview.you }
    }

    public static let you = "You"
    public static let escalations: Set<String> = ["prop", "cpx56"]

    public var companies: [CompanyLine]
    public var issues: [Issue]
    public var vacancies: [Vacancy] = []
    public var members: [Member] = []
    public var groupOffice = GroupOffice(established: false, tierName: nil, employer: "Your group office")
    public var scorecards: [Headquarters.Scorecard] = []
}

public extension GameEngine {
    static func authorityText(level: Int) -> String { (Budget(rawValue: min(2, max(0, level))) ?? .tight).text }

    func teamOverview() -> TeamOverview {
        let s = state
        var lines: [TeamOverview.CompanyLine] = []
        var issues: [TeamOverview.Issue] = []
        var vacancies: [TeamOverview.Vacancy] = []
        var cards: [Headquarters.Scorecard] = []
        var members: [TeamOverview.Member] = []
        let chains = s.rest[StateKey.chains]?.array ?? []

        for co in s.companies where co.status.isLive {
            let trade = data.catalog[co.type]
            let runner = co.managerID.flatMap { s.people[$0]?.name } ?? TeamOverview.you
            let delegated = co.managerID != nil
            let wages = state.staff(of: co).reduce(0) { $0 + $1.monthlyWage } + (co.managerID != nil ? state.managerWage(ofBusiness: co.id) : 0)
            let chainID = co.value(CompanyKey.chain).isNull ? nil : co.value(CompanyKey.chain).int
            var mine: [TeamOverview.Issue] = []
            func add(_ kind: TeamOverview.Issue.Kind, _ title: String, _ detail: String, _ sev: Int, by: String, msg: Int? = nil) {
                mine.append(.init(id: "\(kind.rawValue)-\(co.id)-\(msg ?? 0)", kind: kind, companyID: co.id, chainID: chainID, messageID: msg,
                                  title: title, detail: detail, severity: sev, handledBy: by))
            }

            if !co.value(CompanyKey.payroll)["late"].isNull { add(.payroll, "Wages are late at \(co.name)", "Staff have not been paid in full. Unpaid wages lead to claims and fines.", 3, by: TeamOverview.you) }
            else if wages > 0 && state.cash < wages && co.status == .open { add(.cash, "\(co.name) has less cash than a month of wages", "Next payday may not be covered. Move money in or cut costs.", 2, by: TeamOverview.you) }

            let someoneRunsIt = (co.ownerHours > 0 || OwnerHours.crewRuns(co))
            if co.managerID == nil && !someoneRunsIt && co.status == .open && !state.staff(of: co).isEmpty {
                add(.vacancy, "No one runs \(co.name)", "You do not work there and it has no manager.", 3, by: TeamOverview.you)
            }
            if co.managerID != nil {
                if !co.value(CompanyKey.managerNotice).isNull {
                    add(.managerLeaving, "The manager of \(co.name) is leaving", "Hire a successor before the notice ends so they can hand over.", 3, by: TeamOverview.you)
                } else {
                    let started = co.value(CompanyKey.managerStartWeek).isNull ? s.week : co.int(CompanyKey.managerStartWeek)
                    if s.week - started >= 13, let tr = trade, ManagerModel.quality(co, tr, people: s.people) < 0.35 {
                        add(.managerWeak, "The manager of \(co.name) is struggling", "Results are weak after three months. Coach, replace or limit their authority.", 2, by: TeamOverview.you)
                    }
                }
            }

            let sick = state.staff(of: co).filter { ($0.sickUntilWeek ?? -1) >= s.week }.count
            let leaving = state.staff(of: co).filter { $0.noticeWeeks > 0 }.count
            let tired = state.staff(of: co).filter { $0.tiredness > 75 }.count
            let staffBoss = co.managerID.flatMap { s.people[$0]?.name } ?? TeamOverview.you
            let n = state.staff(of: co).count
            if sick > 0 { add(.staffSick, "\(sick) off sick at \(co.name)", "Capacity is down until they are back.", n > 0 && sick * 4 >= n ? 2 : 1, by: staffBoss) }
            if leaving > 0 { add(.staffLeaving, "\(leaving) working their notice at \(co.name)", "Replace them before they go.", 1, by: staffBoss) }
            if tired > 0 { add(.tired, "\(tired) worn out at \(co.name)", "Long hours raise mistakes and resignations.", 1, by: staffBoss) }

            for m in s.inbox where m.status == "open" && m.companyID == co.id {
                mine.append(.init(id: "decision-\(m.id)", kind: .decision, companyID: co.id, chainID: chainID, messageID: m.id,
                                  title: m.title, detail: m.from, severity: 3, handledBy: TeamOverview.you, beyondAuthority: TeamOverview.escalations.contains(m.actionID)))
            }

            let card = co.managerID == nil ? nil : Headquarters.review(s, companyID: co.id)
            if let card { cards.append(card) }
            let chainName: String? = chainID.flatMap { cid in chains.first { $0["id"].int == cid } }.map { $0["name"].string.isEmpty ? "Your chain" : $0["name"].string }
            lines.append(.init(id: co.id, name: co.name, managedBy: runner, managerTitle: co.managerID == nil ? nil : ManagerModel.managerTitle(co, data: data),
                               delegated: delegated, authority: co.managerID == nil ? -1 : ManagerModel.budget(of: co).rawValue,
                               staff: state.staff(of: co).count, monthlyWages: wages, chainID: chainID,
                               issues: mine.filter { $0.needsOwner }.count,
                               chainName: chainName,
                               score: card?.score,
                               managerQuality: co.managerID == nil ? nil : trade.map { ManagerModel.quality(co, $0, people: s.people) },
                               managerLeaving: co.managerID != nil && !co.value(CompanyKey.managerNotice).isNull))
            issues += mine

            if co.status == .open && trade?.family != "club" {
                let title = trade.map { ManagerModel.title($0) } ?? "Manager"
                if co.managerID == nil && !someoneRunsIt && !state.staff(of: co).isEmpty {
                    var v = TeamOverview.Vacancy(id: "mgr-\(co.id)", title: title, scope: "store", place: co.name,
                                                 detail: "No one runs it day to day.", companyID: co.id, chainID: chainID, needed: true, employer: co.name)
                    v.post = "mgr"
                    vacancies.append(v)
                } else if co.managerID != nil && !co.value(CompanyKey.managerNotice).isNull {
                    var v = TeamOverview.Vacancy(id: "mgr-\(co.id)", title: title, scope: "store", place: co.name,
                                                 detail: "The manager is working their notice; a successor hired now can hand over.", companyID: co.id, chainID: chainID, needed: true, employer: co.name)
                    v.post = "mgr"
                    vacancies.append(v)
                }
            }
        }

        let established = Headquarters.established(s)
        let groupEmployer = Headquarters.employerName(s, data)
        if established {
            let roles = Headquarters.roles(data)
            for x in Headquarters.staff(s) where s.people[x["id"].int] != nil {
                members.append(.init(id: "hq-\(x["id"].int)", name: x["name"].string, role: roles.first { $0.id == x["role"].string }?.title ?? x["role"].string, scope: "group",
                                     employer: groupEmployer, monthlyWage: x["wage"].double, companyID: nil, chainID: nil, personID: x["id"].int))
            }
            for r in roles where Headquarters.room(s, role: r.id, data: data) == .ok {
                var v = TeamOverview.Vacancy(id: "hq-\(r.id)", title: r.title, scope: "group", place: "Your group office", detail: r.text, companyID: nil, chainID: nil, needed: false, employer: groupEmployer)
                v.post = "hq"; v.key = r.id
                vacancies.append(v)
            }
        }

        for m in s.inbox where m.status == "open" && (m.companyID == 0 || s.company(m.companyID) == nil) {
            issues.append(.init(id: "decision-\(m.id)", kind: .decision, companyID: nil, chainID: nil, messageID: m.id, title: m.title, detail: m.from, severity: 3,
                                handledBy: TeamOverview.you, beyondAuthority: TeamOverview.escalations.contains(m.actionID)))
        }

        issues.sort { ($0.needsOwner ? 1 : 0, $0.severity) > ($1.needsOwner ? 1 : 0, $1.severity) }
        let rankedVacancies = vacancies.enumerated().sorted { ($0.element.needed ? 0 : 1, $0.offset) < ($1.element.needed ? 0 : 1, $1.offset) }.map { $0.element }
        var out = TeamOverview(companies: lines, issues: issues, vacancies: rankedVacancies, scorecards: cards.sorted { ($0.score, $0.id) < ($1.score, $1.id) })
        out.members = members
        out.groupOffice = .init(established: established, tierName: established ? Headquarters.tier(s, data)?.name : nil, employer: groupEmployer)
        return out
    }

    struct ProfitBonusPreview: Equatable, Sendable {
        public var current: Double
        public var averageMonthlyProfit: Double
        public var monthlyCost: Double
        public var lastPaid: Double
    }

    func managerProfitBonusPreview(companyID: Int, share: Double) -> ProfitBonusPreview? {
        guard let co = state.company(companyID), co.managerID != nil else { return nil }
        let h = co.activityHistory.suffix(3)
        let avg = max(0, h.reduce(0) { $0 + $1.profit } / Double(max(1, h.count)))
        let factor = World(state: state, data: data).country(co).payrollFactor(monthlyWage: state.managerWage(ofBusiness: co.id))
        let x = min(0.3, max(0, share))
        return ProfitBonusPreview(current: state.managerProfitShare(ofBusiness: co.id), averageMonthlyProfit: avg, monthlyCost: avg * x * factor, lastPaid: co.num("mgrBonusLast"))
    }

    struct ManagerDuty: Equatable, Sendable, Identifiable {
        public var id: String
        public var title: String
        public var managerText: String
        public var ownerText: String
        public var manager: Bool
    }

    func managerDuties(companyID: Int) -> [ManagerDuty] {
        guard let co = state.company(companyID), co.managerID != nil else { return [] }
        return [ManagerDuty(id: "prem", title: "Asking for more space",
                            managerText: "When space is what limits sales, the manager asks to take about 25% more (or the boss above them decides).",
                            ownerText: "The manager never raises the premises; you watch for space yourself.",
                            manager: ManagerModel.dutyKept(co, "prem"))]
    }
}
