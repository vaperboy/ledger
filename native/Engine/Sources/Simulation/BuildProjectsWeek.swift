import Foundation
import GameCore
import Businesses
import Finance
import Property
import Production

extension BuildRules {
    func payCrew(_ s: inout GameState) {
        let pay = s.builderWeeklyPay
        if pay > 0 { Payments.playerPays(&s, pay, label: BuildEffects.label(.constructionCrew)) }
    }

    func runProjects(_ s: inout GameState) {
        for record in s.buildProjects.sorted(by: { $0.id < $1.id }) {
            step(record, &s)
        }
    }

    private func step(_ record: BuildProjectRecord, _ s: inout GameState) {
        var current = record
        var project = record.project
        let plotRef = AssetRef(kind: .plot, id: project.plot.id)
        let targetRef = project.targetBuildingID.map { AssetRef(kind: .building, id: $0) }
        let stillValid = project.scope.isNewBuilding ? s.plot(plotRef) != nil : targetRef.flatMap { s.building($0) } != nil
        guard stillValid else {
            s.finishContractWork(projectID: record.id, replacing: nil, with: nil)
            s.removeBuildProject(record.id)
            return
        }
        let held: AssetRef = project.scope.isNewBuilding ? plotRef : (targetRef ?? plotRef)
        if s.isFrozen(held) { return }
        if project.mode == .selfManaged {
            current.crewIDs = current.crewIDs.filter { s.builder(personID: $0) != nil }
            project = ConstructionRules.assignCrew(current.crewIDs.count, to: project)
            if project.state == .waitingForMaterials || project.state == .building { project = deliverHeldMaterials(project, &s) }
        }
        let (next, effects) = ConstructionRules.weeklyStep(project, tuning: property(in: project.plot.country))
        BuildEffects.apply(effects, to: &s, name: BuildProjectNames.name(next), country: next.plot.country)
        guard next.state == .done else {
            current.project = next
            s.save(current)
            return
        }
        complete(next, projectID: record.id, plotRef: plotRef, &s)
        s.removeBuildProject(record.id)
    }

    private func deliverHeldMaterials(_ project: ConstructionProject, _ s: inout GameState) -> ConstructionProject {
        var delivering = project
        let country = project.plot.country
        for (good, missing) in project.missingMaterials().sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            let available = Int(saturating: s.playerLots(of: good, countryCode: country).reduce(0) { $0 + $1.lot.quantity }.rounded(.down))
            let amount = min(missing, available)
            GoodsMarket.unmet(&s, good, country, units: Double(missing - amount))
            guard amount > 0 else { continue }
            let taken = s.consumeStock(good: good, quantity: Double(amount), countryCode: country)
            let whole = Int(saturating: taken.taken.reduce(0) { $0 + $1.quantity }.rounded(.down))
            delivering = ConstructionRules.deliver([good: whole], to: delivering).project
        }
        return delivering
    }

    private func complete(_ project: ConstructionProject, projectID: Int, plotRef: AssetRef, _ s: inout GameState) {
        let existing = project.targetBuildingID.flatMap { s.building(AssetRef(kind: .building, id: $0)) }
        guard let built = ConstructionCompletion.finish(project, existing: existing, newBuildingID: s.makeID(), tuning: property) else { return }
        let plotDetail = project.scope.isNewBuilding ? s.holdings.record(plotRef)?.detail : nil
        let kept = [BuildingDetail.look, BuildingDetail.cityPlace].compactMap { key in plotDetail?[key].map { (key: key, value: $0) } }
        if project.scope.isNewBuilding { s.removePlot(plotRef) }
        s.finishContractWork(projectID: projectID, replacing: project.scope.isNewBuilding ? plotRef : nil, with: project.scope.isNewBuilding ? built.assetRef : nil)
        let index = s.districtIndex(country: built.plot.country, city: built.plot.city, name: built.plot.district)
        s.writeBuilding(built, value: BuildingValuation.value(built, districtIndex: index, tuning: property).total)
        for one in kept { s.setBuildingDetail(built.assetRef, one.key, one.value) }
        if project.scope.isNewBuilding, let homeClass = project.homeClass {
            s.setBuildingDetail(built.assetRef, HomeDetail.homeClass, .string(homeClass))
            s.setBuildingDetail(built.assetRef, HomeDetail.paid, .number((built.plot.price + built.buildCost).rounded()))
        }
    }
}
