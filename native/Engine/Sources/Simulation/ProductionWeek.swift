import Foundation
import GameCore
import Property
import Production

extension BuildRules {
    func runProduction(_ s: inout GameState) {
        let lines = s.productionLines
        let ordered = lines.sorted { lhs, rhs in
            (production.recipe(lhs.recipeID)?.step ?? 0, lhs.id) < (production.recipe(rhs.recipeID)?.step ?? 0, rhs.id)
        }
        var results: [Int: ProductionLineRecord] = [:]
        for record in ordered {
            guard let building = s.storageBuilding(record.buildingRef), let business = s.businessUsing(record.buildingRef), s.company(business)?.status.isLive == true else { continue }
            let workers = s.workers(inLine: record.id, business: business, wagePerHourBasis: production.workerHoursPerWeek)
            if workers.count < record.workerCount {
                s.note("A worker left the \(building.kind.rawValue). The line carries on with \(workers.count).", tone: "bad")
            }
            let line = ProductionLine(id: record.id, building: record.buildingRef, machines: s.machines(inLine: record.id), workers: workers, recipeID: record.recipeID)
            let run = ProductionRun.week(line: line, warehouse: s.warehouse(of: building, tuning: property), week: s.week, catalogue: production)
            s.store(run.warehouse)
            s.store(machines: run.line.machines, catalogue: production)
            var updated = record
            updated.lastBatches = run.batches
            updated.lastLimit = run.limit
            updated.workerCount = workers.count
            results[record.id] = updated
            for notice in run.effects.notices {
                if case .machineWornOut = notice { s.note("A machine in the \(building.kind.rawValue) wore out.", tone: "bad") }
            }
        }
        s.productionLines = lines.map { results[$0.id] ?? $0 }.filter { s.building($0.buildingRef) != nil }
    }

    func runSpoilage(_ s: inout GameState) {
        for building in s.buildingsOwned() where GameState.storageKinds.contains(building.kind) {
            let warehouse = s.warehouse(of: building, tuning: property)
            guard !warehouse.lots.isEmpty else { continue }
            let result = warehouse.spoiling(week: s.week, catalogue: production)
            guard !result.writeOffs.isEmpty else { continue }
            s.store(result.warehouse)
            let names = result.writeOffs.map { production.good($0.good)?.name ?? $0.good.rawValue }.joined(separator: ", ")
            s.note("Goods spoiled in the \(building.kind.rawValue): \(names).", tone: "bad")
        }
    }
}
