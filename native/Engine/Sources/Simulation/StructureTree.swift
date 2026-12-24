import Foundation
import GameCore
import Businesses
import Events
import Ventures

public struct StructureNode: Identifiable, Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable { case you, company }
    public enum Action: Equatable, Sendable {
        case decide(Int)
        case appointManager
        case fix(String)
        case open
    }

    public var id: String
    public var kind: Kind
    public var parentID: String?
    public var companyID: Int?
    public var name: String
    public var roleLabel: String
    public var ownerYouPercent: Double
    public var runnerName: String?
    public var runnerTitle: String?
    public var runnerPersonID: Int?
    public var authority: String?
    public var health: BusinessHealth
    public var value: Double
    public var change: Double?
    public var waitingDecisions: Int
    public var primaryAction: Action
}

public struct OwnerLine: Equatable, Sendable {
    public var youPercent: Double
    public var othersPercent: Double

    public init(youPercent: Double, othersPercent: Double) {
        self.youPercent = youPercent; self.othersPercent = othersPercent
    }
}

public enum OwnershipHold: String, Equatable, Sendable, CaseIterable {
    case control, influence, passive

    public static func of(percent: Double) -> OwnershipHold {
        if percent > 50 { return .control }
        return percent >= 20 ? .influence : .passive
    }
}

public struct OwnershipNode: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case company(Int)
        case venture(Int)
        case stake(Int)
    }

    public static let youID = "you"

    public var id: String
    public var parentID: String
    public var kind: Kind
    public var name: String
    public var percent: Double
    public var value: Double
    public var hold: OwnershipHold { OwnershipHold.of(percent: percent) }
}

public extension GameEngine {
    func ownershipChart() -> [OwnershipNode] {
        let s = state
        let me = s.playerOwner
        var held: [Int: (venture: String, share: Double)] = [:]
        var out: [OwnershipNode] = []
        let live = s.companies.filter { $0.status.isLive }
        let liveIDs = Set(live.map { $0.id })
        for v in s.ventureWorld.ventures where v.status != .closed {
            let share = v.capTable.fraction(of: me)
            var runs: Int?
            if let c = v.company, c.runner == me, liveIDs.contains(c.companyID) { runs = c.companyID }
            guard share > 0 || runs != nil else { continue }
            let id = "venture:\(v.id.rawValue)"
            if let runs { held[runs] = (id, share) }
            out.append(OwnershipNode(id: id, parentID: OwnershipNode.youID, kind: .venture(v.id.rawValue), name: v.name, percent: share * 100,
                                     value: VentureValuation.stakeValue(venture: v, owner: me, marketValues: [:])))
        }
        for c in live {
            let through = held[c.id]
            out.append(OwnershipNode(id: "co:\(c.id)", parentID: through?.venture ?? OwnershipNode.youID, kind: .company(c.id), name: c.name,
                                     percent: c.ownership * (through?.share ?? 1), value: companyHealth(c).value))
        }
        for k in bigMeetingStakes {
            out.append(OwnershipNode(id: "stake:\(k.id)", parentID: OwnershipNode.youID, kind: .stake(k.id), name: k.name, percent: k.pct, value: k.value))
        }
        return out
    }

    func structureTree() -> [StructureNode] {
        let s = state
        var healthCache: [Int: CompanyHealth] = [:]
        func health(_ c: Company) -> CompanyHealth {
            if let h = healthCache[c.id] { return h }
            let h = companyHealth(c)
            healthCache[c.id] = h
            return h
        }
        func capacityToFix(_ c: Company) -> String? {
            let limit = salesLimit(c)
            return limit.kind == .capacity || limit.kind == .stopped ? limit.name : nil
        }
        func label(_ c: Company) -> BusinessHealth { c.status == .setup ? .setup : health(c).health }
        func tradeName(_ c: Company) -> String { data.catalog[c.type]?.name ?? "Company" }
        func runner(_ c: Company) -> (name: String, title: String, personID: Int, authority: String)? {
            guard let mid = c.managerID, let n = s.people[mid] else { return nil }
            return (n.name, ManagerModel.managerTitle(c, data: data), n.id, GameEngine.authorityText(level: ManagerModel.authority(of: c).rawValue))
        }

        var nodes: [StructureNode] = []

        func companyNode(_ c: Company, id: String, kind: StructureNode.Kind, parent: String?, role: String, decisions: Bool) -> StructureNode {
            let h = health(c)
            let run = runner(c)
            let owner = ownerLine(companyID: c.id)
            let hl = label(c)
            var waiting = 0
            if decisions, let key = boardKey(companyID: c.id) { waiting = boardOpenDecisions(key: key) }
            var action = StructureNode.Action.open
            if waiting > 0 { action = .decide(waiting) }
            else if hl == .struggling { action = .fix(capacityToFix(c) ?? h.healthReason) }
            else if c.status == .open, run == nil { action = .appointManager }
            return StructureNode(id: id, kind: kind, parentID: parent, companyID: c.id, name: c.name, roleLabel: role,
                                 ownerYouPercent: owner.youPercent,
                                 runnerName: run?.name, runnerTitle: run?.title, runnerPersonID: run?.personID,
                                 authority: run?.authority, health: hl, value: h.value, change: h.revenueGrowth,
                                 waitingDecisions: waiting, primaryAction: action)
        }

        let live = s.companies.filter { $0.status.isLive }

        nodes.append(StructureNode(id: "you", kind: .you, parentID: nil, companyID: nil, name: s.player.name, roleLabel: "Owner", ownerYouPercent: 100,
                                   runnerName: nil, runnerTitle: nil, runnerPersonID: nil, authority: nil,
                                   health: .setup, value: netWorth.companies, change: nil, waitingDecisions: 0, primaryAction: .open))

        for c in live {
            let places = s.locationCount(ofBusiness: c.id)
            let role = places >= 2 ? "\(tradeName(c)), \(places) locations" : tradeName(c)
            nodes.append(companyNode(c, id: "co:\(c.id)", kind: .company, parent: "you", role: role, decisions: true))
        }
        return nodes
    }

    func ownerLine(companyID: Int) -> OwnerLine {
        guard let c = state.company(companyID) else { return OwnerLine(youPercent: 0, othersPercent: 0) }
        return OwnerLine(youPercent: c.ownership, othersPercent: c.value("holders").array.reduce(0) { $0 + $1["pct"].double })
    }
}
