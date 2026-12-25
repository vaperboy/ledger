import GameCore

public enum ConstructionRules {
    static let epsilon = 1e-9

    public static func start(_ project: ConstructionProject) -> (ConstructionProject, [PropertyEffect]) {
        guard project.state == .planned else { return (project, []) }
        var next = project
        var effects: [PropertyEffect] = []
        if let permit = project.plan.permit {
            if !project.isContracted { effects.append(.pay(permit.fee, .permitFee)) }
            if let height = project.plan.heightCost, !project.isContracted { effects.append(.pay(height, .constructionCrew)) }
            next.state = .waitingForPermit
            next.permitWeeksLeft = project.plan.permitWeeks
        } else {
            next.state = .waitingForMaterials
        }
        if project.mode == .projectManager, !project.isContracted {
            effects.append(.pay(project.projectManagerFee, .projectManagerFee))
        }
        return (next, effects)
    }

    public static func deliver(_ goods: [GoodID: Int], to project: ConstructionProject) -> (project: ConstructionProject, leftover: [GoodID: Int]) {
        var next = project
        var leftover: [GoodID: Int] = [:]
        for (good, quantity) in goods {
            let room = max((project.plan.materials[good] ?? 0) - (project.delivered[good] ?? 0), 0)
            let taken = min(quantity, room)
            if taken > 0 { next.delivered[good, default: 0] += taken }
            if quantity > taken { leftover[good] = quantity - taken }
        }
        return (next, leftover)
    }

    public static func assignCrew(_ count: Int, to project: ConstructionProject) -> ConstructionProject {
        var next = project
        next.crewAssigned = min(max(count, 0), project.plan.crewNeeded)
        return next
    }

    public static func crewFactor(_ project: ConstructionProject) -> Double {
        guard project.plan.crewNeeded > 0 else { return 1 }
        return min(Double(project.crewAssigned) / Double(project.plan.crewNeeded), 1)
    }

    public static func weeklyStep(_ project: ConstructionProject, tuning: PropertyTuning = .bundled) -> (ConstructionProject, [PropertyEffect]) {
        switch project.state {
        case .planned, .done: return (project, [])
        case .waitingForPermit: return (permitStep(project), permitNotices(project))
        case .waitingForMaterials, .building: return buildStep(project, tuning: tuning)
        }
    }

    private static func permitStep(_ project: ConstructionProject) -> ConstructionProject {
        var next = project
        next.permitWeeksLeft = max(project.permitWeeksLeft - 1, 0)
        if next.permitWeeksLeft == 0 { next.state = .waitingForMaterials }
        return next
    }

    private static func permitNotices(_ project: ConstructionProject) -> [PropertyEffect] {
        project.permitWeeksLeft <= 1 ? [.notice(PropertyNotice(kind: .permitGranted, subjectID: project.id))] : []
    }

    private static func buildStep(_ project: ConstructionProject, tuning: PropertyTuning) -> (ConstructionProject, [PropertyEffect]) {
        var next = project
        var effects: [PropertyEffect] = []
        let baseStep = 1 / Double(max(project.plan.weeks, 1))
        if project.mode == .projectManager {
            next.crewAssigned = project.plan.crewNeeded
            let bought = purchases(&next, upTo: min(project.progress + baseStep, 1), tuning: tuning)
            if !project.isContracted { effects += bought }
        }
        let desired = next.progress + baseStep * crewFactor(next)
        let reached = min(desired, next.materialsShare, 1)
        let gain = reached - next.progress
        if gain < baseStep - epsilon { next.delayedWeeks += 1 }
        let blockedByMaterials = next.materialsShare < min(desired, 1) - epsilon
        next.progress = reached
        next.state = blockedByMaterials ? .waitingForMaterials : .building
        if blockedByMaterials {
            effects += shortageEffects(next, upTo: min(desired, 1))
        }
        if crewFactor(next) < 1 - epsilon {
            effects.append(.notice(PropertyNotice(kind: .crewShort, subjectID: project.id)))
        }
        if project.mode == .projectManager, !project.isContracted, gain > epsilon {
            effects.append(.pay(Double(next.plan.crewNeeded) * tuning.crewWeeklyWage, .constructionCrew))
        }
        if next.progress >= 1 - epsilon {
            next.progress = 1
            next.state = .done
            effects.append(.notice(PropertyNotice(kind: .constructionDone, subjectID: project.id)))
        }
        return (next, effects)
    }

    private static func purchases(_ project: inout ConstructionProject, upTo share: Double, tuning: PropertyTuning) -> [PropertyEffect] {
        var effects: [PropertyEffect] = []
        let missing = project.missingMaterials(upTo: share)
        for good in missing.keys.sorted(by: { $0.rawValue < $1.rawValue }) {
            let quantity = missing[good]!
            project.delivered[good, default: 0] += quantity
            effects.append(.purchaseGoods(good, quantity: quantity, cost: Double(quantity) * tuning.materialPrice(good)))
        }
        return effects
    }

    private static func shortageEffects(_ project: ConstructionProject, upTo share: Double) -> [PropertyEffect] {
        let missing = project.missingMaterials(upTo: share)
        var effects: [PropertyEffect] = missing.keys.sorted(by: { $0.rawValue < $1.rawValue }).map { .needGoods($0, quantity: missing[$0]!) }
        effects.append(.notice(PropertyNotice(kind: .materialsShort, subjectID: project.id)))
        return effects
    }
}
