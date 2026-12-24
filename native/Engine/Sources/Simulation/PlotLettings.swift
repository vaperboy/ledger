import Foundation
import GameCore
import Businesses
import PlayerMarket
import Property

public struct PlotUseRead: Equatable, Sendable, Identifiable {
    public var use: PlotUse
    public var fairRent: Double
    public var blocked: String?

    public var id: PlotUse { use }
}

public struct PlotLetRead: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case offered
        case `let`
        case ending(weeksLeft: Int)
    }

    public var use: PlotUse
    public var monthlyRent: Double
    public var state: State
    public var tenantName: String?
}

enum PlotLetting {
    static let useKey = "pu"
    static let termMonths = 1
}

extension GameState {
    func plotUse(of ref: AssetRef) -> PlotUse? {
        holdings.record(ref)?.detail[PlotLetting.useKey].flatMap { PlotUse(rawValue: $0.string) }
    }

    func plotFairRent(_ ref: AssetRef, use: PlotUse) -> Double {
        let share = PropertyTuning.bundled.plot.yearlyRentShare[use.rawValue] ?? 0
        return CentRounding.cents(marketAssetValue(ref) * share / 12)
    }

    func plotOfferListing(_ ref: AssetRef, world: MarketWorld) -> Listing? {
        let today = marketToday
        return world.market.listings.first { $0.kind == .plotForRent && $0.assets.first == ref && $0.isLive(on: today) }
    }

    func isPlotLetOrOffered(_ ref: AssetRef, world: MarketWorld) -> Bool {
        ref.kind == .plot && (lease(on: ref) != nil || plotOfferListing(ref, world: world) != nil)
    }

    func plotLetRefusal(_ ref: AssetRef) -> BuildRefusal? {
        guard let plot = plot(ref) else { return .plotNotOwned }
        if isFrozen(ref) { return .assetFrozen }
        if buildProject(onPlot: plot) != nil { return .plotBusy }
        let world = marketWorld
        if isPlotLetOrOffered(ref, world: world) { return .plotLet }
        if world.market.isListed(ref) { return .plotListedForSale }
        return nil
    }

    func plotSuits(_ ref: AssetRef, use: PlotUse) -> Bool {
        (intendedKind(ofPlot: ref) == .farm) == use.needsFarmLand
    }
}

public extension GameEngine {
    func plotUses(_ plot: AssetRef) -> [PlotUseRead] {
        let refusal = state.plotLetRefusal(plot)
        return PlotUse.allCases.map { use in
            let why = state.plotSuits(plot, use: use) ? refusal : .wrongPlotUse
            return PlotUseRead(use: use, fairRent: state.plot(plot) == nil ? 0 : state.plotFairRent(plot, use: use), blocked: why?.message)
        }
    }

    func plotLetting(_ plot: AssetRef) -> PlotLetRead? {
        guard state.plot(plot) != nil, let use = state.plotUse(of: plot) else { return nil }
        if let lease = state.lease(on: plot) {
            let status: PlotLetRead.State = lease.endsOnDay.map { .ending(weeksLeft: max(0, ($0 - state.marketToday + 6) / 7)) } ?? .let
            let name = state.marketSellerName(lease.tenant, role: .land, catalog: MarketCatalog(state: state, data: data))
            return PlotLetRead(use: use, monthlyRent: lease.monthlyRent, state: status, tenantName: name)
        }
        guard let offer = state.plotOfferListing(plot, world: state.marketWorld) else { return nil }
        return PlotLetRead(use: use, monthlyRent: offer.unitPrice, state: .offered, tenantName: nil)
    }

    @discardableResult
    mutating func letPlot(_ plot: AssetRef, use: PlotUse, monthlyRent: Double) -> Result<Void, BuildRefusal> {
        if let why = state.plotLetRefusal(plot) { return .failure(why) }
        guard state.plotSuits(plot, use: use) else { return .failure(.wrongPlotUse) }
        let fair = state.plotFairRent(plot, use: use)
        guard monthlyRent.isFinite, fair > 0, PriceBand.contains(monthlyRent, reference: fair) else { return .failure(.rentOutsideBand) }
        guard GuestRentRule(fairRent: fair).accepts(monthlyRent) else { return .failure(.rentNobodyPays) }
        var trial = self
        trial.update { s, _, _ in s.setBuildingDetail(plot, PlotLetting.useKey, .string(use.rawValue)) }
        if case .refused = trial.listPlotForRent(plot: plot, monthlyRent: monthlyRent) {
            return .failure(state.securedBalance(on: plot) > 0 ? .plotSecuresLoan : .notAllowedHere)
        }
        self = trial
        return .success(())
    }

    @discardableResult
    mutating func changePlotRent(_ plot: AssetRef, monthlyRent: Double) -> Result<Void, BuildRefusal> {
        guard state.plot(plot) != nil else { return .failure(.plotNotOwned) }
        guard let offer = state.plotOfferListing(plot, world: state.marketWorld) else { return .failure(.plotNotLet) }
        if case .refused = repriceMarketListing(offer.id, unitPrice: monthlyRent) {
            let accepted = state.plotUse(of: plot).flatMap { guestRent(plot: plot, use: $0) }?.accepts(monthlyRent) ?? true
            return .failure(accepted ? .rentOutsideBand : .rentNobodyPays)
        }
        return .success(())
    }

    @discardableResult
    mutating func endPlotLetting(_ plot: AssetRef) -> Result<Void, BuildRefusal> {
        guard state.plot(plot) != nil else { return .failure(.plotNotOwned) }
        if let lease = state.lease(on: plot) {
            guard lease.endsOnDay == nil else { return .failure(.lettingAlreadyEnding) }
            return giveMarketLeaseNotice(leaseID: lease.id).isRefused ? .failure(.notAllowedHere) : .success(())
        }
        guard let offer = state.plotOfferListing(plot, world: state.marketWorld) else { return .failure(.plotNotLet) }
        return withdrawMarketListing(offer.id).isRefused ? .failure(.notAllowedHere) : .success(())
    }
}
