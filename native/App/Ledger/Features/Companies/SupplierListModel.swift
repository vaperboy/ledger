import Foundation
import Countries
import Simulation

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
}

enum SupplierListModel {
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
        case .government: return "Government"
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

    static func rows(offers: [SupplierOffer], current: SupplierContractRow?, cur: Currency) -> [SupplierRowModel] {
        ordered(offers).map { (o: SupplierOffer) -> SupplierRowModel in
            let isCurrent: Bool = current?.sellerID == o.sellerID && current?.sellerID != nil
            return SupplierRowModel(id: o.sellerID, name: o.sellerName, tag: tag(o.source), priceText: priceText(o, cur), stars: stars(quality: o.quality),
                                    isCurrent: isCurrent, noticeWeeksLeft: isCurrent ? current?.noticeWeeksLeft : nil, isFull: o.isFull, source: o.source,
                                    companyID: o.companyID, isService: o.isService)
        }
    }

    static func priceText(_ o: SupplierOffer, _ cur: Currency) -> String {
        SupplierWords.perPack(o.priceAfterGroup, packUnits: o.packUnits, packName: o.packName, cur)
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
        return "\(Int((value * 100).rounded())) percent on time"
    }

    static func clientsText(count: Int, limit: Int?) -> String {
        guard let limit else { return "\(count)" }
        return "\(count) of \(limit)"
    }

    static func missFreeText(_ weeks: Int) -> String { weeks == 1 ? "1 week" : "\(weeks) weeks" }
}
