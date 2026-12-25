import Foundation
import GameCore
import Countries
import Property
import Businesses
import Finance
import Simulation

enum UpgradeWork: Hashable, Sendable {
    case floors(Int)
    case rooms(Int)
    case finish(floors: Int, from: Int)

    var scope: ConstructionScope {
        switch self {
        case .floors(let count): return .addFloors(count: count)
        case .rooms(let count): return .addRooms(count: count)
        case .finish(let floors, let from): return .raiseLuxury(floors: floors, from: from)
        }
    }
}

enum ContractPurchase: Hashable, Sendable {
    case plot(city: String, district: String, kind: BuildingKind)
    case construction(plot: Int, kind: BuildingKind, floors: Int, luxury: Int, atOnce: Bool = false)
    case upgrade(building: Int, work: UpgradeWork, luxury: Int?)
    case premises(company: Int, listing: Int, city: String?, store: StorePlans.Choices? = nil)
    case franchise(brand: String, city: String, name: String, listing: Int?, buy: Bool)
    case expansion(company: Int, country: String)
    case founding(FoundingOrder)
    case listing(company: Int, offer: String)
    case cityPlace(CityPlaceChoice, shared: Bool)
    case home(offer: String)

    var choosesPremisesFinancing: Bool {
        switch self {
        case .premises, .founding: return true
        default: return false
        }
    }

    var homeTab: AppTab {
        switch self {
        case .plot, .construction, .upgrade, .cityPlace: return .build
        case .premises, .franchise, .expansion, .founding, .listing, .home: return .company
        }
    }
}

enum ContractPayChoice: String, Hashable, Sendable {
    case contract, cash, mortgage
    var financing: ContractFinancing { self == .mortgage ? .bankMortgage : .sellerContract }
}
enum ContractAction: Equatable, Sendable { case sign, buyNow }

extension ContractQuote {
    var paidAtOnce: Bool { deposit >= contractPrice }
}

struct ContractRowLine: Equatable, Sendable, Identifiable {
    var label: String
    var value: String
    var warns = false
    var id: String { label }

    init(_ label: String, _ value: String, warns: Bool = false) {
        self.label = label
        self.value = value
        self.warns = warns
    }
}

struct ContractOption: Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    var subtitle: String
    var blocked: String? = nil
    var rows: [ContractRowLine] = []
}

struct ContractClause: Equatable, Sendable, Identifiable {
    var lead: String
    var text: String
    var id: String { lead + text }
}

struct ContractPaper: Equatable, Sendable {
    var heading = ""
    var about = ""
    var seller = ""
    var buyer = ""
    var lines: [ContractRowLine] = []
    var rows: [ContractRowLine] = []
    var clauses: [ContractClause] = []
    var signRows: [ContractRowLine] = []
    var button = ""
}

struct ContractSigning: Equatable, Sendable {
    var ink = SignatureInk()
    private(set) var signed = false

    var canSign: Bool { !signed && ink.isReal }

    mutating func sign<T>(_ action: () -> T?) -> T? {
        guard canSign else { return nil }
        signed = true
        let result: T? = action()
        if result == nil { signed = false }
        return result
    }
}

struct ContractSignOutcome: Equatable, Sendable {
    var contractID: Int
    var companyID: Int? = nil
    var premisesContractID: Int? = nil
}

enum ContractWords {
    static func term(days: Int) -> String {
        if days >= 720 { return "\(days / 360) years" }
        return days == 365 ? "1 year" : "\(Figures.counted(days, "day", "days"))"
    }

    static func weeks(days: Int) -> String {
        let weeks: Int = days / 7
        return weeks == 1 ? "1 week" : "\(weeks) weeks"
    }

    static func unit(_ name: String, count: Int) -> String {
        switch name {
        case "squareMetres": return "m\u{00B2}"
        case "parkingSpaces": return count == 1 ? "parking space" : "parking spaces"
        default: return count == 1 && name.hasSuffix("s") ? String(name.dropLast()) : name
        }
    }

    static func size(_ squareMetres: Double) -> String { "\(Int(saturating: squareMetres.rounded())) m\u{00B2}" }

    static func worksRefusal(_ e: GameEngine, plot: AssetRef, kind: BuildingKind, floors: Int, luxury: Int) -> String? {
        guard let own = e.startBuildRefusal(plot: plot, kind: kind, floors: floors, luxury: luxury, mode: .selfManaged) else { return nil }
        return refusal(own.message, contract: e.quoteConstructionContract(plot: plot, kind: kind, floors: floors, luxury: luxury))
    }

    static func worksRefusal(_ e: GameEngine, building: AssetRef, scope: ConstructionScope, luxury: Int?) -> String? {
        guard let own = e.upgradeRefusal(building: building, scope: scope, luxury: luxury, mode: .selfManaged) else { return nil }
        return refusal(own.message, contract: e.quoteUpgradeContract(building: building, scope: scope, luxury: luxury))
    }

    private static func refusal(_ own: String, contract: Result<ContractQuote, ContractRefusal>) -> String? {
        if case .success(let q) = contract, q.signBlock == nil { return nil }
        return own
    }

    static func lineTitle(_ line: ContractCostLine) -> String {
        switch line.id {
        case "land": return "Plot"
        case "legal": return "Legal and permits"
        default: return line.label
        }
    }
}

struct ContractDealSummary: ScreenSummary {
    var desk = ""
    var title = ""
    var failure: String? = nil
    var lines: [ContractRowLine] = []
    var pays: [ContractOption] = []
    var pay: ContractPayChoice = .contract
    var action: ContractAction = .sign
    var actionTitle = "Go to signing"
    var blocked: String? = nil
    var note = ""
    var paper = ContractPaper()

    var canContinue: Bool { failure == nil && blocked == nil }

    static func make(_ e: GameEngine, purchase: ContractPurchase, pay: ContractPayChoice) -> ContractDealSummary {
        switch purchase {
        case .plot(let city, let district, let kind): return plot(e, city: city, district: district, kind: kind, pay: pay)
        case .construction(let plot, let kind, let floors, let luxury, let atOnce): return construction(e, plot: plot, kind: kind, floors: floors, luxury: luxury, atOnce: atOnce)
        case .upgrade(let building, let work, let luxury): return upgrade(e, building: building, work: work, luxury: luxury)
        case .premises(let company, let listing, let city, let store): return premises(e, company: company, listing: listing, city: city, store: store, pay: pay)
        case .franchise(let brand, let city, _, let listing, let buy): return franchise(e, brand: brand, city: city, listing: buy ? listing : nil, pay: pay)
        case .expansion(let company, let country): return expansion(e, company: company, country: country)
        case .founding(let order): return founding(e, order: order, pay: pay)
        case .listing(let company, let offer): return listed(e, company: company, offer: offer)
        case .cityPlace(let choice, let shared): return cityPlace(e, choice: choice, shared: shared, pay: pay)
        case .home(let offer): return home(e, offerID: offer, pay: pay)
        }
    }

    private static func failed(_ title: String, _ why: String) -> ContractDealSummary {
        var s = ContractDealSummary()
        s.desk = title
        s.title = title
        s.failure = why
        s.blocked = why
        return s
    }

    static func monthly(_ q: ContractQuote) -> Double {
        let months: Double = Double(max(q.termDays / 30, 1))
        return (q.contractPrice - q.deposit) / months
    }

    private static func share(_ part: Double, of whole: Double) -> String {
        Figures.percent(whole > 0 ? part / whole : 0, decimals: 0)
    }

    private static func todayRows(_ q: ContractQuote, _ cur: Currency, prefix: String = "") -> [ContractRowLine] {
        q.paidNow.map { (line: ContractCostLine) -> ContractRowLine in ContractRowLine("\(prefix)\(line.label) today", cur.amount(line.amount)) }
    }

    private static func readRows(_ q: ContractQuote, _ cur: Currency) -> [ContractRowLine] {
        var rows: [ContractRowLine]
        if q.paidAtOnce {
            rows = [ContractRowLine("Price, paid at once", cur.amount(q.cashPrice))]
        } else if q.financing == .bankMortgage {
            rows = [
                ContractRowLine("Price if paid at once", cur.amount(q.cashPrice)),
                ContractRowLine("Bank interest, about", cur.amount(max(q.contractPrice - q.cashPrice, 0)), warns: true),
                ContractRowLine("Total, about", cur.amount(q.contractPrice)),
            ]
        } else {
            rows = [
                ContractRowLine("Price if paid at once", cur.amount(q.cashPrice)),
                ContractRowLine("Paying over time adds \(share(q.markup, of: q.cashPrice))", cur.amount(q.markup), warns: true),
                ContractRowLine("Contract price", cur.amount(q.contractPrice)),
            ]
        }
        return rows + todayRows(q, cur)
    }

    private static func signRows(_ e: GameEngine, _ q: ContractQuote, due: Double) -> [ContractRowLine] {
        let cur: Currency = e.homeCurrency
        let mortgage: Bool = q.financing == .bankMortgage
        if q.paidAtOnce {
            return [ContractRowLine("You pay today", cur.amount(due)), ContractRowLine("Money left after today", cur.amount(Payments.liquid(e.state) - due))]
        }
        return [
            ContractRowLine("You pay today", cur.amount(due)),
            ContractRowLine(mortgage ? "Then each month" : "Then each day", cur.amount(mortgage ? monthly(q) : q.minimumDaily)),
            ContractRowLine("For", ContractWords.term(days: q.termDays)),
            ContractRowLine("Money left after today", cur.amount(Payments.liquid(e.state) - due)),
        ]
    }

    private static func clauses(_ q: ContractQuote, _ cur: Currency, noun: String, use: ContractClause) -> [ContractClause] {
        if q.paidAtOnce { return [ContractClause(lead: "Today", text: "you pay all of it, \(cur.amount(q.deposit)). Nothing is owed after that."), use] }
        let first = ContractClause(lead: "Today", text: "you pay \(share(q.deposit, of: q.contractPrice)), which is \(cur.amount(q.deposit)).")
        if q.financing == .bankMortgage {
            return [first, ContractClause(lead: "Then", text: "about \(cur.amount(monthly(q))) a month to the bank for \(ContractWords.term(days: q.termDays))."), use]
        }
        return [
            first,
            ContractClause(lead: "Then", text: "\(cur.amount(q.minimumDaily)) a day for \(ContractWords.term(days: q.termDays)). You may pay faster."),
            use,
            ContractClause(lead: "If you pay late,", text: "\(Figures.percent(PaymentContractTuning.lateFeeShare, decimals: 0)) a week is added. The \(noun) is frozen until you catch up: you can't build on, rent out or sell it."),
        ]
    }

    private static func paper(_ e: GameEngine, _ q: ContractQuote, heading: String, about: String, noun: String, use: ContractClause) -> ContractPaper {
        let cur: Currency = e.homeCurrency
        var p = ContractPaper()
        p.heading = heading
        p.about = about
        p.seller = q.sellerName
        p.buyer = e.state.player.name
        p.rows = readRows(q, cur)
        p.clauses = clauses(q, cur, noun: noun, use: use)
        p.signRows = signRows(e, q, due: q.dueAtSigning)
        p.button = "Sign and pay \(cur.amount(q.dueAtSigning))"
        return p
    }

    private static func costLines(_ q: ContractQuote, _ cur: Currency) -> [ContractRowLine] {
        zip(q.lines, cur.shownParts(q.lines.map(\.amount), total: q.cashPrice)).map { (line: ContractCostLine, amount: Double) -> ContractRowLine in ContractRowLine(ContractWords.lineTitle(line), cur.amount(amount)) }
    }

    private static func cityName(_ e: GameEngine, _ id: String) -> String {
        e.buildCities().first { $0.id == id }?.name ?? e.data.countries.city(id, preferring: e.state.homeCountryCode)?.city.name ?? id
    }

    private static func plot(_ e: GameEngine, city: String, district: String, kind: BuildingKind, pay: ContractPayChoice) -> ContractDealSummary {
        let cur: Currency = e.homeCurrency
        let desk: String = "Buying land"
        let quote: ContractQuote
        switch e.quotePlotContract(cityID: city, district: district, intendedKind: kind) {
        case .failure(let why): return failed(desk, why.message)
        case .success(let q): quote = q
        }
        let offer: PlotOfferRead? = e.plotOffers(cityID: city, kind: kind).first { $0.district == district }
        let size: String = offer.map { ContractWords.size($0.sizeM2) } ?? ""
        var s = ContractDealSummary()
        s.desk = desk
        s.title = "Build a \(kind.title.lowercased())"
        s.lines = costLines(quote, cur)
        let cashWhy: BuildRefusal? = e.buyPlotRefusal(cityID: city, district: district, kind: kind)
        s.pays = [
            ContractOption(id: ContractPayChoice.contract.rawValue, title: "Over \(ContractWords.term(days: quote.termDays))", subtitle: "", blocked: quote.signBlock?.message),
            ContractOption(id: ContractPayChoice.cash.rawValue, title: "All at once", subtitle: "", blocked: cashWhy?.message),
        ]
        var chosen: ContractPayChoice = pay == .cash ? .cash : .contract
        if chosen == .contract && quote.signBlock != nil && cashWhy == nil { chosen = .cash }
        s.pay = chosen
        s.paper = paper(e, quote, heading: "Contract of sale", about: "Plot in \(district), \(size)", noun: "plot",
                        use: ContractClause(lead: "You may build", text: "from the day you sign."))
        if chosen == .contract {
            s.blocked = quote.signBlock?.message
        } else {
            s.paper.rows = [ContractRowLine("Price", cur.amount(quote.cashPrice))]
            s.paper.clauses = [ContractClause(lead: "Today", text: "you pay \(cur.amount(quote.cashPrice)) and the plot is yours.")]
            s.action = .buyNow
            s.actionTitle = "Buy for \(cur.amount(quote.cashPrice))"
            s.blocked = cashWhy?.message
        }
        return s
    }

    private static func cityPlace(_ e: GameEngine, choice: CityPlaceChoice, shared: Bool, pay: ContractPayChoice) -> ContractDealSummary {
        let cur: Currency = e.homeCurrency
        let desk: String = "Buying from the city"
        let quote: ContractQuote
        switch e.quoteCityPlaceContract(placeID: choice.placeID, cityID: choice.cityID, countryCode: choice.countryCode, price: choice.price) {
        case .failure(let why): return failed(desk, why.message)
        case .success(let q): quote = q
        }
        var s = ContractDealSummary()
        s.desk = desk
        s.title = choice.address
        s.lines = costLines(quote, cur)
        let cashWhy: String? = e.state.cash < quote.cashPrice ? "You do not have enough money for this." : nil
        let contractWhy: String? = shared ? "The online city is paid in one payment." : quote.signBlock?.message
        s.pays = [
            ContractOption(id: ContractPayChoice.contract.rawValue, title: "Over \(ContractWords.term(days: quote.termDays))", subtitle: "", blocked: contractWhy),
            ContractOption(id: ContractPayChoice.cash.rawValue, title: "All at once", subtitle: "", blocked: cashWhy),
        ]
        var chosen: ContractPayChoice = pay == .cash ? .cash : .contract
        if chosen == .contract && contractWhy != nil && (shared || cashWhy == nil) { chosen = .cash }
        s.pay = chosen
        s.paper = paper(e, quote, heading: "Contract of sale", about: choice.address, noun: "place",
                        use: ContractClause(lead: "It is yours to use", text: "from the day you sign."))
        let taxed: CityPlaceRead? = e.cityMap(cityID: choice.cityID, countryCode: choice.countryCode)?.place(choice.placeID)
        let tax: [ContractRowLine] = taxed.flatMap { (read: CityPlaceRead) -> ContractRowLine? in
            read.place.floorM2 == 0 && read.monthlyLandTax > 0 ? ContractRowLine("Land tax a month after that", cur.amount(Double(read.monthlyLandTax))) : nil
        }.map { [$0] } ?? []
        if chosen == .contract {
            s.paper.rows += tax
            s.paper.signRows += tax
            s.blocked = contractWhy
        } else {
            s.paper.rows = [ContractRowLine("Price", cur.amount(quote.cashPrice))] + tax
            s.paper.clauses = [ContractClause(lead: "Today", text: "you pay \(cur.amount(quote.cashPrice)) and the place is yours.")]
            s.action = .buyNow
            s.actionTitle = "Buy for \(cur.amount(quote.cashPrice))"
            s.blocked = cashWhy
        }
        return s
    }

    private static func home(_ e: GameEngine, offerID: String, pay: ContractPayChoice) -> ContractDealSummary {
        let cur: Currency = e.homeCurrency
        let desk: String = "Buying a home"
        guard let offer = e.homeOffer(offerID), let quote = e.quoteHomeContract(offerID: offerID) else { return failed(desk, HomeRefusal.gone.message) }
        var s = ContractDealSummary()
        s.desk = desk
        s.title = offer.title
        s.lines = costLines(quote, cur)
        let cashWhy: String? = e.state.cash < offer.price ? HomeRefusal.notEnoughCash.message : nil
        s.pays = [
            ContractOption(id: ContractPayChoice.contract.rawValue, title: "Over \(ContractWords.term(days: quote.termDays))", subtitle: "", blocked: quote.signBlock?.message),
            ContractOption(id: ContractPayChoice.cash.rawValue, title: "All at once", subtitle: "", blocked: cashWhy),
        ]
        var chosen: ContractPayChoice = pay == .cash ? .cash : .contract
        if chosen == .contract && quote.signBlock != nil && cashWhy == nil { chosen = .cash }
        s.pay = chosen
        s.paper = paper(e, quote, heading: "Contract of sale", about: "\(offer.title), \(offer.district)", noun: "home",
                        use: ContractClause(lead: "It is yours to use", text: "from the day you sign."))
        if chosen == .contract {
            s.blocked = quote.signBlock?.message
        } else {
            s.paper.rows = [ContractRowLine("Price", cur.amount(offer.price))]
            s.paper.clauses = [ContractClause(lead: "Today", text: "you pay \(cur.amount(offer.price)) and the home is yours.")]
            s.action = .buyNow
            s.actionTitle = "Buy for \(cur.amount(offer.price))"
            s.blocked = cashWhy
        }
        return s
    }

    private static func construction(_ e: GameEngine, plot: Int, kind: BuildingKind, floors: Int, luxury: Int, atOnce: Bool) -> ContractDealSummary {
        let land: BuildPlotRead? = e.buildPlot(plot)
        let about: String = "\(kind.title) in \(land?.district ?? ""), \(BuildText.floors(floors))"
        return works(e, desk: "Building work", title: "Build a \(kind.title.lowercased())", about: about, noun: "site",
                     contract: e.quoteConstructionContract(plot: AssetRef(kind: .plot, id: plot), kind: kind, floors: floors, luxury: luxury, atOnce: atOnce))
    }

    private static func upgrade(_ e: GameEngine, building: Int, work: UpgradeWork, luxury: Int?) -> ContractDealSummary {
        let held: BuildBuildingRead? = e.buildBuilding(building)
        let noun: String = held?.kind.title.lowercased() ?? "building"
        let about: String = "\(held?.kind.title ?? "Building") in \(held?.district ?? "")"
        return works(e, desk: "Extending", title: "Upgrade the \(noun)", about: about, noun: "building",
                     contract: e.quoteUpgradeContract(building: AssetRef(kind: .building, id: building), scope: work.scope, luxury: luxury))
    }

    private static func works(_ e: GameEngine, desk: String, title: String, about: String, noun: String,
                              contract: Result<ContractQuote, ContractRefusal>) -> ContractDealSummary {
        let quote: ContractQuote
        switch contract {
        case .failure(let why): return failed(desk, why.message)
        case .success(let q): quote = q
        }
        var s = ContractDealSummary()
        s.desk = desk
        s.title = title
        s.lines = costLines(quote, e.homeCurrency)
        s.paper = paper(e, quote, heading: "Building contract", about: about, noun: noun,
                        use: ContractClause(lead: "Work starts", text: "the day you sign. Materials, crew and permits are included."))
        s.paper.lines = s.lines
        s.blocked = quote.signBlock?.message
        return s
    }

    static func listing(_ e: GameEngine, company: Int, listing: Int, city: String?) -> CompanySetup.Listing? {
        let all: [CompanySetup.Listing] = city.map { e.locationListings(companyID: company, cityID: $0) } ?? e.premisesListings(companyID: company)
        return all.first { $0.index == listing }
    }

    private static var moveIn: ContractClause { ContractClause(lead: "The place is yours", text: "to use from the day you sign.") }

    private static func premises(_ e: GameEngine, company: Int, listing index: Int, city: String?, store: StorePlans.Choices?, pay: ContractPayChoice) -> ContractDealSummary {
        let title: String = "Buy the premises"
        guard let place = listing(e, company: company, listing: index, city: city), let co = e.state.company(company) else {
            return failed(title, ContractRefusal.premisesUnavailable.message)
        }
        return choice(e, title: title, place: place, cityID: city ?? co.cityID, pay: pay) { (financing: ContractFinancing) -> Result<ContractQuote, ContractRefusal> in
            e.quotePremisesContract(companyID: company, listing: place, financing: financing, cityID: city, pace: store?.pace ?? .standard)
        }
    }

    private static func founding(_ e: GameEngine, order: FoundingOrder, pay: ContractPayChoice) -> ContractDealSummary {
        let title: String = "Buy the premises"
        guard let place = e.foundingListing(order) else { return failed(title, ContractRefusal.premisesUnavailable.message) }
        var s = choice(e, title: title, place: place, cityID: order.cityID, pay: pay) { (financing: ContractFinancing) -> Result<ContractQuote, ContractRefusal> in
            e.quoteFoundingPremises(order, financing: financing)
        }
        s.note = "Signing founds the company and buys the place in one step. Go back and nothing is founded."
        return s
    }

    private static func choice(_ e: GameEngine, title: String, place: CompanySetup.Listing, cityID: String, pay: ContractPayChoice,
                               quote: (ContractFinancing) -> Result<ContractQuote, ContractRefusal>) -> ContractDealSummary {
        let seller: Result<ContractQuote, ContractRefusal> = quote(.sellerContract)
        let bank: Result<ContractQuote, ContractRefusal> = quote(.bankMortgage)
        guard case .success(let first) = seller, case .success(let second) = bank else {
            if case .failure(let why) = seller { return failed(title, why.message) }
            return failed(title, ContractRefusal.premisesUnavailable.message)
        }
        let name: String = place.title.isEmpty ? place.name : place.title
        var s = ContractDealSummary()
        s.desk = "Buying premises"
        s.title = title
        s.pays = [
            ContractOption(id: ContractPayChoice.contract.rawValue, title: "Seller contract", subtitle: "", blocked: first.signBlock?.message),
            ContractOption(id: ContractPayChoice.mortgage.rawValue, title: "Bank mortgage", subtitle: "", blocked: second.signBlock?.message),
        ]
        var chosen: ContractPayChoice = pay == .mortgage ? .mortgage : .contract
        if chosen == .contract && first.signBlock != nil && second.signBlock == nil { chosen = .mortgage }
        s.pay = chosen
        s.note = "The mortgage needs the bank to approve you."
        let picked: ContractQuote = chosen == .mortgage ? second : first
        s.blocked = picked.signBlock?.message
        s.paper = paper(e, picked, heading: chosen == .mortgage ? "Mortgage agreement" : "Contract of sale",
                        about: "\(name), \(cityName(e, cityID)), \(ContractWords.size(place.squareMetres))", noun: "premises", use: moveIn)
        return s
    }

    private static func simple(_ e: GameEngine, _ q: ContractQuote, desk: String, title: String, heading: String, noun: String, use: ContractClause) -> ContractDealSummary {
        var s = ContractDealSummary()
        s.desk = desk
        s.title = title
        s.lines = costLines(q, e.homeCurrency)
        s.blocked = q.signBlock?.message
        s.paper = paper(e, q, heading: heading, about: q.title, noun: noun, use: use)
        s.paper.lines = s.lines
        return s
    }

    private static func franchise(_ e: GameEngine, brand: String, city: String, listing: Int?, pay: ContractPayChoice) -> ContractDealSummary {
        let desk: String = "Franchise"
        switch e.quoteFranchiseContract(brandID: brand, cityID: city) {
        case .failure(let why): return failed(desk, why.message)
        case .success(let q):
            let s = simple(e, q, desk: desk, title: "Open a franchise", heading: "Franchise agreement", noun: "business",
                           use: ContractClause(lead: "The business opens", text: "the day you sign."))
            guard let listing else { return s }
            return buying(s, e, brand: brand, city: city, listing: listing, fee: q, pay: pay)
        }
    }

    private static func buying(_ base: ContractDealSummary, _ e: GameEngine, brand: String, city: String, listing: Int, fee: ContractQuote,
                               pay: ContractPayChoice) -> ContractDealSummary {
        let cur: Currency = e.homeCurrency
        let seller = e.quoteFranchisePremises(brandID: brand, cityID: city, listingIndex: listing, financing: .sellerContract)
        let bank = e.quoteFranchisePremises(brandID: brand, cityID: city, listingIndex: listing, financing: .bankMortgage)
        guard case .success(let first) = seller, case .success(let second) = bank else {
            return failed(base.desk, ContractRefusal.premisesUnavailable.message)
        }
        var chosen: ContractPayChoice = pay == .mortgage ? .mortgage : .contract
        if chosen == .contract && first.signBlock != nil && second.signBlock == nil { chosen = .mortgage }
        let picked: ContractQuote = chosen == .mortgage ? second : first
        var s = base
        s.pays = [
            ContractOption(id: ContractPayChoice.contract.rawValue, title: "Seller contract", subtitle: "", blocked: first.signBlock?.message),
            ContractOption(id: ContractPayChoice.mortgage.rawValue, title: "Bank mortgage", subtitle: "", blocked: second.signBlock?.message),
        ]
        s.pay = chosen
        var premisesRows: [ContractRowLine] = [
            ContractRowLine("Premises, cash price", cur.amount(picked.cashPrice)),
            ContractRowLine("Premises deposit today", cur.amount(picked.deposit)),
            ContractRowLine("Premises then", chosen == .mortgage ? "\(cur.amount(monthly(picked))) a month" : "\(cur.amount(picked.minimumDaily)) a day"),
        ]
        premisesRows += todayRows(picked, cur, prefix: "Premises ")
        s.note = "One signature opens the business and buys the place. Go back and nothing happens."
        s.blocked = picked.signBlock?.message ?? fee.signBlock?.message
        let due: Double = fee.dueAtSigning + picked.dueAtSigning
        s.paper.rows += premisesRows
        s.paper.signRows = signRows(e, fee, due: due)
        s.paper.button = "Sign and pay \(cur.amount(due))"
        return s
    }

    private static func listed(_ e: GameEngine, company: Int, offer: String) -> ContractDealSummary {
        let desk: String = "Buying premises"
        switch e.quoteListingContract(companyID: company, offerID: offer) {
        case .failure(let why): return failed(desk, why.message)
        case .success(let q):
            return simple(e, q, desk: desk, title: "Buy the premises", heading: "Contract of sale", noun: "premises", use: moveIn)
        }
    }

    private static func expansion(_ e: GameEngine, company: Int, country: String) -> ContractDealSummary {
        let desk: String = "Going abroad"
        switch e.quoteExpansionContract(companyID: company, countryCode: country) {
        case .failure(let why): return failed(desk, why.message)
        case .success(let q):
            return simple(e, q, desk: desk, title: "Expand abroad", heading: "Market entry", noun: "business",
                          use: ContractClause(lead: "Registration starts", text: "the day you sign. Share capital still comes from your own money."))
        }
    }
}

extension ContractPurchase {
    struct Founded: Equatable {
        var tradeID: String
        var cityID: String
    }

    func founded(_ e: GameEngine) -> Founded? {
        switch self {
        case .founding(let order): return Founded(tradeID: order.tradeID, cityID: order.cityID)
        case .franchise(let brand, let city, _, _, _): return e.franchiseBrand(brand).map { Founded(tradeID: $0.tradeID, cityID: city) }
        default: return nil
        }
    }

    func sign(_ e: inout GameEngine, pay: ContractPayChoice) -> Result<ContractSignOutcome, ContractRefusal> {
        switch self {
        case .cityPlace(let choice, _):
            return e.signCityPlaceContract(placeID: choice.placeID, cityID: choice.cityID, countryCode: choice.countryCode, price: choice.price).map { ContractSignOutcome(contractID: $0) }
        case .plot(let city, let district, let kind):
            return e.signPlotContract(cityID: city, district: district, intendedKind: kind).map { ContractSignOutcome(contractID: $0) }
        case .construction(let plot, let kind, let floors, let luxury, let atOnce):
            return e.signConstructionContract(plot: AssetRef(kind: .plot, id: plot), kind: kind, floors: floors, luxury: luxury, atOnce: atOnce).map { ContractSignOutcome(contractID: $0) }
        case .upgrade(let building, let work, let luxury):
            return e.signUpgradeContract(building: AssetRef(kind: .building, id: building), scope: work.scope, luxury: luxury).map { ContractSignOutcome(contractID: $0) }
        case .premises(let company, let index, let city, let store):
            guard let place = ContractDealSummary.listing(e, company: company, listing: index, city: city) else { return .failure(.premisesUnavailable) }
            return e.signPremisesContract(companyID: company, listing: place, financing: pay == .mortgage ? .bankMortgage : .sellerContract, cityID: city, choices: store)
                .map { ContractSignOutcome(contractID: $0, companyID: company) }
        case .franchise(let brand, let city, let name, let listing, let buy):
            let pick: NewCompanyPlan.Pick? = listing.map { NewCompanyPlan.Pick(listingIndex: $0, buy: buy, financing: buy ? pay.financing : nil) }
            let before: Set<Int> = Set(e.contractStatuses.map(\.id))
            switch e.signFranchiseContract(brandID: brand, cityID: city, name: name, pick: pick) {
            case .failure(let why): return .failure(why)
            case .success(let out):
                let new: [ContractStatus] = e.contractStatuses.filter { !before.contains($0.id) }
                let signed: Int = new.first { $0.subject == .franchiseSite }?.id ?? 0
                return .success(ContractSignOutcome(contractID: signed, companyID: out.companyID, premisesContractID: new.first { $0.subject == .premises }?.id))
            }
        case .founding(let order):
            return e.signFoundingPremises(order, financing: pay.financing).map { ContractSignOutcome(contractID: $0.contractID, companyID: $0.outcome.companyID) }
        case .listing(let company, let offer):
            return e.signListingContract(companyID: company, offerID: offer).map { ContractSignOutcome(contractID: $0, companyID: company) }
        case .home(let offer):
            let before: Set<Int> = Set(e.contractStatuses.map(\.id))
            switch e.signHomeContract(offerID: offer) {
            case .failure(let why): return .failure(.refused(why.message))
            case .success: return .success(ContractSignOutcome(contractID: e.contractStatuses.first { !before.contains($0.id) }?.id ?? 0))
            }
        case .expansion(let company, let country):
            return e.signExpansionContract(companyID: company, countryCode: country).map { ContractSignOutcome(contractID: $0, companyID: company) }
        }
    }
}
