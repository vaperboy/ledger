import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events

public struct FranchiseNeed: Equatable, Sendable {
    public static let surpriseShare = 0.15
    public var setup: Double
    public var fee: Double
    public var surprises: Double
    public var registering: Double
    public var cover: Double
    public var total: Double { setup + fee + surprises + registering }
    public func missing(usable: Double) -> Double { max(0, total - usable) }
}

public extension GameEngine {

    func reach(companyID: Int) -> BrandReach.Reach? { state.company(companyID).map { BrandReach.reach(state, $0, data: data) } }

    func documentState(companyID: Int, document: String) -> (status: String, weeksLeft: Int) {
        guard let co = state.company(companyID) else { return ("", 0) }
        let d = co.value(CompanyKey.documents)[document]
        return (d["st"].string, max(0, d["done"].int - state.week))
    }

    func isFranchisor(companyID: Int) -> Bool { state.company(companyID)?.value("fr")["on"].bool ?? false }
    func canFranchise(companyID: Int) -> Bool { state.company(companyID).map { FranchiseBrands.isFranchisable($0.type) } ?? false }
    func franchiseApplicants(companyID: Int) -> [Franchising.Applicant] { state.company(companyID).map { Franchising.applicants($0) } ?? [] }
    func franchiseSystem(companyID: Int) -> JSONValue { state.company(companyID)?.value("fr") ?? .null }
    func standardTalkTerms(companyID: Int) -> Franchising.TalkTerms { Franchising.TalkTerms(standardFor: franchiseSystem(companyID: companyID)) }
    func talkSums(companyID: Int, applicantID: Int, terms: Franchising.TalkTerms) -> Franchising.TalkSums? {
        guard let co = state.company(companyID), let a = Franchising.applicants(co).first(where: { $0.id == applicantID }) else { return nil }
        return Franchising.talkSums(state, company: co, applicant: a, terms: terms, data: data)
    }

    @discardableResult
    mutating func launchFranchise(companyID: Int, entryFee: Double, royalty: Double, support: Int) -> Franchising.LaunchResult {
        var r = Franchising.LaunchResult.already
        update { s, _, _ in r = Franchising.launch(&s, companyID: companyID, fee: entryFee, royalty: royalty, support: support) }
        return r
    }

    @discardableResult
    mutating func startFranchise(companyID: Int) -> Franchising.LaunchResult? {
        guard levelOpen(.franchise), let co = state.company(companyID) else { return nil }
        let fee: Double = currency(for: co).scaledPrice(Franchising.standardEntryFee)
        return launchFranchise(companyID: companyID, entryFee: fee, royalty: Franchising.standardRoyalty, support: 0)
    }

    mutating func offerToApplicant(companyID: Int, applicantID: Int, terms: Franchising.TalkTerms) -> Franchising.OfferResult? {
        var r: Franchising.OfferResult?
        update { s, d, c in r = Franchising.makeOffer(&s, companyID: companyID, applicantID: applicantID, terms: terms, data: d, context: c) }
        return r
    }

    @discardableResult
    mutating func terminateFranchiseUnit(companyID: Int, unitID: Int) -> Bool {
        var ok = false
        update { s, _, c in ok = Franchising.terminate(&s, companyID: companyID, unitID: unitID, context: c) }
        return ok
    }

    func masterFranchiseCountries(companyID: Int) -> [Country] {
        guard let co = state.company(companyID), co.value(CompanyKey.franchisor)["on"].bool else { return [] }
        return data.countries.countries.filter { $0.code != co.countryCode && CompanySetup.banReason(co.type, country: $0) == nil }
    }

    var franchiseCountry: String { state.homeCountryCode }

    func franchiseBrands(country: String? = nil) -> [FranchiseBrands.Brand] {
        FranchiseBrands.available(country: country ?? state.homeCountryCode, World(state: state, data: data))
    }
    func franchiseBrand(_ id: String) -> FranchiseBrands.Brand? { FranchiseBrands.brand(id, World(state: state, data: data)) }
    func franchiseApplication(_ brandID: String) -> JSONValue { FranchiseBrands.application(state, brandID) }
    func franchiseAgreedTerms(_ brandID: String) -> FranchiseBrands.Terms? { FranchiseBrands.agreedTerms(state, brandID) }
    func franchiseEntryFee(_ b: FranchiseBrands.Brand, country: String? = nil) -> Double {
        FranchiseBrands.fee(b, country: data.countries.resolve(country ?? state.homeCountryCode, orHome: state.homeCountryCode))
    }
    func franchiseStatus(_ b: FranchiseBrands.Brand) -> FranchiseBrands.Status { FranchiseBrands.status(b, state, World(state: state, data: data)) }

    @discardableResult
    mutating func applyToFranchiseBrand(_ brandID: String, country: String? = nil, cityID: String? = nil) -> FranchiseBrands.ApplyResult {
        guard let b = franchiseBrand(brandID) else { return .closed("Unknown brand.") }
        var r = FranchiseBrands.ApplyResult.already
        update { s, d, _ in r = FranchiseBrands.apply(&s, brand: b, country: country ?? s.homeCountryCode, city: cityID ?? s.player.cityID, data: d) }
        return r
    }

    mutating func negotiateFranchise(_ brandID: String, ask: FranchiseBrands.Ask) -> FranchiseBrands.Negotiation? {
        guard let b = franchiseBrand(brandID) else { return nil }
        var r: FranchiseBrands.Negotiation?
        update { s, d, _ in
            let cc = FranchiseBrands.application(s, brandID)["country"].string
            r = FranchiseBrands.negotiate(&s, brand: b, ask: ask, data: d, country: cc.isEmpty ? nil : cc)
        }
        return r
    }

    mutating func signFranchiseTerms(_ brandID: String, terms: FranchiseBrands.Terms) {
        guard let b = franchiseBrand(brandID) else { return }
        update { s, _, _ in FranchiseBrands.sign(&s, brand: b, terms: terms) }
    }

    func franchiseStartEstimate(brandID: String, cityID: String) -> (estimate: CompanySetup.Estimate, fee: Double, size: Double)? {
        guard let b = franchiseBrand(brandID), let t = franchiseAgreedTerms(brandID), let bd = data.catalog[b.tradeID] else { return nil }
        let country = franchiseApplication(brandID)["country"].string
        let cc = country.isEmpty ? state.homeCountryCode : country
        guard let c = data.countries[cc], let city = c.city(cityID) ?? c.cities.first else { return nil }
        let size = CompanySetup.recommendedSize(bd, city: city, brandStrength: b.strength / 100)
        guard let est = CompanySetup.estimate(tradeID: b.tradeID, cityID: city.id, size: size, countryCode: cc, state: state, data: data) else { return nil }
        return (est, t.fee, size)
    }

    func franchiseStartPlan(brandID: String, cityID: String, pick: NewCompanyPlan.Pick? = nil) -> (plan: NewCompanyPlan, fee: Double)? {
        guard let b = franchiseBrand(brandID), let t = franchiseAgreedTerms(brandID), let est = franchiseStartEstimate(brandID: brandID, cityID: cityID) else { return nil }
        let country = franchiseApplication(brandID)["country"].string
        guard let plan = newCompanyPlan(tradeID: b.tradeID, cityID: cityID, size: est.size, pick: pick, countryCode: country.isEmpty ? nil : country) else { return nil }
        return (plan, t.fee)
    }

    func franchiseNeed(brandID: String, cityID: String, plan: NewCompanyPlan, fee: Double) -> FranchiseNeed {
        let setup = plan.total - plan.feesNow
        return FranchiseNeed(setup: setup, fee: fee, surprises: jsRound((setup + fee) * FranchiseNeed.surpriseShare),
                             registering: plan.feesNow + plan.estimate.shareCapital, cover: franchiseSetupCover(brandID: brandID, cityID: cityID))
    }

    func franchiseSetupCover(brandID: String, cityID: String) -> Double {
        guard let b = franchiseBrand(brandID), let t = franchiseAgreedTerms(brandID), let est = franchiseStartEstimate(brandID: brandID, cityID: cityID) else { return 0 }
        let country = franchiseApplication(brandID)["country"].string
        guard let (tmp, id) = previewCompany(tradeID: b.tradeID, cityID: cityID, size: est.size, countryCode: country.isEmpty ? nil : country),
              let i = tmp.companyIndex(id) else { return 0 }
        return FranchiseBrands.setupGrant(tmp, companyIndex: i, terms: t, data: data)
    }

    mutating func startFranchisedCompanyChoosingPremises(brandID: String, cityID: String, name: String?, pick: NewCompanyPlan.Pick?) -> Result<NewCompanyOutcome, CompanySetup.StartError> {
        startFranchisedCompany(brandID: brandID, cityID: cityID, name: name, pick: pick, financed: nil)
    }

    internal mutating func startFranchisedCompany(brandID: String, cityID: String, name: String?, pick: NewCompanyPlan.Pick?, financed: PaymentContract?) -> Result<NewCompanyOutcome, CompanySetup.StartError> {
        guard let b = franchiseBrand(brandID), let t = franchiseAgreedTerms(brandID) else { return .failure(.notAllowedHere) }
        let country = franchiseApplication(brandID)["country"].string
        let cc = country.isEmpty ? state.homeCountryCode : country
        let size = data.countries[cc].flatMap { c in c.city(cityID).flatMap { city in data.catalog[b.tradeID].map { CompanySetup.recommendedSize($0, city: city, brandStrength: b.strength / 100) } } }
        let nm = (name?.trimmingCharacters(in: .whitespaces)).flatMap { $0.isEmpty ? nil : $0 }
        let r = startCompany(tradeID: b.tradeID, cityID: cityID, size: size, name: nm, countryCode: cc, quickSetup: false)
        guard case .success(let id) = r else {
            if case .failure(let e) = r { return .failure(e) }
            return .failure(.notAllowedHere)
        }
        var out = NewCompanyOutcome(companyID: id, premises: nil, setupNotes: [])
        update { s, d, _ in
            guard let i = s.companyIndex(id) else { return }
            if s.cash >= financed?.deposit ?? t.fee {
                if var contract = financed {
                    contract.companyID = id
                    ContractPayments.payDeposit(&s, contract: contract)
                    s.storeContract(contract)
                    Payments.book(&s, companyID: id, category: "oth", amount: contract.cashPrice, note: "Franchise joining price")
                } else {
                    Payments.companyPays(&s, companyID: id, amount: t.fee, category: "oth", label: "Franchise entry fee: \(b.name)")
                }
                FranchiseBrands.applyToCompany(&s, companyIndex: i, brand: b, terms: t, data: d)
                var m = s.rest[StateKey.franchiseApplications]?.object ?? [:]; m[brandID] = nil; s.rest[StateKey.franchiseApplications] = .object(m)
            } else {
                s.note("Not enough funding for the franchise fee, so \(s.companies[i].name) starts independent.", tone: "bad", companyID: id)
            }
            out.premises = CompanyAssembly.takePickedPremises(&s, data: d, companyID: id, pick: pick)
            out.setupNotes = CompanySetup.quickSetupReport(&s, companyID: id, data: d, options: CompanySetup.SetupOptions()).log
        }
        return .success(out)
    }

    func franchiseeInfo(companyID: Int) -> JSONValue { state.company(companyID)?.value("franchise") ?? .null }
    func franchiseMinimumQuality(companyID: Int) -> Double { Franchising.brandMinimumQuality(franchiseeInfo(companyID: companyID)) }
    func franchiseBuyout(companyID: Int) -> Double { state.company(companyID).map { Franchising.buyout($0, week: state.week) } ?? 0 }

    @discardableResult
    mutating func leaveFranchise(companyID: Int) -> Bool {
        var ok = false
        update { s, _, c in ok = Franchising.leaveFranchise(&s, companyID: companyID, context: c) }
        return ok
    }
}
