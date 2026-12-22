import Foundation
import GameCore
import Countries
import Finance

extension CompanySetup {
    public static let leaseTermMonths = 12
    static let purchaseDownShare = 0.35

    public static func setPremises(_ s: inout GameState, companyID: Int, listing lst: Listing?, buy: Bool = false, data: GameData, additionalLocationIn locationCityID: String? = nil, sellerContract: PaymentContract? = nil) -> PremisesResult {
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
        let refund = !additional && old.hasPlace && !old.owned ? old.deposit : 0
        let co = s.companies[i]
        let franchiseBuilding = !buy && sellerContract == nil && co.value(CompanyKey.franchisee)["bld"].bool
        var t = t0
        if franchiseBuilding { t.rentPerM2Year *= 0.85; t.monthlyRent *= 0.85; t.deposit = 0 }
        let buy = buy || sellerContract != nil
        let upfront = sellerContract?.deposit ?? (buy ? t.downPayment : t.deposit)
        if buy, s.hasLateContract { return .bad }
        if s.cash + refund < upfront + t.fitOut { return .notEnoughCash }
        if buy, sellerContract == nil, !LoanChecks.approves(s, amount: t.purchasePrice - t.downPayment, security: t.purchasePrice - t.downPayment, data: data) { return .bad }
        if !additional {
            returnDeposit(&s, companyID: companyID)
            s.releasePremises(ofBusiness: companyID)
        }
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
        if additional { s.addLocation(record.ref, toBusiness: companyID) } else { s.useBuilding(record.ref, forBusiness: companyID) }
        if t.fitOut > 0 {
            Payments.companyPays(&s, companyID: companyID, amount: t.fitOut, category: nil, label: "Fit-out of premises")
            var eq = s.equipmentRecords(of: companyID)
            let earlier = additional ? eq["fit"] : .null
            eq["fit"] = .object(["n": .number(earlier["n"].double + 1), "cond": 1, "bv": .number(earlier["bv"].double + t.fitOut), "cost": .number(earlier["cost"].double + t.fitOut), "used": 0, "age": 0, "life": 10])
            s.setEquipmentRecords(eq, for: companyID)
        }
        return .ok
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
