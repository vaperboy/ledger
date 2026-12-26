import Foundation
import GameCore
import Countries
import Finance
import Businesses

public extension GameEngine {
    func salesItems(companyID: Int) -> [SalesItem] { SalesItems.listed(state, companyID: companyID, data: data) }

    func topSellers(companyID: Int, limit: Int = 3) -> [SalesItem] { SalesItems.topSellers(state, companyID: companyID, limit: limit, data: data) }

    func itemPriceRange(companyID: Int) -> ClosedRange<Double> {
        state.company(companyID).flatMap { data.catalog[$0.type] }.map { SalesItems.range(for: $0) } ?? SalesItems.priceRange
    }

    func itemForecast(companyID: Int, itemID: String, price: Double, discountPercent: Double) -> ItemForecast {
        SalesItems.forecast(state, companyID: companyID, itemID: itemID, price: price, discountPercent: discountPercent, data: data)
    }

    @discardableResult
    mutating func setItemPrice(companyID: Int, itemID: String, price: Double) -> SettingResult {
        let data = self.data
        defer { markOwnerAction(companyID) }
        let result = applySetting(refuse: { s in
            if let why = SalesItems.refusal(s, companyID: companyID, itemID: itemID, data: data) { return why }
            guard price.isFinite else { return "Enter a price." }
            let r = SalesItems.rows(s, companyID: companyID, data: data).first { $0.id == itemID }
            guard let m = r?.marketPrice, m > 0 else { return "That price is too far from the market price." }
            guard price >= m * SalesItems.priceFloor else { return "That price is too far below the market price." }
            let ceiling = s.company(companyID).flatMap { data.catalog[$0.type] }.map { SalesItems.ceiling(for: $0) } ?? SalesItems.priceCeiling
            guard price <= m * ceiling else { return "Customers will not pay that: the most this sells for is about \(Figures.percent(ceiling, decimals: 0)) of the market price." }
            return nil
        }, probe: { $0.companySnapshot(companyID) }) { s, d, _ in
            SalesItems.setPrice(&s, companyID: companyID, itemID: itemID, price: price, data: d)
            if let i = s.companyIndex(companyID) { s.companies[i].set("chose", 1) }
            if let co = s.company(companyID), !SalesItems.helper(s, co).isOwner { SalesItems.setPricesTakenBack(&s, companyID: companyID, true) }
        }
        if !result.isRefused { tutorialAdvance(from: .setPrice) }
        if result.didChange { notePayoff(.price, companyID: companyID) }
        return result
    }

    func itemSource(companyID: Int, itemID: String) -> ItemSource? {
        guard var source = LocalGoods.source(state, companyID: companyID, itemID: itemID, data: data) else { return nil }
        source.usualIsImport = SupplierBook.contracts(state, companyID: companyID).filter { source.goods.contains($0.good) }
            .allSatisfy { $0.sellerID.map(state.supplierIsFiller) == true }
        return source
    }

    @discardableResult
    mutating func setItemLocal(companyID: Int, itemID: String, local: Bool) -> SettingResult {
        let data = self.data
        return applySetting(refuse: { s in
            if let why = SalesItems.refusal(s, companyID: companyID, itemID: itemID, data: data) { return why }
            return LocalGoods.source(s, companyID: companyID, itemID: itemID, data: data) == nil ? "Nothing in this item can be bought nearby." : nil
        }, probe: { $0.companySnapshot(companyID) }) { s, d, _ in
            LocalGoods.setLocal(&s, companyID: companyID, itemID: itemID, local, data: d)
        }
    }

    @discardableResult
    mutating func setItemDiscount(companyID: Int, itemID: String, percent: Double, weeks: Int) -> SettingResult {
        let data = self.data
        let result = applySetting(refuse: { s in
            if let why = SalesItems.refusal(s, companyID: companyID, itemID: itemID, data: data) { return why }
            guard percent.isFinite, percent >= 0 else { return "A discount cannot be negative." }
            if percent > 0 {
                let deepest = Double(PriceMoves.maxDiscount(s.company(companyID)?.type ?? ""))
                guard deepest > 0 else { return "This trade does not discount." }
                guard percent <= deepest else { return "This trade does not discount deeper than \(Figures.percentPoints(deepest, decimals: 0))." }
                guard (1...26).contains(weeks) else { return "A discount runs 1 to 26 weeks." }
            }
            return nil
        }, probe: { $0.companySnapshot(companyID) }) { s, d, _ in
            SalesItems.setDiscount(&s, companyID: companyID, itemID: itemID, percent: percent, weeks: weeks, data: d)
            if percent > 0, let i = s.companyIndex(companyID) { s.companies[i].set("chose", 1) }
        }
        if result.didChange { notePayoff(.price, companyID: companyID) }
        return result
    }

    @discardableResult
    mutating func addSalesItem(companyID: Int, name: String, isService: Bool) -> SettingResult {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let data = self.data
        let result = applySetting(refuse: { s in
            if let why = SalesItems.refusal(s, companyID: companyID, itemID: nil, data: data) { return why }
            guard !clean.isEmpty, clean.count <= 40 else { return "Give it a name of up to 40 letters." }
            guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return nil }
            let hidden = SalesItems.hiddenIDs(co)
            let list = SalesItems.items(co, bd).filter { !hidden.contains($0.id) }
            if list.count >= SalesItems.maxItems { return "That is as many items as one company can sell." }
            if list.contains(where: { $0.name.lowercased() == clean.lowercased() }) { return "There is already an item with that name." }
            return ProductNeeds.refusal(s, companyID: companyID, itemName: clean, isCore: false, data: data)
        }, probe: { $0.companySnapshot(companyID) }) { s, d, _ in
            SalesItems.add(&s, companyID: companyID, name: clean, isService: isService, data: d)
        }
        if result.didChange { notePayoff(.item, companyID: companyID) }
        return result
    }

    @discardableResult
    mutating func removeSalesItem(companyID: Int, itemID: String) -> SettingResult {
        let data = self.data
        return applySetting(refuse: { s in
            if let why = SalesItems.refusal(s, companyID: companyID, itemID: itemID, data: data) { return why }
            guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return nil }
            let hidden = SalesItems.hiddenIDs(co)
            if !SalesItems.isBare(co), SalesItems.items(co, bd).filter({ !hidden.contains($0.id) }).count <= 1 { return "Keep at least one item on sale." }
            return nil
        }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in
            SalesItems.remove(&s, companyID: companyID, itemID: itemID)
        }
    }

    func newItemOptions(companyID: Int, isService: Bool) -> NewItemOptionList {
        NewItemOptions.list(state, companyID: companyID, isService: isService, data: data)
    }

    func salesItemChoices(companyID: Int) -> [SalesItemChoice] {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return [] }
        return SalesItems.choices(co, bd).map { c in
            var c = c
            if !c.isOffered { c.reason = ProductNeeds.refusal(state, companyID: companyID, itemName: c.name, isCore: SalesItems.coreID(co) == c.id, data: data) }
            return c
        }
    }

    @discardableResult
    mutating func setItemOffered(companyID: Int, itemID: String, on: Bool) -> SettingResult {
        let data = self.data
        let result: SettingResult = applySetting(refuse: { s in
            guard let co = s.company(companyID), let bd = data.catalog[co.type], co.status.isLive else { return "That company no longer exists." }
            let choices = SalesItems.choices(co, bd)
            guard let choice = choices.first(where: { $0.id == itemID }) else { return "That item no longer exists." }
            if !on, !SalesItems.isBare(co), !choices.contains(where: { $0.id != itemID && $0.isOffered }) { return "Keep at least one item on sale." }
            if on, !choice.isOffered { return ProductNeeds.refusal(s, companyID: companyID, itemName: choice.name, isCore: SalesItems.coreID(co) == itemID, data: data) }
            return nil
        }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in
            SalesItems.setOffered(&s, companyID: companyID, itemID: itemID, on: on)
        }
        if on && !result.isRefused { settleTutorial() }
        return result
    }

    func priceHelper(companyID: Int) -> SalesItems.PriceSetter? {
        guard let co = state.company(companyID) else { return nil }
        let h = SalesItems.helper(state, co)
        return h.isOwner ? nil : h
    }

    @discardableResult
    mutating func takePricesBack(companyID: Int) -> SettingResult {
        applySetting(refuse: { s in
            guard let co = s.company(companyID) else { return "That company no longer exists." }
            if SalesItems.helper(s, co).isOwner { return "You already set the prices." }
            return SalesItems.pricesTakenBack(co) ? "You already set the prices." : nil
        }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in
            SalesItems.setPricesTakenBack(&s, companyID: companyID, true)
        }
    }

    @discardableResult
    mutating func handPricesBack(companyID: Int) -> SettingResult {
        applySetting(refuse: { s in
            guard let co = s.company(companyID) else { return "That company no longer exists." }
            return SalesItems.pricesTakenBack(co) ? nil : "Prices are already set for you."
        }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in
            SalesItems.setPricesTakenBack(&s, companyID: companyID, false)
        }
    }

    func hasMarketAdvisor(companyID: Int) -> Bool { state.company(companyID).map { NewItemOptions.hasAdvisor(state, $0) } ?? false }

    @discardableResult
    mutating func addNewItem(companyID: Int, optionID: String) -> SettingResult {
        let svc = optionID.hasPrefix("svc:")
        guard let o = NewItemOptions.list(state, companyID: companyID, isService: svc, data: data).options.first(where: { $0.id == optionID }) else {
            return .refused("That choice is no longer on offer.")
        }
        return addSalesItem(companyID: companyID, name: o.name, isService: o.isService)
    }
}
