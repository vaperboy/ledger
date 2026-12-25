import Foundation
import Countries
import Simulation

enum SupplierSort: Hashable, CaseIterable {
    case reliability, price, closest

    var title: String {
        switch self {
        case .reliability: return "Most reliable"
        case .price: return "Cheapest"
        case .closest: return "Closest"
        }
    }

    static func offered(isService: Bool) -> [SupplierSort] {
        isService ? allCases.filter { $0 != .closest } : allCases
    }
}

struct SupplierRowModel: Equatable, Identifiable {
    var id: String
    var name: String
    var tag: String?
    var priceText: String
    var stars: Double
    var isCurrent: Bool
    var noticeWeeksLeft: Int?
    var isFull: Bool
    var source: SupplierSourceKind
    var companyID: Int?
    var isService: Bool
    var reliability: Double?
    var deliveryDays: Int
    var comparison: String?
    var place: String? = nil
    var character: String? = nil
    var metres: Int? = nil
}

enum SupplierListModel {
    static func missingFirst(_ rows: [SupplierGoodRow]) -> [SupplierGoodRow] {
        rows.sorted { (a: SupplierGoodRow, b: SupplierGoodRow) -> Bool in
            (a.isCovered ? 1 : 0, a.daysOfStock, a.name) < (b.isCovered ? 1 : 0, b.daysOfStock, b.name)
        }
    }

    static func headline(_ missing: [String]) -> String {
        switch missing.count {
        case 0: return "Every need has a supplier."
        case 1: return "\(missing[0]) needs a supplier"
        default: return "\(missing.count) needs have no supplier"
        }
    }

    static func bar(_ row: SupplierGoodRow) -> Double {
        if row.isService { return row.contracts.first?.coverage ?? 0 }
        return min(1, max(0, Double(row.daysOfStock) / 7))
    }

    static func needLine(_ row: SupplierGoodRow) -> String {
        let stock: String? = row.isService ? nil : row.daysOfStock == 1 ? "Lasts 1 day" : "Lasts \(row.daysOfStock) days"
        var seller: String? = nil
        if let c = row.contracts.first {
            seller = c.isOwn ? "Your own production" : c.sellerName
            if let weeks = c.noticeWeeksLeft { seller = noticeLine(weeks: weeks) }
            else if c.coverage < 1 { seller = (seller ?? "") + ", covers \(Figures.percent(c.coverage, decimals: 0))" }
        }
        return [seller, stock].compactMap { $0 }.joined(separator: " \u{00B7} ")
    }

    static func contractLine(_ c: SupplierContractRow, weekly: String) -> String {
        if c.isOwn { return "Your own production supplies this" }
        if c.isService { return "\(c.sellerName) helps about \(c.amountText) a week, about \(weekly) a week, paid as you use it" }
        return "\(c.sellerName) supplies \(c.amountText) a week, \(weekly) a week, paid when ordered"
    }

    static func cheaperLine(_ seller: String, amount: String) -> String {
        "\(seller) would cost \(amount) less a week than the supplier you use."
    }

    static func perUnit(_ unit: String) -> String {
        switch unit {
        case "", "pcs": return "each"
        case "units": return "a unit"
        case "h": return "an hour"
        default: return "a " + unit
        }
    }

    static func buyLabel(_ good: String, isFull: Bool) -> String {
        isFull ? "Full" : "Buy " + good.lowercased() + " here"
    }

    static func shownUnits(weekly: Int, pack: Int) -> Int {
        weekly < pack ? 1 : max(1, pack)
    }

    static func amountWords(_ units: Int, unit: String) -> String {
        switch unit {
        case "": return "\(units)"
        case "pcs": return units == 1 ? "1 piece" : "\(units) pieces"
        case "h": return units == 1 ? "1 hour" : "\(units) hours"
        case "units": return units == 1 ? "1 unit" : "\(units) units"
        default: return "\(units) \(unit)"
        }
    }

    static func usualLine(shownUnits: Int, unit: String) -> String {
        "Usual price now for " + amountWords(shownUnits, unit: unit)
    }

    static func perShown(shownUnits: Int, unit: String) -> String {
        shownUnits == 1 ? perUnit(unit) : "per " + amountWords(shownUnits, unit: unit)
    }

    static func detail(_ m: SupplierRowModel, sort: SupplierSort) -> String {
        if sort == .reliability || m.isService { return reliabilityText(m.reliability) }
        return m.place ?? reliabilityText(m.reliability)
    }

    static func weeklyLine(_ c: SupplierContractRow, unit: String, cur: Currency) -> String {
        let amount: String = amountWords(c.unitsPerWeek, unit: unit) + " a week"
        if c.isOwn { return amount + " from your own production, at cost" }
        return amount + ", about " + SupplierWords.money(c.priceAfterGroup * Double(c.unitsPerWeek), cur)
    }

    static func coverageLine(_ coverage: Double) -> String? {
        coverage >= 1 ? nil : "Covers \(Figures.percent(coverage, decimals: 0)) of the weekly need"
    }

    static func groupLine(_ rate: Double) -> String? {
        rate > 0 ? "\(Figures.percent(rate, decimals: 0)) off for buying together" : nil
    }

    static func qualityLine(_ read: LocalImportRead?, sellerID: String?) -> String? {
        guard let read, read.qualityLoss > 0, let sellerID, sellerID == read.importSellerID else { return nil }
        let points: Int = max(1, Int(read.qualityLoss.rounded()))
        return "Imports lower your quality by \(points) \(points == 1 ? "point" : "points")"
    }

    static func cheaper(than current: SupplierContractRow, in offers: [SupplierOffer]) -> SupplierOffer? {
        guard !current.isOwn, current.noticeWeeksLeft == nil else { return nil }
        let paid: Double = offers.first { $0.sellerID == current.sellerID }?.priceAfterGroup ?? current.priceAfterGroup
        return offers.filter { !$0.isFull && $0.listedPrice > 0 && $0.sellerID != current.sellerID && $0.priceAfterGroup < paid - 0.005 }
            .min { $0.priceAfterGroup < $1.priceAfterGroup }
    }

    static func otherName(_ offer: SupplierOffer, current: String, town: String?) -> String {
        if offer.sellerName != current { return offer.sellerName }
        if offer.isService { return "Another supplier" }
        return town.map { "The one in " + $0 } ?? "Another supplier"
    }

    static func comparison(_ price: Double, average: Double?) -> String? {
        guard let average, average > 0 else { return nil }
        let percent: Int = Int(((price / average - 1) * 100).rounded())
        if percent == 0 { return "Average price" }
        let size: String = Figures.percentPoints(Double(abs(percent)), decimals: 0)
        return size + (percent < 0 ? " below average" : " above average")
    }

    static func sorted(_ rows: [SupplierRowModel], by sort: SupplierSort, offers: [SupplierOffer]) -> [SupplierRowModel] {
        let price: [String: Double] = Dictionary(offers.map { ($0.sellerID, $0.priceAfterGroup) }, uniquingKeysWith: { a, _ in a })
        return rows.enumerated().sorted { (a: (offset: Int, element: SupplierRowModel), b: (offset: Int, element: SupplierRowModel)) -> Bool in
            let x: SupplierRowModel = a.element
            let y: SupplierRowModel = b.element
            if x.isFull != y.isFull { return y.isFull }
            switch sort {
            case .reliability:
                let p: Double = x.reliability ?? -1
                let q: Double = y.reliability ?? -1
                if p != q { return p > q }
            case .price:
                let p: Double = price[x.id] ?? 0
                let q: Double = price[y.id] ?? 0
                if p != q { return p < q }
            case .closest:
                let p: Int = x.metres ?? Int.max
                let q: Int = y.metres ?? Int.max
                if p != q { return p < q }
                if x.deliveryDays != y.deliveryDays { return x.deliveryDays < y.deliveryDays }
            }
            return a.offset < b.offset
        }.map { (p: (offset: Int, element: SupplierRowModel)) -> SupplierRowModel in p.element }
    }

    static func rank(_ source: SupplierSourceKind) -> Int {
        switch source {
        case .ownCompany: return 0
        case .otherPlayer: return 1
        case .government: return 2
        }
    }

    static func tag(_ source: SupplierSourceKind) -> String? {
        switch source {
        case .ownCompany: return "Your company"
        case .otherPlayer: return nil
        case .government: return nil
        }
    }

    static func stars(quality: Double) -> Double { min(5, max(0, quality * 5)) }

    static func ordered(_ offers: [SupplierOffer]) -> [SupplierOffer] {
        offers.enumerated().sorted { (a: (offset: Int, element: SupplierOffer), b: (offset: Int, element: SupplierOffer)) -> Bool in
            let ra: Int = rank(a.element.source)
            let rb: Int = rank(b.element.source)
            return ra != rb ? ra < rb : a.offset < b.offset
        }.map { (p: (offset: Int, element: SupplierOffer)) -> SupplierOffer in p.element }
    }

    static func rows(offers: [SupplierOffer], current: SupplierContractRow?, cur: Currency, places: [String: String] = [:], metres: [String: Int] = [:]) -> [SupplierRowModel] {
        let average: Double? = GameEngine.averageSupplierPrice(offers)
        return ordered(offers).map { (o: SupplierOffer) -> SupplierRowModel in
            let isCurrent: Bool = current?.sellerID == o.sellerID && current?.sellerID != nil
            return SupplierRowModel(id: o.sellerID, name: o.sellerName, tag: tag(o.source), priceText: rowPrice(o, cur), stars: stars(quality: o.quality),
                                    isCurrent: isCurrent, noticeWeeksLeft: isCurrent ? current?.noticeWeeksLeft : nil, isFull: o.isFull, source: o.source,
                                    companyID: o.companyID, isService: o.isService, reliability: o.reliability, deliveryDays: o.deliveryDays,
                                    comparison: comparison(o.priceAfterGroup, average: average), place: places[o.sellerID],
                                    character: o.character.isEmpty ? nil : o.character, metres: metres[o.sellerID])
        }
    }

    static func priceText(_ o: SupplierOffer, _ cur: Currency) -> String {
        SupplierWords.perPack(o.priceAfterGroup, weeklyOrder: o.weeklyOrder, packUnits: o.packUnits, packName: o.packName, cur)
    }

    static func rowPrice(_ o: SupplierOffer, _ cur: Currency) -> String {
        SupplierWords.money(o.priceAfterGroup * Double(shownUnits(weekly: o.weeklyOrder, pack: o.packUnits)), cur)
    }

    static func noticeLine(weeks: Int) -> String {
        weeks <= 0 ? "Contract ends this week" : weeks == 1 ? "Contract ends in 1 week" : "Contract ends in \(weeks) weeks"
    }

    static func currentLabel(onNotice: Bool) -> String { onNotice ? "Ending" : "Current supplier" }

    static func signLabel(isCurrent: Bool, isFull: Bool) -> String {
        isCurrent ? "Current supplier" : isFull ? "Full" : "Sign contract"
    }

    static func ageText(establishedWeek: Int?, week: Int) -> String {
        guard let establishedWeek else { return "" }
        let weeks: Int = max(0, week - establishedWeek)
        let years: Int = weeks / 52
        if years >= 1 { return years == 1 ? "1 year old" : "\(years) years old" }
        let months: Int = weeks / 4
        return months <= 1 ? "Under a month old" : "\(months) months old"
    }

    static func reliabilityText(_ value: Double?) -> String {
        guard let value else { return "No deliveries yet" }
        return "\(Figures.percent(value, decimals: 0)) on time"
    }

    static func clientsText(count: Int, limit: Int?) -> String {
        guard let limit else { return "\(count)" }
        return "\(count) of \(limit)"
    }

    static func missFreeText(_ weeks: Int) -> String { weeks == 1 ? "1 week" : "\(weeks) weeks" }
}
