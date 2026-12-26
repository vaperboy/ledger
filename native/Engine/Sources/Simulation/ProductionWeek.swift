import Finance
import Foundation
import GameCore
import Businesses
import Property
import Production

extension BuildRules {
    func runProduction(_ s: inout GameState, data: GameData) {
        relocateLines(&s)
        let lines = s.productionLines
        let ordered = lines.sorted { lhs, rhs in
            (production.recipe(lhs.recipeID)?.step ?? 0, lhs.id) < (production.recipe(rhs.recipeID)?.step ?? 0, rhs.id)
        }
        var results: [Int: ProductionLineRecord] = [:]
        for record in ordered {
            guard let warehouse = s.warehouse(at: record.buildingRef, tuning: property), let country = s.storageCountry(record.buildingRef),
                  let business = s.businessUsing(record.buildingRef), let company = s.company(business), company.status.isLive else { continue }
            let runsForCompany = FarmFactory.handles(company.type)
            guard !runsForCompany || company.status == .open else {
                var idle = record
                idle.lastBatches = 0
                results[record.id] = idle
                continue
            }
            let placeName = runsForCompany ? company.name : (s.building(record.buildingRef)?.kind.rawValue ?? company.name)
            let workers = s.lineWorkers(record, business: business, hoursPerWeek: production.workerHoursPerWeek)
            if workers.count < record.workerCount && (!runsForCompany || !workers.isEmpty) {
                s.note("A worker left the \(placeName). The line carries on with \(workers.count).", tone: "bad")
            }
            let line = ProductionLine(id: record.id, building: record.buildingRef, machines: s.machines(inLine: record.id), workers: workers, recipeID: record.recipeID)
            let wanted = runsForCompany ? wantedBatches(s, recipeID: record.recipeID, countryCode: country, data: data) : Int.max
            let night = NightShift.isOn(s, lineID: record.id)
            let hoursFactor = night ? NightShift.machineHoursFactor : 1
            let isField = production.recipe(record.recipeID)?.isExtraction == true
            let soil = isField ? FieldRules.week(&s, lineID: record.id) : FieldRules.Soil()
            if soil.resting {
                var resting = record
                resting.lastBatches = 0
                resting.lastLimit = .demand
                resting.workerCount = workers.count
                results[record.id] = resting
                continue
            }
            let boost = isField ? soil.quality * FieldRules.weather(s, countryCode: country, data: data).factor : 1
            supplyInputs(&s, line: line, countryCode: country, business: business, buys: runsForCompany, wanted: wanted, hoursFactor: hoursFactor, carry: record.carry ?? 0)
            let before = s.warehouse(at: record.buildingRef, tuning: property) ?? warehouse
            var run = ProductionRun.week(line: line, warehouse: before, week: s.week, catalogue: production, wanted: wanted,
                                         machineHoursFactor: hoursFactor, yieldBoost: boost, extraWear: night ? NightShift.extraWear : 0,
                                         yields: s.areaYields(record.buildingRef, recipe: production.recipe(record.recipeID)), carry: runsForCompany ? record.carry ?? 0 : nil)
            if night { payNightShift(&s, line: line, batches: run.batches, business: business) }
            if runsForCompany {
                let old = Set(before.lots.map(\.id))
                for k in run.warehouse.lots.indices where !old.contains(run.warehouse.lots[k].id) { run.warehouse.lots[k].makerID = business }
            }
            s.store(run.warehouse)
            for output in run.effects.produced { GoodsMarket.produced(&s, output.good, country, units: output.quantity) }
            s.store(machines: run.line.machines, catalogue: production)
            if runsForCompany && run.limit == .noWorkers && record.lastLimit != .noWorkers {
                s.note("A production line at \(placeName) stopped: not enough workers.", tone: "bad", companyID: business)
            }
            var updated = record
            updated.lastBatches = run.batches
            updated.lastLimit = run.limit
            updated.carry = run.carry > 0 ? run.carry : nil
            updated.workerCount = workers.count
            results[record.id] = updated
            for notice in run.effects.notices {
                if case .machineWornOut = notice { s.note("A machine in the \(placeName) wore out.", tone: "bad") }
            }
        }
        s.productionLines = lines.map { results[$0.id] ?? $0 }.filter { s.building($0.buildingRef) != nil || $0.company.map { s.company($0)?.status.isLive == true } == true }
    }

    private func relocateLines(_ s: inout GameState) {
        var lines = s.productionLines
        for k in lines.indices {
            guard let company = lines[k].company, FarmFactory.handles(s.company(company)?.type ?? ""), s.productionSite(lines[k].buildingRef)?.businessID != company,
                  let site = s.productionSites(ofBusiness: company).first else { continue }
            lines[k].building = site.ref.id
            for machine in s.machineRecords(inLine: lines[k].id) { s.setBuildingDetail(machine.ref, ProductionMachineDetail.building, .number(Double(site.ref.id))) }
        }
        s.productionLines = lines
        s.moveStrandedStockToYard()
    }

    private func payNightShift(_ s: inout GameState, line: ProductionLine, batches: Int, business: Int) {
        guard let recipe = line.recipeID.flatMap({ production.recipe($0) }) else { return }
        let dayBatches = Int((Double(line.workingMachines(of: recipe.machine).count) * production.machineHoursPerWeek / recipe.hoursPerBatch).rounded(.down))
        let ids = Set(line.workers.map(\.id))
        let weekly = s.staff(ofBusiness: business).filter { ids.contains($0.id) }.reduce(0) { $0 + $1.monthlyWage * 12 / 52 }
        let pay = NightShift.pay(weeklyWages: weekly, batches: batches, dayBatches: dayBatches)
        if pay >= 1 { Payments.companyPays(&s, companyID: business, amount: pay, category: "wages", label: "Night shift pay") }
    }

    private func wantedBatches(_ s: GameState, recipeID: String, countryCode: String, data: GameData) -> Int {
        guard let recipe = production.recipe(recipeID) else { return 0 }
        let season = ProductionSeason(week: s.week)
        return recipe.outputs.map { output in
            let demand = GoodsMarket.flows(s, output.good, countryCode: countryCode, countries: data.countries).demand
            let abroad = GoodsMarket.autoSellGoods(s).contains(output.good) ? s.exportRoom(output.good, from: countryCode, data: data) : 0
            let room = max(0, (demand + abroad) * FarmFactory.stockWeeks + ForwardSales.promised(s, good: output.good) - s.stockHeld(of: output.good))
            let perBatch = output.quantity * recipe.yieldFactor(in: season)
            return perBatch > 0 ? Int(saturating: (room / perBatch).rounded(.up)) : 0
        }.max() ?? 0
    }

    private func supplyInputs(_ s: inout GameState, line: ProductionLine, countryCode: String, business: Int, buys: Bool, wanted: Int, hoursFactor: Double, carry: Double) {
        guard let recipe = line.recipeID.flatMap({ production.recipe($0) }), !recipe.inputs.isEmpty, recipe.workers > 0 else { return }
        let part = buys ? ProductionCapacity.partCrew(line: line, recipe: recipe, catalogue: production) : nil
        guard part != nil || line.workers.count >= recipe.workers else { return }
        let machineHours = Double(line.workingMachines(of: recipe.machine).count) * production.machineHoursPerWeek * hoursFactor
        let workerHours = Double(line.workers.count) * production.workerHoursPerWeek
        let crew = part.map { carry + $0 } ?? workerHours / (Double(recipe.workers) * recipe.hoursPerBatch)
        let possible = min(machineHours / recipe.hoursPerBatch, crew + 0.000001).rounded(.down)
        let batches = min(possible, Double(wanted))
        for input in recipe.inputs {
            let ref = line.building
            let missing = input.quantity * batches - s.stock(of: input.good, in: ref)
            guard missing > 0.000001, let warehouse = s.warehouse(at: ref, tuning: property) else { continue }
            let volume = production.good(input.good)?.volume ?? 1
            let room = volume > 0 ? warehouse.freeSpace(production) / volume : missing
            s.drawFromYard(good: input.good, quantity: min(missing, room), into: ref, countryCode: countryCode, business: business)
            let lacking = input.quantity * batches - s.stock(of: input.good, in: ref)
            if buys && lacking > 0.000001, let buyer = s.company(business) {
                GroupChain.pull(&s, buyer: buyer, good: input.good, quantity: min(lacking.rounded(.up), room.rounded(.down)), into: ref.id, asInventory: false)
            }
            let short = input.quantity * batches - s.stock(of: input.good, in: ref)
            GoodsMarket.unmet(&s, input.good, countryCode, units: short)
            if buys && short > 0.000001 { buyInput(&s, good: input.good, quantity: min(short, room), into: ref, countryCode: countryCode, business: business) }
        }
    }

    func buyInput(_ s: inout GameState, good: GoodID, quantity: Double, into ref: AssetRef, countryCode: String, business: Int) {
        let list = materialListPrice(good, in: countryCode)
        let unit = GoodsMarket.importUnit(s, good, countryCode: countryCode, listPrice: list, factor: DeliveryRules.importFactor(s, countryCode: countryCode))
        guard unit > 0, GoodsMarket.mayOfferImport(s, good, countryCode: countryCode) else { return }
        let bought = min(quantity, max(0, s.cash) / unit)
        guard bought > 0.000001 else { return }
        Payments.companyPays(&s, companyID: business, amount: bought * unit, category: nil, label: "Goods for the line")
        GoodsMarket.imported(&s, good, countryCode, units: bought)
        s.addHolding(.stockLot, owner: s.playerOwner, detail: [
            MarketStockDetail.good: .string(good.rawValue), MarketStockDetail.quantity: .number(bought), MarketStockDetail.unitCost: .number(unit),
            MarketStockDetail.value: .number(bought * unit), MarketStockDetail.week: .number(Double(s.week)), MarketStockDetail.warehouse: .number(Double(ref.id)),
            MarketStockDetail.country: .string(countryCode), MarketStockDetail.business: .number(Double(business)),
        ])
    }

    func runSpoilage(_ s: inout GameState) {
        let owned = s.buildingsOwned().filter { GameState.storageKinds.contains($0.kind) }
        var places = owned.map { (ref: $0.assetRef, name: $0.kind.rawValue) }
        for line in s.productionLines where !places.contains(where: { $0.ref == line.buildingRef }) {
            if let site = s.productionSite(line.buildingRef) { places.append((ref: site.ref, name: site.isFarm ? "farm" : "factory")) }
        }
        for place in places {
            guard let warehouse = s.warehouse(at: place.ref, tuning: property), !warehouse.lots.isEmpty else { continue }
            let result = warehouse.spoiling(week: s.week, catalogue: production)
            guard !result.writeOffs.isEmpty else { continue }
            s.store(result.warehouse)
            let names = result.writeOffs.map { production.good($0.good)?.name ?? $0.good.rawValue }.joined(separator: ", ")
            s.note("Goods spoiled in the \(place.name): \(names).", tone: "bad")
        }
    }
}
