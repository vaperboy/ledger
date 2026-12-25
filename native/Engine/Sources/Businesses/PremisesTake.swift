import Foundation
import GameCore
import Countries
import Finance

extension CompanySetup {
    public static let leaseTermMonths = 12
    public static let franchiseRentFactor = 0.85

    public static func rentsThroughFranchisor(_ co: Company) -> Bool { co.value(CompanyKey.franchisee)["bld"].bool }

    public static func movingIn(_ s: GameState, companyID: Int, additional: Bool) -> Bool {
        !additional && s.premises(ofBusiness: companyID).hasPlace && s.company(companyID)?.status == .open
    }

    public static func leaveOldPlace(_ s: inout GameState, companyID: Int, additional: Bool) {
        guard !additional, !movingIn(s, companyID: companyID, additional: additional) else { return }
        returnDeposit(&s, companyID: companyID)
        s.releasePremises(ofBusiness: companyID)
    }

    @discardableResult
    public static func occupy(_ s: inout GameState, companyID: Int, building: AssetRef, kind: String, squareMetres: Double, fitOut: Double,
                              additional: Bool, moving: Bool, fitsFirst: Bool, pace: Stores.FitOutPace = .standard) -> Bool {
        let taken = additional || moving ? s.addLocation(building, toBusiness: companyID) : s.useBuilding(building, forBusiness: companyID)
        guard taken else { return false }
        if fitsFirst {
            startFitOut(&s, building: building, kind: kind, squareMetres: squareMetres, moving: moving, pace: pace)
        } else {
            s.setBuildingDetail(building, BuildingDetail.fitReady, nil)
            s.setBuildingDetail(building, BuildingDetail.movingIn, nil)
        }
        payFitOut(&s, companyID: companyID, amount: fitOut, added: fitsFirst)
        return true
    }

    public static func setPremises(_ s: inout GameState, companyID: Int, listing lst: Listing?, buy: Bool = false, data: GameData, additionalLocationIn locationCityID: String? = nil, sellerContract: PaymentContract? = nil, pace: Stores.FitOutPace = .standard) -> PremisesResult {
        guard let i = s.companyIndex(companyID), let bd = data.catalog[s.companies[i].type], let kind0 = bd.premisesKind,
              case let kind = (PremisesExtras.isHomeTrade(bd) && lst != nil) ? PremisesExtras.placeKind(bd) : kind0,
              data.catalog.tables.premises[kind] != nil else { return .bad }
        let additional = locationCityID != nil
        var probe = s.companies[i]
        if let locationCityID { probe.cityID = locationCityID }
        if additional && (kind == "home" || kind == "none") { return .bad }
        if kind == "home" || kind == "none" {
            returnDeposit(&s, companyID: companyID)
            s.releasePremises(ofBusiness: companyID)
            return .ok
        }
        let w = World(state: s, data: data)
        guard let lst, let t0 = premisesTerms(probe, lst, data: data, world: w),
              let record = s.holdings.record(lst.building) ?? offeredBuildings(for: probe, bd, w).first(where: { $0.ref == lst.building }), record.usedBy == nil, record.owner != s.playerOwner, s.lease(on: record.ref) == nil else { return .bad }
        let old = s.premises(ofBusiness: companyID)
        let moving = movingIn(s, companyID: companyID, additional: additional)
        if moving && Stores.isMoving(s, businessID: companyID) { return .bad }
        let refund = !additional && !moving && old.hasPlace && !old.owned ? old.deposit : 0
        let co = s.companies[i]
        let franchiseBuilding = !buy && sellerContract == nil && rentsThroughFranchisor(co)
        var t = t0
        if franchiseBuilding { t.rentPerM2Year *= franchiseRentFactor; t.monthlyRent *= franchiseRentFactor; t.deposit = 0 }
        let buy = buy || sellerContract != nil
        t.fitOut *= pace.costFactor
        let upfront = sellerContract?.deposit ?? (buy ? t.downPayment : t.deposit)
        if buy, s.hasLateContract { return .bad }
        if s.cash + refund < upfront + t.fitOut { return .notEnoughCash }
        if buy, sellerContract == nil, !LoanChecks.approves(s, amount: t.purchasePrice - t.downPayment, security: t.purchasePrice - t.downPayment, data: data) { return .bad }
        leaveOldPlace(&s, companyID: companyID, additional: additional)
        if !s.holdings.contains(record.ref) { try? s.holdings.add(record) }
        if var contract = sellerContract {
            contract.assets = [record.ref]
            contract.companyID = companyID
            ContractPayments.payDeposit(&s, contract: contract)
            s.storeContract(contract)
            try? s.holdings.transfer(record.ref, to: s.playerOwner)
            s.setBuildingDetail(record.ref, BuildingDetail.value, .number(t.purchasePrice))
            s.setBuildingDetail(record.ref, BuildingDetail.cost, .number(t.purchasePrice))
        } else if buy {
            Payments.companyPays(&s, companyID: companyID, amount: t.downPayment, category: nil, label: "Premises purchase (equity)")
            let loanID = EquipmentMarket.openLoan(&s, name: "Commercial mortgage", amount: t.purchasePrice - t.downPayment, months: 180,
                                                  extraMargin: max(0.012, Banking.creditMargin(s.credit) * 0.45) + 0.004 - Banking.creditMargin(s.credit))
            if let li = s.loans.firstIndex(where: { $0.id == loanID }) {
                s.loans[li].set("orig", .number(t.purchasePrice - t.downPayment))
                s.loans[li].set("dep", .number(t.downPayment))
            }
            try? s.holdings.transfer(record.ref, to: s.playerOwner)
            s.setBuildingDetail(record.ref, BuildingDetail.value, .number(t.purchasePrice))
            s.setBuildingDetail(record.ref, BuildingDetail.cost, .number(t.purchasePrice))
            s.setBuildingDetail(record.ref, BuildingDetail.loan, .number(Double(loanID)))
            s.secureLoan(loanID, on: record.ref)
        } else {
            if t.deposit > 0 { Payments.companyPays(&s, companyID: companyID, amount: t.deposit, category: nil, label: "Lease deposit (3 months)") }
            s.startLease(on: record.ref, tenant: s.playerOwner, monthlyRent: t.monthlyRent, termMonths: leaseTermMonths)
            s.setBuildingDetail(record.ref, BuildingDetail.deposit, t.deposit > 0 ? .number(t.deposit) : nil)
            var docs = s.companies[i].value(CompanyKey.documents)
            docs["lease_agreement"] = .object(["st": "ok", "done": .number(Double(s.week)), "ok": .number(Double(s.week))])
            s.companies[i].set(CompanyKey.documents, docs)
        }
        let fitsFirst = moving || (additional && old.hasPlace)
        occupy(&s, companyID: companyID, building: record.ref, kind: kind, squareMetres: t.squareMetres, fitOut: t.fitOut, additional: additional, moving: moving, fitsFirst: fitsFirst, pace: pace)
        return .ok
    }

    public static func startFitOut(_ s: inout GameState, building: AssetRef, kind: String, squareMetres: Double, moving: Bool = false, pace: Stores.FitOutPace = .standard) {
        s.setBuildingDetail(building, BuildingDetail.main, nil)
        s.setBuildingDetail(building, BuildingDetail.fitReady, .number(Double(s.week + Stores.fitOutWeeks(kind: kind, squareMetres: squareMetres, pace: pace))))
        s.setBuildingDetail(building, BuildingDetail.movingIn, moving ? .bool(true) : nil)
        if !moving, let id = s.holdings.record(building)?.usedBy, let co = s.company(id) {
            let team = s.staff(of: co).reduce(into: [String: Double]()) { $0[$1.role, default: 0] += 1 }
            s.setBuildingDetail(building, BuildingDetail.homeTeam, .object(team.mapValues { .number($0) }))
        }
    }

    public static func payFitOut(_ s: inout GameState, companyID: Int, amount: Double, added: Bool) {
        guard amount > 0 else { return }
        Payments.companyPays(&s, companyID: companyID, amount: amount, category: nil, label: "Fit-out of premises")
        var eq = s.equipmentRecords(of: companyID)
        let earlier = added ? eq["fit"] : .null
        eq["fit"] = .object(["n": .number(earlier["n"].double + 1), "cond": 1, "bv": .number(earlier["bv"].double + amount), "cost": .number(earlier["cost"].double + amount), "used": 0, "age": 0, "life": 10])
        s.setEquipmentRecords(eq, for: companyID)
    }

    public static func returnDeposit(_ s: inout GameState, companyID: Int) {
        let old = s.premises(ofBusiness: companyID)
        guard old.hasPlace, !old.owned, old.deposit > 0 else { return }
        Payments.companyReceives(&s, companyID: companyID, amount: old.deposit, category: nil, label: "Lease deposit returned")
    }

    public static func giveUpPremises(_ s: inout GameState, companyID: Int, data: GameData) -> Bool {
        guard let i = s.companyIndex(companyID), let bd = data.catalog[s.companies[i].type], bd.premisesKind == "home" else { return false }
        let prem = s.premises(ofBusiness: companyID)
        guard prem.hasPlace, let building = prem.building, !s.isUnderContract(building) else { return false }
        if prem.owned {
            let debt = s.loans.first { $0.id == prem.loanID }?.balance ?? 0
            s.loans.removeAll { $0.id == prem.loanID }
            Payments.companyReceives(&s, companyID: companyID, amount: max(0, prem.value - debt), category: nil, label: "Office sold")
            if debt > prem.value { Payments.companyPays(&s, companyID: companyID, amount: debt - prem.value, category: nil, label: "Mortgage shortfall") }
            ComputerLandlords.takeOver(&s, building: building, countryCode: s.companies[i].countryCode)
        } else {
            returnDeposit(&s, companyID: companyID)
        }
        s.releasePremises(ofBusiness: companyID)
        return true
    }
}
