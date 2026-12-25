import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Property
import PlayerMarket

struct PremisesContractDraft {
    var contract: PaymentContract
    var terms: CompanySetup.PremisesTerms

    static func make(_ state: GameState, data: GameData, companyID: Int, listing: CompanySetup.Listing, cityID: String?, daily: Double?) -> Result<PremisesContractDraft, ContractRefusal> {
        guard var co = state.company(companyID), let bd = data.catalog[co.type] else { return .failure(.premisesUnavailable) }
        if let cityID { co.cityID = cityID }
        let world = World(state: state, data: data)
        guard let terms = CompanySetup.premisesTerms(co, listing, data: data, world: world),
              let record = state.holdings.record(listing.building) ?? CompanySetup.offeredBuildings(for: co, bd, world).first(where: { $0.ref == listing.building }) else { return .failure(.premisesUnavailable) }
        let lines = GameEngine.split(terms.purchasePrice, [("legal", "Legal work and registration", PaymentContractTuning.premisesLegalShare)], rest: ("property", "Premises"))
        var seed = state
        let title = record.detail[BuildingDetail.title]?.string ?? ""
        let contract = PaymentContract(id: seed.makeID(), subject: .premises, title: title.isEmpty ? "Premises of \(co.name)" : title,
                                       sellerName: ComputerLandlords.displayName(record.owner, countries: data.countries), lines: lines,
                                       startDay: state.contractDay, dailyPayment: daily)
        return .success(PremisesContractDraft(contract: contract, terms: terms))
    }
}

extension GameEngine {
    func sellerContractOpen(cashPrice: Double) -> Bool { !state.hasLateContract && taxBlock == nil && !graceHeld(PaymentContract.contractPrice(cashPrice: cashPrice)) }

    private func graceHeld(_ price: Double) -> Bool { Banking.graceUntil(state) != nil && GraceRules.isBig(price, state: state, context: context) }

    var taxBlock: ContractRefusal? { TaxBills.blockedReason(state).map { .refused($0) } }

    func signBlock(_ contract: PaymentContract, extra: Double = 0) -> ContractRefusal? {
        if state.hasLateContract { return .lateContract }
        if let taxBlock { return taxBlock }
        if graceHeld(contract.contractPrice) { return .graceHold }
        if state.cash < contract.deposit + extra { return .notEnoughCash }
        return nil
    }

    func quote(_ c: PaymentContract, paidNow: [ContractCostLine] = [], extraBlock: ContractRefusal? = nil) -> ContractQuote {
        ContractQuote(subject: c.subject, financing: .sellerContract, title: c.title, sellerName: c.sellerName, lines: c.lines, cashPrice: c.cashPrice,
                      contractPrice: c.contractPrice, deposit: c.deposit, termDays: c.termDays, minimumDaily: c.minimumDaily, paidNow: paidNow,
                      signBlock: signBlock(c, extra: paidNow.reduce(0) { $0 + $1.amount }) ?? extraBlock)
    }

    mutating func commit(_ trial: GameState) {
        update { s, _, _ in s = trial }
    }

    static func split(_ total: Double, _ parts: [(String, String, Double)], rest: (String, String)) -> [ContractCostLine] {
        let lines = parts.map { ContractCostLine($0.0, $0.1, jsRound(total * $0.2)) }
        return [ContractCostLine(rest.0, rest.1, total - lines.reduce(0) { $0 + $1.amount })] + lines
    }

    private func plotDraft(cityID: String, district: String, intendedKind: BuildingKind, sizeM2: Double?, countryCode: String?, daily: Double?) -> Result<(GameState, PlotOffer, PaymentContract), ContractRefusal> {
        var trial = state
        let rules = BuildRules(state: state, data: data)
        let code = countryCode ?? state.homeCountryCode
        switch rules.plotOffer(&trial, data: data, countryCode: code, cityID: cityID, districtName: district, intendedKind: intendedKind, sizeM2: sizeM2) {
        case .failure(let why): return .failure(.build(why))
        case .success(let offer):
            let cityName = data.countries[code]?.city(cityID)?.name ?? cityID
            let lines = Self.split(offer.plot.price, [("legal", "Legal work and permits", PaymentContractTuning.plotLegalShare),
                                                      ("preparation", "Site preparation", PaymentContractTuning.plotPreparationShare)], rest: ("land", "Land"))
            let contract = PaymentContract(id: trial.makeID(), subject: .plot, title: "Plot in \(district)", sellerName: "\(cityName) Land Office", lines: lines,
                                           startDay: trial.contractDay, dailyPayment: daily, assets: [offer.plot.assetRef])
            return .success((trial, offer, contract))
        }
    }

    public func quotePlotContract(cityID: String, district: String, intendedKind: BuildingKind, sizeM2: Double? = nil, countryCode: String? = nil) -> Result<ContractQuote, ContractRefusal> {
        plotDraft(cityID: cityID, district: district, intendedKind: intendedKind, sizeM2: sizeM2, countryCode: countryCode, daily: nil).map { quote($0.2) }
    }

    @discardableResult
    public mutating func signPlotContract(cityID: String, district: String, intendedKind: BuildingKind, sizeM2: Double? = nil, countryCode: String? = nil, dailyPayment: Double? = nil) -> Result<Int, ContractRefusal> {
        switch plotDraft(cityID: cityID, district: district, intendedKind: intendedKind, sizeM2: sizeM2, countryCode: countryCode, daily: dailyPayment) {
        case .failure(let why): return .failure(why)
        case .success((var trial, let offer, let contract)):
            if let why = signBlock(contract) { return .failure(why) }
            BuildRules(state: state, data: data).takePlot(&trial, offer)
            ContractPayments.payDeposit(&trial, contract: contract)
            trial.storeContract(contract)
            commit(trial)
            return .success(contract.id)
        }
    }

    private enum Works {
        case new(plot: AssetRef, kind: BuildingKind, floors: Int, luxury: Int)
        case upgrade(building: AssetRef, scope: ConstructionScope, luxury: Int?)
        case home(plot: AssetRef, classID: HomeClassID)
    }

    private struct WorksDraft {
        var state: GameState
        var project: ConstructionProject
        var contract: PaymentContract
        var held: AssetRef
        var listed: Bool
        var capacity: Int
        var capacityUnit: String
    }

    private func worksDraft(_ works: Works, daily: Double?, atOnce: Bool = false) -> Result<WorksDraft, ContractRefusal> {
        var trial = state
        let rules = BuildRules(state: state, data: data)
        let candidate: Result<ConstructionProject, BuildRefusal>
        let held: AssetRef
        switch works {
        case .new(let plot, let kind, let floors, let luxury):
            held = plot
            candidate = rules.buildCandidate(&trial, plotRef: plot, kind: kind, floors: floors, luxury: luxury, mode: .projectManager)
        case .upgrade(let building, let scope, let luxury):
            held = building
            candidate = rules.upgradeCandidate(&trial, buildingRef: building, scope: scope, luxury: luxury, mode: .projectManager)
        case .home(let plot, let classID):
            held = plot
            guard let land = trial.plot(plot) else { return .failure(.build(.plotNotOwned)) }
            let design = HomeCatalog.design(countryCode: land.country, classID)
            guard land.sizeM2 >= design.minPlot else { return .failure(.build(.plotTooSmall)) }
            let spec = rules.property.spec(for: design.buildingKind)
            let floors = min(max(design.floors, spec.floorsMin), spec.floorsMax)
            let cost = homeBuildCost(classID, countryCode: land.country)
            candidate = rules.buildCandidate(&trial, plotRef: plot, kind: design.buildingKind, floors: floors, luxury: 1, mode: .projectManager).map { $0.priced(at: cost, homeClass: classID.rawValue) }
        }
        switch candidate {
        case .failure(let why): return .failure(.build(why))
        case .success(var project):
            let spec = rules.property.spec(for: project.kind)
            let existing = project.targetBuildingID.flatMap { _ in trial.building(held) }
            var floors = existing?.floors ?? 0
            var rooms = existing?.extraRooms ?? 0
            switch project.scope {
            case .newBuilding(let n): floors = n
            case .addFloors(let n): floors += n
            case .addRooms(let n): rooms += n
            case .raiseLuxury: break
            }
            var lines = [ContractCostLine("materials", "Materials", jsRound(project.plan.materialCost)),
                         ContractCostLine("crew", "Building crew", jsRound(project.plan.crewCost))]
            if let height = project.plan.heightCost { lines.append(ContractCostLine("height", "Foundation and lifts", jsRound(height))) }
            if let permit = project.plan.permit { lines.append(ContractCostLine("permits", "Building permit", jsRound(permit.fee))) }
            var fee = jsRound(project.projectManagerFee)
            if case .home(_, let classID) = works { fee = homeBuildCost(classID, countryCode: project.plot.country) - lines.reduce(0) { $0 + $1.amount } }
            lines.append(ContractCostLine("contractor", "Contractor's fee", fee))
            let id = trial.makeID()
            project.contractID = id
            let cityName = data.countries[project.plot.country]?.city(project.plot.city)?.name ?? project.plot.city
            var contract = PaymentContract(id: id, subject: .construction, title: BuildProjectNames.title(project), sellerName: "\(cityName) Building Company",
                                           lines: lines, startDay: trial.contractDay, dailyPayment: daily, assets: [held], projectID: project.id, atOnce: atOnce)
            contract.workInProgress = contract.cashPrice
            return .success(WorksDraft(state: trial, project: project, contract: contract, held: held, listed: state.marketWorld.market.isListed(held),
                                       capacity: project.plot.scaled(spec.capacity.capacity(floors: floors, extraRooms: rooms), project.kind, tuning: rules.property), capacityUnit: spec.capacity.unit.rawValue))
        }
    }

    private func worksQuote(_ d: WorksDraft) -> ContractQuote {
        var q = quote(d.contract, extraBlock: d.listed ? .listedForSale : nil)
        q.buildDays = (state.permitWeeks(d.project.plan.permitWeeks, city: d.project.plot.city, country: d.project.plot.country) + d.project.plan.weeks) * 7
        q.crew = d.project.plan.crewNeeded
        q.capacity = d.capacity
        q.capacityUnit = d.capacityUnit
        return q
    }

    private mutating func signWorks(_ works: Works, daily: Double?, atOnce: Bool = false) -> Result<Int, ContractRefusal> {
        switch worksDraft(works, daily: daily, atOnce: atOnce) {
        case .failure(let why): return .failure(why)
        case .success(let d):
            if let why = signBlock(d.contract) { return .failure(why) }
            if d.listed { return .failure(.listedForSale) }
            var trial = d.state
            ContractPayments.payDeposit(&trial, contract: d.contract)
            trial.storeContract(d.contract)
            if case .failure(let why) = BuildRules(state: state, data: data).begin(&trial, project: d.project) { return .failure(.build(why)) }
            commit(trial)
            return .success(d.contract.id)
        }
    }

    public func quoteConstructionContract(plot: AssetRef, kind: BuildingKind, floors: Int, luxury: Int = 1, atOnce: Bool = false) -> Result<ContractQuote, ContractRefusal> {
        worksDraft(.new(plot: plot, kind: kind, floors: floors, luxury: luxury), daily: nil, atOnce: atOnce).map { worksQuote($0) }
    }

    @discardableResult
    public mutating func signConstructionContract(plot: AssetRef, kind: BuildingKind, floors: Int, luxury: Int = 1, dailyPayment: Double? = nil, atOnce: Bool = false) -> Result<Int, ContractRefusal> {
        signWorks(.new(plot: plot, kind: kind, floors: floors, luxury: luxury), daily: dailyPayment, atOnce: atOnce)
    }

    public func quoteHomeBuild(plot: AssetRef, classID: HomeClassID) -> Result<ContractQuote, ContractRefusal> {
        worksDraft(.home(plot: plot, classID: classID), daily: nil).map { worksQuote($0) }
    }

    @discardableResult
    public mutating func signHomeBuild(plot: AssetRef, classID: HomeClassID, dailyPayment: Double? = nil) -> Result<Int, ContractRefusal> {
        signWorks(.home(plot: plot, classID: classID), daily: dailyPayment)
    }

    public func quoteUpgradeContract(building: AssetRef, scope: ConstructionScope, luxury: Int? = nil) -> Result<ContractQuote, ContractRefusal> {
        worksDraft(.upgrade(building: building, scope: scope, luxury: luxury), daily: nil).map { worksQuote($0) }
    }

    @discardableResult
    public mutating func signUpgradeContract(building: AssetRef, scope: ConstructionScope, luxury: Int? = nil, dailyPayment: Double? = nil) -> Result<Int, ContractRefusal> {
        signWorks(.upgrade(building: building, scope: scope, luxury: luxury), daily: dailyPayment)
    }

    private func premisesDraft(companyID: Int, listing: CompanySetup.Listing, cityID: String?, daily: Double?) -> Result<PremisesContractDraft, ContractRefusal> {
        PremisesContractDraft.make(state, data: data, companyID: companyID, listing: listing, cityID: cityID, daily: daily)
    }

    private func premisesTrial(companyID: Int, listing: CompanySetup.Listing, cityID: String?, contract: PaymentContract?, pace: Stores.FitOutPace, from base: GameState) -> (GameState, CompanySetup.PremisesResult) {
        var trial = base
        if let contract { trial.nextID = max(trial.nextID, contract.id) }
        if cityID != nil, let status = trial.company(companyID)?.status, status != .open, status != .setup { return (base, .bad) }
        let result = CompanySetup.setPremises(&trial, companyID: companyID, listing: listing, buy: true, data: data, additionalLocationIn: cityID, sellerContract: contract, pace: pace)
        return (trial, result)
    }

    public func quotePremisesContract(companyID: Int, listing: CompanySetup.Listing, financing: ContractFinancing, cityID: String? = nil, pace: Stores.FitOutPace = .standard) -> Result<ContractQuote, ContractRefusal> {
        premisesDraft(companyID: companyID, listing: listing, cityID: cityID, daily: nil).flatMap { d in
            let works = d.terms.fitOut * pace.costFactor
            let fitOut = works > 0 ? [ContractCostLine("fitout", "Fit-out", jsRound(works))] : []
            var rich = state
            rich.cash = max(rich.cash, 1e12)
            let locked: ContractRefusal? = cityID != nil && !canOpenLocations ? .levelLocked : nil
            if financing == .sellerContract {
                let possible = premisesTrial(companyID: companyID, listing: listing, cityID: cityID, contract: d.contract, pace: pace, from: rich).1 == .ok
                return .success(quote(d.contract, paidNow: fitOut, extraBlock: locked ?? (possible || state.hasLateContract ? nil : .premisesUnavailable)))
            }
            let (trial, result) = premisesTrial(companyID: companyID, listing: listing, cityID: cityID, contract: nil, pace: pace, from: rich)
            let before = Set(state.loans.map(\.id))
            let loan = trial.loans.first { !before.contains($0.id) }
            let down = jsRound(d.terms.downPayment)
            let monthly = loan?.monthlyPayment ?? 0
            let due = down + fitOut.reduce(0) { $0 + $1.amount }
            var block: ContractRefusal? = locked
            if block == nil, state.hasLateContract { block = .lateContract }
            if block == nil { block = taxBlock }
            if block == nil, state.cash < due { block = .notEnoughCash }
            if block == nil, result != .ok || premisesTrial(companyID: companyID, listing: listing, cityID: cityID, contract: nil, pace: pace, from: state).1 != .ok { block = .premisesUnavailable }
            return .success(ContractQuote(subject: .premises, financing: .bankMortgage, title: d.contract.title, sellerName: d.contract.sellerName, lines: d.contract.lines,
                                          cashPrice: d.contract.cashPrice, contractPrice: down + monthly * Double(MortgageTerms.months), deposit: down,
                                          termDays: MortgageTerms.months * MortgageTerms.daysPerMonth, minimumDaily: (monthly / Double(MortgageTerms.daysPerMonth)).rounded(.up),
                                          paidNow: fitOut, signBlock: block))
        }
    }

    @discardableResult
    public mutating func signPremisesContract(companyID: Int, listing: CompanySetup.Listing, financing: ContractFinancing, cityID: String? = nil, dailyPayment: Double? = nil, choices: StorePlans.Choices? = nil) -> Result<Int, ContractRefusal> {
        if cityID != nil, !canOpenLocations { return .failure(.levelLocked) }
        if state.hasLateContract { return .failure(.lateContract) }
        switch premisesDraft(companyID: companyID, listing: listing, cityID: cityID, daily: dailyPayment) {
        case .failure(let why): return .failure(why)
        case .success(let d):
            let contract: PaymentContract? = financing == .sellerContract ? d.contract : nil
            let pace = choices?.pace ?? .standard
            if let contract, let why = signBlock(contract, extra: d.terms.fitOut * pace.costFactor) { return .failure(why) }
            if contract == nil, let taxBlock { return .failure(taxBlock) }
            var (trial, result) = premisesTrial(companyID: companyID, listing: listing, cityID: cityID, contract: contract, pace: pace, from: state)
            if result == .ok, let choices, !StorePlans.apply(choices, to: &trial, companyID: companyID, building: listing.building, data: data) { result = .notEnoughCash }
            switch result {
            case .notEnoughCash: return .failure(.notEnoughCash)
            case .bad: return .failure(.premisesUnavailable)
            case .ok:
                let before = Set(state.loans.map(\.id))
                commit(trial)
                return .success(contract?.id ?? trial.loans.first { !before.contains($0.id) }?.id ?? 0)
            }
        }
    }

    private func franchiseDraft(brandID: String, cityID: String, daily: Double?) -> Result<PaymentContract, ContractRefusal> {
        guard let brand = franchiseBrand(brandID) else { return .failure(.notAgreed) }
        let applied = franchiseApplication(brandID)["country"].string
        let country = applied.isEmpty ? state.homeCountryCode : applied
        let fee = jsRound(franchiseAgreedTerms(brandID)?.fee ?? franchiseEntryFee(brand, country: country))
        let lines = Self.split(fee, [("support", "Opening training and support", PaymentContractTuning.franchiseSupportShare)], rest: ("licence", "Franchise licence"))
        var seed = state
        let cityName = data.countries[country]?.city(cityID)?.name ?? cityID
        return .success(PaymentContract(id: seed.makeID(), subject: .franchiseSite, title: "\(brand.name) franchise in \(cityName)", sellerName: brand.name,
                                        lines: lines, startDay: state.contractDay, dailyPayment: daily))
    }

    public func quoteFranchiseContract(brandID: String, cityID: String) -> Result<ContractQuote, ContractRefusal> {
        franchiseDraft(brandID: brandID, cityID: cityID, daily: nil).map { quote($0, extraBlock: franchiseAgreedTerms(brandID) == nil ? .notAgreed : nil) }
    }

    public mutating func signFranchiseContract(brandID: String, cityID: String, name: String?, pick: NewCompanyPlan.Pick?, dailyPayment: Double? = nil) -> Result<NewCompanyOutcome, ContractRefusal> {
        guard franchiseAgreedTerms(brandID) != nil else { return .failure(.notAgreed) }
        switch franchiseDraft(brandID: brandID, cityID: cityID, daily: dailyPayment) {
        case .failure(let why): return .failure(why)
        case .success(var contract):
            if let why = signBlock(contract) { return .failure(why) }
            if let why = sellerHold(pick, pick.flatMap { franchiseStart(brandID: brandID, cityID: cityID, listingIndex: $0.listingIndex) }) { return .failure(why) }
            var trial = self
            var ids = trial.state
            contract.id = ids.makeID()
            trial.commit(ids)
            switch trial.startFranchisedCompany(brandID: brandID, cityID: cityID, name: name, pick: pick, financed: contract) {
            case .failure(let why): return .failure(.company(why))
            case .success(let outcome):
                guard trial.state.paymentContract(contract.id) != nil else { return .failure(.notEnoughCash) }
                if pick?.buy == true, outcome.premises != .ok { return .failure(outcome.premises == .notEnoughCash ? .notEnoughCash : .premisesUnavailable) }
                self = trial
                return .success(outcome)
            }
        }
    }

    private func expansionDraft(companyID: Int, countryCode: String, daily: Double?) -> Result<(PaymentContract, Country), ContractRefusal> {
        guard let co = state.company(companyID), co.status == .open, let bd = data.catalog[co.type] else { return .failure(.abroad(.notOpen)) }
        guard let country = data.countries[countryCode], countryCode != co.countryCode else { return .failure(.abroad(.unknownCountry)) }
        if co.reputation < Abroad.minimumReputation { return .failure(.abroad(.brandTooWeak)) }
        if let why = CompanySetup.banReason(co.type, country: country) { return .failure(.abroad(.banned(why))) }
        let fee = CompanySetup.foreignEntryFee(bd, countryCode: countryCode, state: state, data: data, context: context)
        let lines = [ContractCostLine("entry", "Local representative, travel and legal counsel", fee),
                     ContractCostLine("registration", "Company registration", jsRound(country.registrationFee))].filter { $0.amount > 0 }
        var seed = state
        return .success((PaymentContract(id: seed.makeID(), subject: .expansion, title: "\(co.name) in \(country.name)", sellerName: "\(country.name) Business Registry",
                                         lines: lines, startDay: state.contractDay, dailyPayment: daily), country))
    }

    public func quoteExpansionContract(companyID: Int, countryCode: String) -> Result<ContractQuote, ContractRefusal> {
        expansionDraft(companyID: companyID, countryCode: countryCode, daily: nil).map { contract, country -> ContractQuote in
            let reserve = max(country.shareCapitalMinimum, context.currency(countryCode, state).scaledPrice(50000))
            return quote(contract, extraBlock: !levelOpen(.abroad) ? .levelLocked : state.cash < contract.deposit + reserve ? .notEnoughCash : nil)
        }
    }

    @discardableResult
    public mutating func signExpansionContract(companyID: Int, countryCode: String, cityID: String? = nil, dailyPayment: Double? = nil) -> Result<Int, ContractRefusal> {
        guard levelOpen(.abroad) else { return .failure(.levelLocked) }
        switch expansionDraft(companyID: companyID, countryCode: countryCode, daily: dailyPayment) {
        case .failure(let why): return .failure(why)
        case .success((var contract, _)):
            if let why = signBlock(contract) { return .failure(why) }
            var trial = state
            switch Abroad.expand(&trial, companyID: companyID, country: countryCode, cityID: cityID, data: data, context: context, financedDeposit: contract.deposit) {
            case .failure(let why): return .failure(.abroad(why))
            case .success(let id):
                contract.id = trial.makeID()
                contract.companyID = id
                ContractPayments.payDeposit(&trial, contract: contract)
                trial.storeContract(contract)
                commit(trial)
                return .success(contract.id)
            }
        }
    }

    private func preview(tradeID: String, cityID: String, size: Double?, countryCode: String?, listingIndex: Int, spot: FoundingPlace? = nil) -> (engine: GameEngine, companyID: Int, listing: CompanySetup.Listing)? {
        let code = countryCode ?? state.homeCountryCode
        guard let bd = data.catalog[tradeID], let city = data.countries[code]?.city(cityID) ?? data.countries[code]?.cities.first,
              let made = previewCompany(tradeID: tradeID, cityID: cityID, size: size ?? CompanySetup.recommendedSize(bd, city: city), countryCode: countryCode),
              let co = made.state.company(made.companyID) else { return nil }
        var seated = made.state
        let found: CompanySetup.Listing? = spot.map { seated.seatFoundingPlace($0, companyID: made.companyID, buy: true, data: data) }
            ?? CompanySetup.listings(for: co, bd, World(state: made.state, data: data)).first(where: { $0.index == listingIndex })
        guard let listing = found else { return nil }
        var engine = self
        engine.commit(seated)
        return (engine, made.companyID, listing)
    }

    public func foundingListing(_ order: FoundingOrder) -> CompanySetup.Listing? {
        preview(tradeID: order.tradeID, cityID: order.cityID, size: order.size, countryCode: nil, listingIndex: order.pick.listingIndex, spot: order.pick.place)?.listing
    }

    private mutating func found(_ order: FoundingOrder) -> Result<FoundingSigned, ContractRefusal> {
        if order.pick.buy, state.hasLateContract { return .failure(.lateContract) }
        if let why = sellerHold(order.pick, preview(tradeID: order.tradeID, cityID: order.cityID, size: order.size, countryCode: nil, listingIndex: order.pick.listingIndex, spot: order.pick.place)) {
            return .failure(why)
        }
        if let why = firstRunQuote(tradeID: order.tradeID, cityID: order.cityID, size: order.size, pick: order.pick, choices: order.choices)?.refusal {
            return .failure(.refused(why))
        }
        var trial = self
        let before = Set(trial.contractStatuses.map(\.id))
        switch trial.foundCompany(tradeID: order.tradeID, cityID: order.cityID, size: order.size, name: order.name, pick: order.pick, choices: order.choices) {
        case .failure(let why): return .failure(.company(why))
        case .success(let outcome):
            if outcome.premises == .notEnoughCash { return .failure(.notEnoughCash) }
            if order.pick.buy, outcome.premises != .ok { return .failure(.premisesUnavailable) }
            let signed = trial.contractStatuses.first { !before.contains($0.id) && $0.subject == .premises }?.id ?? 0
            self = trial
            return .success(FoundingSigned(outcome: outcome, contractID: signed))
        }
    }

    @discardableResult
    public mutating func signFoundingPremises(_ order: FoundingOrder, financing: ContractFinancing) -> Result<FoundingSigned, ContractRefusal> {
        found(order.financed(financing))
    }

    private func refusal(_ order: FoundingOrder) -> ContractRefusal? {
        var trial = self
        if case .failure(let why) = trial.found(order) { return why }
        return nil
    }

    public func quoteFoundingPremises(_ order: FoundingOrder, financing: ContractFinancing) -> Result<ContractQuote, ContractRefusal> {
        guard let made = preview(tradeID: order.tradeID, cityID: order.cityID, size: order.size, countryCode: nil, listingIndex: order.pick.listingIndex, spot: order.pick.place) else {
            return .failure(.premisesUnavailable)
        }
        return made.engine.quotePremisesContract(companyID: made.companyID, listing: made.listing, financing: financing).map { quoted in
            var q = quoted
            q.signBlock = refusal(order.financed(financing))
            return q
        }
    }

    public func premisesChoiceRefusal(_ order: FoundingOrder) -> ContractRefusal? {
        guard order.pick.buy else { return refusal(order) }
        let cheapest = refusal(order.financed(.sellerContract))
        if cheapest == nil || refusal(order.financed(.bankMortgage)) == nil { return nil }
        return cheapest
    }

    private func franchiseStart(brandID: String, cityID: String, listingIndex: Int) -> (engine: GameEngine, companyID: Int, listing: CompanySetup.Listing)? {
        guard let brand = franchiseBrand(brandID) else { return nil }
        let applied = franchiseApplication(brandID)["country"].string
        let country = applied.isEmpty ? state.homeCountryCode : applied
        guard let city = data.countries[country]?.city(cityID), let bd = data.catalog[brand.tradeID] else { return nil }
        return preview(tradeID: brand.tradeID, cityID: cityID, size: CompanySetup.recommendedSize(bd, city: city, brandStrength: brand.strength / 100),
                       countryCode: country, listingIndex: listingIndex)
    }

    private func sellerHold(_ pick: NewCompanyPlan.Pick?, _ made: (engine: GameEngine, companyID: Int, listing: CompanySetup.Listing)?) -> ContractRefusal? {
        guard let pick, pick.buy, pick.financing == .sellerContract, let made, let co = made.engine.state.company(made.companyID),
              let terms = CompanySetup.premisesTerms(co, made.listing, data: data, world: World(state: made.engine.state, data: data)) else { return nil }
        return graceHeld(PaymentContract.contractPrice(cashPrice: terms.purchasePrice)) ? .graceHold : nil
    }

    private func franchiseRefusal(brandID: String, cityID: String, pick: NewCompanyPlan.Pick) -> ContractRefusal? {
        var trial = self
        switch trial.signFranchiseContract(brandID: brandID, cityID: cityID, name: nil, pick: pick) {
        case .failure(let why): return why
        case .success(let outcome): return outcome.premises == .notEnoughCash ? .notEnoughCash : outcome.premises == .bad ? .premisesUnavailable : nil
        }
    }

    public func franchisePremisesRefusal(brandID: String, cityID: String, pick: NewCompanyPlan.Pick) -> ContractRefusal? {
        var first = pick
        first.financing = pick.buy ? .sellerContract : nil
        guard let why = franchiseRefusal(brandID: brandID, cityID: cityID, pick: first) else { return nil }
        if pick.buy {
            var second = pick
            second.financing = .bankMortgage
            if franchiseRefusal(brandID: brandID, cityID: cityID, pick: second) == nil { return nil }
        }
        return why
    }

    public func quoteFranchisePremises(brandID: String, cityID: String, listingIndex: Int, financing: ContractFinancing) -> Result<ContractQuote, ContractRefusal> {
        guard let made = franchiseStart(brandID: brandID, cityID: cityID, listingIndex: listingIndex) else { return .failure(.premisesUnavailable) }
        return made.engine.quotePremisesContract(companyID: made.companyID, listing: made.listing, financing: financing).map { quoted in
            var q = quoted
            q.signBlock = franchiseRefusal(brandID: brandID, cityID: cityID, pick: .init(listingIndex: listingIndex, buy: true, financing: financing))
            return q
        }
    }

    private func listingDraft(companyID: Int, offerID: String, daily: Double?) -> Result<(PlaceMarket.Offer, PaymentContract), ContractRefusal> {
        guard let offer = placeOffers().first(where: { $0.id == offerID }), offer.isSale, offer.contractAvailable,
              placeCandidates(for: offer).contains(where: { $0.companyID == companyID }) else { return .failure(.premisesUnavailable) }
        let lines = Self.split(offer.price, [("legal", "Legal work and registration", PaymentContractTuning.premisesLegalShare)], rest: ("property", "Premises"))
        var seed = state
        return .success((offer, PaymentContract(id: seed.makeID(), subject: .premises, title: offer.title, sellerName: offer.listing.landlord, lines: lines,
                                                startDay: state.contractDay, dailyPayment: daily, companyID: companyID)))
    }

    public func quoteListingContract(companyID: Int, offerID: String) -> Result<ContractQuote, ContractRefusal> {
        listingDraft(companyID: companyID, offerID: offerID, daily: nil).map { quote($0.1) }
    }

    @discardableResult
    public mutating func signListingContract(companyID: Int, offerID: String, dailyPayment: Double? = nil) -> Result<Int, ContractRefusal> {
        switch listingDraft(companyID: companyID, offerID: offerID, daily: dailyPayment) {
        case .failure(let why): return .failure(why)
        case .success((let offer, var contract)):
            if let why = signBlock(contract) { return .failure(why) }
            let building = offer.listing.building
            var bought = state
            var world = bought.marketWorld
            world.market.listings.removeAll { $0.id == offer.listingID }
            bought.marketWorld = world
            CompanySetup.returnDeposit(&bought, companyID: companyID)
            bought.releasePremises(ofBusiness: companyID)
            guard bought.lease(on: building) == nil, (try? bought.holdings.transfer(building, to: bought.playerOwner)) != nil,
                  bought.useBuilding(building, forBusiness: companyID) else { return .failure(.premisesUnavailable) }
            if bought.cash < contract.deposit { return .failure(.notEnoughCash) }
            contract.id = bought.makeID()
            contract.assets = [offer.listing.building]
            bought.setBuildingDetail(offer.listing.building, BuildingDetail.value, .number(offer.price))
            bought.setBuildingDetail(offer.listing.building, BuildingDetail.cost, .number(offer.price))
            ContractPayments.payDeposit(&bought, contract: contract)
            bought.storeContract(contract)
            commit(bought)
            return .success(contract.id)
        }
    }
}
