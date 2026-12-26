import Foundation
import GameCore
import Businesses
import Events
import PlayerMarket

public enum MarketActionResult: Equatable, Sendable {
    case done(listingID: Int?)
    case refused(String)

    public var isRefused: Bool { if case .refused = self { return true } else { return false } }
    public var listingID: Int? { if case .done(let id) = self { return id } else { return nil } }
}

extension MarketError {
    public var refusalText: String {
        switch self {
        case .invalidListing: return "That listing is not valid."
        case .priceOutsideBand(let reference): return "The price must stay between half and double the market price (\(Int(saturating: reference.rounded())))."
        case .alreadyListed: return "That is already for sale."
        case .alreadyLeased: return "That building is already let."
        case .tenantCannotList: return "A tenant cannot sell or sublet the building."
        case .listingNotFound: return "That listing is gone."
        case .listingExpired: return "That listing has ended."
        case .notTheSeller: return "That is not your listing."
        case .buyerIsSeller: return "You cannot buy your own listing."
        case .quantityUnavailable: return "That quantity is not available."
        case .insufficientFunds(let needed): return "You need \(Int(saturating: needed.rounded())) in the account."
        case .leaseNotFound: return "That lease is gone."
        case .notALeaseParty: return "You are not part of that lease."
        case .noticeAlreadyGiven: return "Notice was already given."
        case .rentNotDue: return "The rent is not due yet."
        case .evictionNotAllowed: return "Eviction needs two missed months."
        case .leaseNotHeldBySeller: return "The business lease is not yours."
        case .notOwned: return "You do not own that."
        case .assetNotIdle: return "It is in use. Free it first."
        case .notEnoughStock: return "You do not hold that much unlisted stock here."
        case .securedAsset: return "A loan is secured on it. Repay the loan first."
        case .inTransit: return "It has not arrived yet."
        case .noValue: return "It has no value to price against."
        case .unknownModel: return "That machine cannot be priced."
        case .financing(let why): return why
        }
    }
}

public extension GameEngine {
    @discardableResult
    mutating func listGoodsForSale(good: GoodID, quantity: Int, unitPrice: Double, countryCode: String? = nil) -> MarketActionResult {
        list { s in ListingRequest(seller: s.playerOwner, kind: .goods, countryCode: countryCode ?? s.homeCountryCode, good: good, quantity: quantity, unitPrice: unitPrice) }
    }

    @discardableResult
    mutating func listMachineForSale(asset: AssetRef, unitPrice: Double) -> MarketActionResult {
        list { s in ListingRequest(seller: s.playerOwner, kind: .equipmentOrVehicle, countryCode: s.homeCountryCode, assets: [asset], unitPrice: unitPrice) }
    }

    @discardableResult
    mutating func listBuildingForSale(building: AssetRef, price: Double) -> MarketActionResult {
        list { s in ListingRequest(seller: s.playerOwner, kind: .buildingForSale, countryCode: s.marketCountry(of: building), assets: [building], unitPrice: price) }
    }

    @discardableResult
    mutating func listBuildingForRent(building: AssetRef, monthlyRent: Double, termMonths: Int) -> MarketActionResult {
        list { s in ListingRequest(seller: s.playerOwner, kind: .buildingForRent, countryCode: s.marketCountry(of: building), assets: [building], unitPrice: monthlyRent, leaseTermMonths: termMonths) }
    }

    @discardableResult
    mutating func listPlotForSale(plot: AssetRef, price: Double) -> MarketActionResult {
        list { s in ListingRequest(seller: s.playerOwner, kind: .plot, countryCode: s.marketCountry(of: plot), assets: [plot], unitPrice: price) }
    }

    internal mutating func listPlotForRent(plot: AssetRef, monthlyRent: Double) -> MarketActionResult {
        list { s in ListingRequest(seller: s.playerOwner, kind: .plotForRent, countryCode: s.marketCountry(of: plot), assets: [plot], unitPrice: monthlyRent, leaseTermMonths: PlotLetting.termMonths) }
    }

    @discardableResult
    mutating func listBusinessForSale(companyID: Int, price: Double) -> MarketActionResult {
        guard let company = state.company(companyID), company.status.isLive else { return .refused("That business is gone.") }
        if let why = SaleListings.boardBlock(state, companyID: companyID) ?? SaleListings.contractBlock(state, companyID: companyID) { return .refused(why) }
        if Shareholders.isBlocked(state, companyID: companyID) { return .refused("The other owners block big moves for now.") }
        if state.liveShareListing(companyID: companyID) != nil { return .refused("A share of \(company.name) is for sale in Marketplace: withdraw that first.") }
        if company.ownership < 99.99 { return .refused("Other owners hold part of \(company.name). It cannot be listed whole.") }
        if let why = CompanyPackage.resaleProblem(state, companyID: companyID) { return .refused(why) }
        return list(soldCompanyID: companyID) { s in
            ListingRequest(seller: s.playerOwner, kind: .wholeBusiness, countryCode: company.countryCode, unitPrice: price, bundle: s.businessBundle(companyID))
        }
    }

    @discardableResult
    mutating func listBusinessShare(companyID: Int, percent: Int, price: Double) -> MarketActionResult {
        guard let company = state.company(companyID), company.status.isLive else { return .refused("That business is gone.") }
        if let why = state.businessShareProblem(companyID: companyID, percent: percent) ?? CompanyPackage.resaleProblem(state, companyID: companyID) { return .refused(why) }
        let seller = state.playerOwner
        return list { _ in
            ListingRequest(seller: seller, kind: .businessShare, countryCode: company.countryCode, unitPrice: price, bundle: .share(companyID: companyID, percent: percent))
        }
    }

    @discardableResult
    mutating func renewMarketListing(_ listingID: Int) -> MarketActionResult {
        if let refusal = consumeServerApproval(listingID: listingID) { return refusal }
        var result = MarketActionResult.done(listingID: listingID)
        update { s, d, _ in
            var world = s.marketWorld
            if case .failure(let error) = s.marketRenew(listingID: listingID, by: s.playerOwner, world: &world) { result = .refused(error.refusalText) }
            s.marketWorld = world
        }
        return result
    }

    @discardableResult
    mutating func withdrawMarketListing(_ listingID: Int) -> MarketActionResult {
        if let refusal = consumeServerApproval(listingID: listingID) { return refusal }
        var result = MarketActionResult.done(listingID: listingID)
        update { s, _, _ in
            var world = s.marketWorld
            if case .failure(let error) = s.marketWithdraw(listingID: listingID, by: s.playerOwner, world: &world) { result = .refused(error.refusalText) }
            s.marketWorld = world
        }
        return result
    }

    @discardableResult
    mutating func buyFromMarket(listingID: Int, quantity: Int? = nil) -> MarketActionResult {
        if let refusal = consumeServerApproval(listingID: listingID) { return refusal }
        return holdingBigPurchaseDuringGrace(refused: .refused(GraceRules.bigPurchaseRefusal)) { engine in
            var result = MarketActionResult.done(listingID: listingID)
            engine.update { s, d, _ in
                let catalog = MarketCatalog(state: s, data: d)
                var world = s.marketWorld
                s.ensureComputerPlayers(world: &world, catalog: catalog)
                if case .failure(let error) = s.marketBuy(listingID: listingID, buyer: s.playerOwner, quantity: quantity, buyerCountryCode: s.homeCountryCode, world: &world, catalog: catalog) {
                    result = .refused(error.refusalText)
                }
                s.marketWorld = world
            }
            return result
        }
    }

    @discardableResult
    mutating func rentFromMarket(listingID: Int) -> MarketActionResult {
        buyFromMarket(listingID: listingID)
    }

    @discardableResult
    mutating func giveMarketLeaseNotice(leaseID: Int) -> MarketActionResult {
        var result = MarketActionResult.done(listingID: nil)
        update { s, _, _ in
            var world = s.marketWorld
            if case .failure(let error) = s.marketGiveNotice(leaseID: leaseID, by: s.playerOwner, world: &world) { result = .refused(error.refusalText) }
            s.marketWorld = world
        }
        return result
    }

    private mutating func list(soldCompanyID: Int? = nil, _ makeRequest: (GameState) -> ListingRequest) -> MarketActionResult {
        var result = MarketActionResult.done(listingID: nil)
        update { s, d, _ in
            let catalog = MarketCatalog(state: s, data: d)
            var world = s.marketWorld
            s.ensureComputerPlayers(world: &world, catalog: catalog)
            let request = makeRequest(s)
            if request.kind == .plot, request.assets.contains(where: { s.isPlotLetOrOffered($0, world: world) }) {
                result = .refused(BuildRefusal.plotLet.message)
            } else if request.assets.contains(where: { s.isFrozen($0) }) {
                result = .refused(ContractRefusal.assetFrozen.message)
            } else if !request.kind.isRent, request.assets.contains(where: { s.isUnderContract($0) }) {
                result = .refused(ContractRefusal.unpaidContract.message)
            } else {
                switch s.marketList(request, world: &world, catalog: catalog, soldCompanyID: soldCompanyID) {
                case .success(let id): result = .done(listingID: id)
                case .failure(let error): result = .refused(error.refusalText)
                }
            }
            s.marketWorld = world
        }
        return result
    }
}

extension GameState {
    func marketCountry(of building: AssetRef) -> String {
        guard let record = holdings.record(building) else { return homeCountryCode }
        if let code = record.detail[BuildingDetail.country]?.string { return code }
        return self.building(record)?.plot.country ?? plot(record)?.country ?? homeCountryCode
    }

    func businessBundle(_ companyID: Int) -> BusinessBundle {
        let used = holdings.used(by: companyID)
        let owned = used.filter { $0.ref.kind == .building && $0.owner == playerOwner }.map(\.ref)
        let leasedIDs = used.filter { $0.ref.kind == .building && $0.owner != playerOwner }.compactMap { lease(on: $0.ref) }.filter { $0.tenant == playerOwner }.map(\.id)
        let machines = used.filter { $0.ref.kind == .equipment || $0.ref.kind == .vehicle }.map(\.ref)
        let staff = used.filter { $0.ref.kind == .employmentContract }.map(\.ref)
        return BusinessBundle(buildings: owned, equipment: machines, staffContracts: staff, leaseIDs: leasedIDs, loanIDs: loans(onAssetsOf: companyID).map(\.id))
    }
}
