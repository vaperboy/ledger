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
    case construction(plot: Int, kind: BuildingKind, floors: Int, luxury: Int)
    case upgrade(building: Int, work: UpgradeWork, luxury: Int?)
    case premises(company: Int, listing: Int, city: String?)
    case franchise(brand: String, city: String, name: String, listing: Int?, buy: Bool)
    case expansion(company: Int, country: String)
    case founding(FoundingOrder)
    case listing(company: Int, offer: String)

    var choosesPremisesFinancing: Bool {
        switch self {
        case .premises, .founding: return true
        default: return false
        }
    }

    var homeTab: AppTab {
        switch self {
        case .plot, .construction, .upgrade: return .build
        case .premises, .franchise, .expansion, .founding, .listing: return .company
        }
    }
}

enum ContractPayChoice: String, Hashable, Sendable {
    case contract, cash, mortgage
    var financing: ContractFinancing { self == .mortgage ? .bankMortgage : .sellerContract }
}
enum BuildRunner: String, Hashable, Sendable { case contractor, myself }
enum ContractAction: Equatable, Sendable { case sign, buyNow, start }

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

struct ContractPaper: Equatable, Sendable {
    var heading = ""
    var intro = ""
    var rows: [ContractRowLine] = []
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
        return days == 365 ? "1 year" : "\(days) days"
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
    var title = ""
    var subtitle = ""
    var failure: String? = nil
    var priceCaption = ""
    var price = ""
    var size = ""
    var lines: [ContractRowLine] = []
    var runners: [ContractOption] = []
    var runner: BuildRunner = .contractor
    var buildFigures: [ContractRowLine] = []
    var buildNote = ""
    var payTitle = ""
    var pays: [ContractOption] = []
    var pay: ContractPayChoice = .contract
    var payRows: [ContractRowLine] = []
    var payNote = ""
    var action: ContractAction = .sign
    var actionTitle = "Continue to signing"
    var blocked: String? = nil
    var paper = ContractPaper()

    var canContinue: Bool { failure == nil && blocked == nil }

    static func make(_ e: GameEngine, purchase: ContractPurchase, pay: ContractPayChoice, runner: BuildRunner) -> ContractDealSummary {
        switch purchase {
        case .plot(let city, let district, let kind): return plot(e, city: city, district: district, kind: kind, pay: pay, runner: runner)
        case .construction(let plot, let kind, let floors, let luxury): return construction(e, plot: plot, kind: kind, floors: floors, luxury: luxury, runner: runner)
        case .upgrade(let building, let work, let luxury): return upgrade(e, building: building, work: work, luxury: luxury, runner: runner)
        case .premises(let company, let listing, let city): return premises(e, company: company, listing: listing, city: city, pay: pay)
        case .franchise(let brand, let city, _, let listing, let buy): return franchise(e, brand: brand, city: city, listing: buy ? listing : nil, pay: pay)
        case .expansion(let company, let country): return expansion(e, company: company, country: country)
        case .founding(let order): return founding(e, order: order, pay: pay)
        case .listing(let company, let offer): return listed(e, company: company, offer: offer)
        }
    }

    private static func failed(_ title: String, _ why: String) -> ContractDealSummary {
        var s = ContractDealSummary()
        s.title = title
        s.failure = why
        s.blocked = why
        return s
    }

    private static func sellerRows(_ q: ContractQuote, _ cur: Currency) -> [ContractRowLine] {
        var rows: [ContractRowLine] = [
            ContractRowLine("Deposit today (\(share(q)))", cur.amount(q.deposit)),
            ContractRowLine("Then every day", "\(cur.amount(q.minimumDaily)) for \(q.termDays) days"),
            ContractRowLine("Paying over time costs", "\(cur.amount(q.markup)) more", warns: true),
        ]
        for line in q.paidNow { rows.append(ContractRowLine("\(line.label) today", cur.amount(line.amount))) }
        return rows
    }

    private static func share(_ q: ContractQuote) -> String {
        Figures.percent(q.contractPrice > 0 ? q.deposit / q.contractPrice : 0, decimals: 0)
    }

    private static func signRows(_ q: ContractQuote, _ cur: Currency) -> [ContractRowLine] {
        var rows: [ContractRowLine] = [
            ContractRowLine("Contract price", cur.amount(q.contractPrice)),
            ContractRowLine("Deposit today", cur.amount(q.deposit)),
        ]
        for line in q.paidNow { rows.append(ContractRowLine("\(line.label) today", cur.amount(line.amount))) }
        if q.financing == .bankMortgage {
            rows.append(ContractRowLine("Each month", cur.amount(monthly(q))))
            rows.append(ContractRowLine("For", ContractWords.term(days: q.termDays)))
        } else {
            rows.append(ContractRowLine("Each day", cur.amount(q.minimumDaily)))
            rows.append(ContractRowLine("Days", "\(q.termDays)"))
        }
        return rows
    }

    static func monthly(_ q: ContractQuote) -> Double {
        let months: Double = Double(max(q.termDays / 30, 1))
        return (q.contractPrice - q.deposit) / months
    }

    private static func paper(_ heading: String, _ q: ContractQuote, object: String, _ cur: Currency) -> ContractPaper {
        ContractPaper(heading: heading, intro: "Between \(q.sellerName) and your company, for \(object).",
                      rows: signRows(q, cur), button: "Sign and pay \(cur.amount(q.dueAtSigning))")
    }

    private static func costLines(_ q: ContractQuote, _ cur: Currency) -> [ContractRowLine] {
        q.lines.map { (line: ContractCostLine) -> ContractRowLine in ContractRowLine(ContractWords.lineTitle(line), cur.amount(line.amount)) }
    }

    private static func cityName(_ e: GameEngine, _ id: String) -> String {
        e.buildCities().first { $0.id == id }?.name ?? e.data.countries.city(id, preferring: e.state.homeCountryCode)?.city.name ?? id
    }

    private static func plot(_ e: GameEngine, city: String, district: String, kind: BuildingKind, pay: ContractPayChoice, runner: BuildRunner) -> ContractDealSummary {
        let cur: Currency = e.homeCurrency
        let title: String = "Build a \(kind.title.lowercased())"
        let place: String = "\(district) district, \(cityName(e, city))"
        let quote: ContractQuote
        switch e.quotePlotContract(cityID: city, district: district, intendedKind: kind) {
        case .failure(let why): return failed(title, why.message)
        case .success(let q): quote = q
        }
        let offer: PlotOfferRead? = e.plotOffers(cityID: city, kind: kind).first { $0.district == district }
        var s = ContractDealSummary()
        s.title = title
        s.subtitle = place
        s.priceCaption = "Land, cash price"
        s.price = cur.amount(quote.cashPrice)
        s.size = offer.map { ContractWords.size($0.sizeM2) } ?? ""
        s.lines = costLines(quote, cur)
        preview(&s, e, city: city, district: district, kind: kind, runner: runner)
        let cashWhy: BuildRefusal? = e.buyPlotRefusal(cityID: city, district: district, kind: kind)
        s.payTitle = "How you pay for the land"
        s.pays = [
            ContractOption(id: ContractPayChoice.contract.rawValue, title: "Contract",
                           subtitle: "\(cur.amount(quote.contractPrice)) over \(quote.termDays) days", blocked: quote.signBlock?.message),
            ContractOption(id: ContractPayChoice.cash.rawValue, title: "Cash",
                           subtitle: "\(cur.amount(quote.cashPrice)) today", blocked: cashWhy?.message),
        ]
        var chosen: ContractPayChoice = pay == .cash ? .cash : .contract
        if chosen == .contract && quote.signBlock != nil && cashWhy == nil { chosen = .cash }
        s.pay = chosen
        s.paper = paper("Sale of land", quote, object: "a \(s.size) plot in \(place)", cur)
        if chosen == .contract {
            s.payRows = sellerRows(quote, cur)
            s.payNote = "You can build from day one. Miss payments and the plot is frozen until you catch up."
            s.blocked = quote.signBlock?.message
        } else {
            s.payRows = [ContractRowLine("Due today", cur.amount(quote.cashPrice))]
            s.payNote = "The plot is yours outright."
            s.action = .buyNow
            s.actionTitle = "Buy for \(cur.amount(quote.cashPrice))"
            s.blocked = cashWhy?.message
        }
        return s
    }

    private static func preview(_ s: inout ContractDealSummary, _ e: GameEngine, city: String, district: String, kind: BuildingKind, runner: BuildRunner) {
        var trial: GameEngine = e
        trial.update { state, _, _ in Payments.playerReceives(&state, 1e12, label: "Preview") }
        guard case .success(let ref) = trial.buyPlot(cityID: city, district: district, intendedKind: kind) else { return }
        let floors: Int = trial.buildKinds(forPlot: ref).first { $0.kind == kind }?.floorsMin ?? 1
        guard case .success(let contract) = trial.quoteConstructionContract(plot: ref, kind: kind, floors: floors),
              let own = trial.buildQuote(plot: ref, kind: kind, floors: floors, luxury: 1, mode: .selfManaged) else { return }
        s.runner = runner
        s.runners = runnerOptions(contractor: nil, myself: nil)
        s.buildFigures = figures(contract, own: own, runner: runner, e.homeCurrency)
        s.buildNote = runner == .contractor
            ? "Materials, crew and permits are included. The build has its own contract, signed when you start it."
            : "You buy the materials and hire \(own.crewNeeded) builders, paid as the work goes on. You choose when you start the build."
    }

    private static func runnerOptions(contractor: String?, myself: String?) -> [ContractOption] {
        [ContractOption(id: BuildRunner.contractor.rawValue, title: "Contractor", subtitle: "One fixed price", blocked: contractor),
         ContractOption(id: BuildRunner.myself.rawValue, title: "I run it", subtitle: "Cheaper, more work", blocked: myself)]
    }

    private static func figures(_ contract: ContractQuote?, own: BuildQuote?, runner: BuildRunner, _ cur: Currency) -> [ContractRowLine] {
        var out: [ContractRowLine] = []
        if runner == .contractor, let contract {
            out.append(ContractRowLine("Construction", cur.amount(contract.cashPrice)))
            out.append(ContractRowLine("Build time", ContractWords.weeks(days: contract.buildDays ?? 0)))
        } else if let own {
            out.append(ContractRowLine("Construction", cur.amount(own.materialCost + own.crewCost + own.permitFee)))
            out.append(ContractRowLine("Build time", ContractWords.weeks(days: (own.permitWeeks + own.weeks) * 7)))
        }
        if let capacity = contract?.capacity, let unit = contract?.capacityUnit {
            out.append(ContractRowLine("Room for", "\(capacity) \(ContractWords.unit(unit, count: capacity))"))
        }
        return out
    }

    private static func construction(_ e: GameEngine, plot: Int, kind: BuildingKind, floors: Int, luxury: Int, runner: BuildRunner) -> ContractDealSummary {
        let ref = AssetRef(kind: .plot, id: plot)
        let title: String = "Build a \(kind.title.lowercased())"
        let land: BuildPlotRead? = e.buildPlot(plot)
        let place: String = land.map { "\($0.district) district, \($0.cityName)" } ?? ""
        let contract = e.quoteConstructionContract(plot: ref, kind: kind, floors: floors, luxury: luxury)
        let own: BuildQuote? = e.buildQuote(plot: ref, kind: kind, floors: floors, luxury: luxury, mode: .selfManaged)
        let ownWhy: BuildRefusal? = e.startBuildRefusal(plot: ref, kind: kind, floors: floors, luxury: luxury, mode: .selfManaged)
        return works(e, title: title, place: place, object: "building a \(kind.title.lowercased()) in \(place)",
                     contract: contract, own: own, ownWhy: ownWhy, runner: runner)
    }

    private static func upgrade(_ e: GameEngine, building: Int, work: UpgradeWork, luxury: Int?, runner: BuildRunner) -> ContractDealSummary {
        let ref = AssetRef(kind: .building, id: building)
        let held: BuildBuildingRead? = e.buildBuilding(building)
        let noun: String = held?.kind.title.lowercased() ?? "building"
        let place: String = held.map { "\($0.district) district, \($0.cityName)" } ?? ""
        let contract = e.quoteUpgradeContract(building: ref, scope: work.scope, luxury: luxury)
        let own: BuildQuote? = e.upgradeQuote(building: ref, scope: work.scope, luxury: luxury, mode: .selfManaged)
        let ownWhy: BuildRefusal? = e.upgradeRefusal(building: ref, scope: work.scope, luxury: luxury, mode: .selfManaged)
        return works(e, title: "Upgrade the \(noun)", place: place, object: "the upgrade of your \(noun) in \(place)",
                     contract: contract, own: own, ownWhy: ownWhy, runner: runner)
    }

    private static func works(_ e: GameEngine, title: String, place: String, object: String, contract: Result<ContractQuote, ContractRefusal>,
                              own: BuildQuote?, ownWhy: BuildRefusal?, runner: BuildRunner) -> ContractDealSummary {
        let cur: Currency = e.homeCurrency
        var quote: ContractQuote? = nil
        var contractWhy: String? = nil
        switch contract {
        case .success(let q): quote = q; contractWhy = q.signBlock?.message
        case .failure(let why): contractWhy = why.message
        }
        if quote == nil && own == nil { return failed(title, contractWhy ?? ownWhy?.message ?? "This cannot be built here.") }
        var chosen: BuildRunner = runner
        if chosen == .contractor && contractWhy != nil && ownWhy == nil && own != nil { chosen = .myself }
        var s = ContractDealSummary()
        s.title = title
        s.subtitle = place
        s.runner = chosen
        s.runners = runnerOptions(contractor: contractWhy, myself: own == nil ? "This cannot be run by you." : ownWhy?.message)
        s.buildFigures = figures(quote, own: own, runner: chosen, cur)
        if chosen == .contractor, let q = quote {
            s.priceCaption = "Construction, cash price"
            s.price = cur.amount(q.cashPrice)
            s.lines = costLines(q, cur)
            s.buildNote = "Materials, crew and permits are included."
            s.payTitle = "How you pay"
            s.payRows = sellerRows(q, cur)
            s.payNote = "Work starts when you sign. Miss payments and it is frozen until you catch up."
            s.paper = paper("Building work", q, object: object, cur)
            s.blocked = contractWhy
        } else if let own {
            let total: Double = own.materialCost + own.crewCost + own.permitFee
            s.priceCaption = "Construction if you run it"
            s.price = cur.amount(total)
            s.lines = [ContractRowLine("Materials", cur.amount(own.materialCost)), ContractRowLine("Building crew", cur.amount(own.crewCost))]
            if own.permitFee > 0 { s.lines.append(ContractRowLine("Building permit", cur.amount(own.permitFee))) }
            s.buildNote = "You buy the materials and hire \(own.crewNeeded) builders. Missing materials or builders slow the work down."
            s.payTitle = "How you pay"
            s.payRows = [ContractRowLine("Due today", cur.amount(own.upfront))]
            s.payNote = "Materials and crew are paid as the work goes on."
            s.action = .start
            s.actionTitle = "Start \u{00B7} \(cur.amount(own.upfront))"
            s.blocked = ownWhy?.message
        } else {
            return failed(title, contractWhy ?? "This cannot be built here.")
        }
        return s
    }

    static func listing(_ e: GameEngine, company: Int, listing: Int, city: String?) -> CompanySetup.Listing? {
        let all: [CompanySetup.Listing] = city.map { e.locationListings(companyID: company, cityID: $0) } ?? e.premisesListings(companyID: company)
        return all.first { $0.index == listing }
    }

    private static func premises(_ e: GameEngine, company: Int, listing index: Int, city: String?, pay: ContractPayChoice) -> ContractDealSummary {
        let title: String = "Buy the premises"
        guard let place = listing(e, company: company, listing: index, city: city), let co = e.state.company(company) else {
            return failed(title, ContractRefusal.premisesUnavailable.message)
        }
        return choice(e, title: title, place: place, cityID: city ?? co.cityID, pay: pay) { (financing: ContractFinancing) -> Result<ContractQuote, ContractRefusal> in
            e.quotePremisesContract(companyID: company, listing: place, financing: financing, cityID: city)
        }
    }

    private static func founding(_ e: GameEngine, order: FoundingOrder, pay: ContractPayChoice) -> ContractDealSummary {
        let title: String = "Buy the premises"
        guard let place = e.foundingListing(order) else { return failed(title, ContractRefusal.premisesUnavailable.message) }
        var s = choice(e, title: title, place: place, cityID: order.cityID, pay: pay) { (financing: ContractFinancing) -> Result<ContractQuote, ContractRefusal> in
            e.quoteFoundingPremises(order, financing: financing)
        }
        s.payNote = "Signing founds the company and buys the place in one step. Go back and nothing is founded."
        return s
    }

    private static func choice(_ e: GameEngine, title: String, place: CompanySetup.Listing, cityID: String, pay: ContractPayChoice,
                               quote: (ContractFinancing) -> Result<ContractQuote, ContractRefusal>) -> ContractDealSummary {
        let cur: Currency = e.homeCurrency
        let seller: Result<ContractQuote, ContractRefusal> = quote(.sellerContract)
        let bank: Result<ContractQuote, ContractRefusal> = quote(.bankMortgage)
        guard case .success(let first) = seller, case .success(let second) = bank else {
            if case .failure(let why) = seller { return failed(title, why.message) }
            return failed(title, ContractRefusal.premisesUnavailable.message)
        }
        let name: String = place.title.isEmpty ? place.name : place.title
        var s = ContractDealSummary()
        s.title = title
        s.subtitle = "\(name), \(cityName(e, cityID))"
        s.priceCaption = "Cash price"
        s.price = cur.amount(first.cashPrice)
        s.payTitle = "Choose how to pay"
        var sellerCard: [ContractRowLine] = [
            ContractRowLine("Deposit today", cur.amount(first.deposit)),
            ContractRowLine("Then", "\(cur.amount(first.minimumDaily)) a day"),
            ContractRowLine("For", ContractWords.term(days: first.termDays)),
            ContractRowLine("Total", cur.amount(first.contractPrice)),
        ]
        var bankCard: [ContractRowLine] = [
            ContractRowLine("Deposit today", cur.amount(second.deposit)),
            ContractRowLine("Then", "\(cur.amount(monthly(second))) a month"),
            ContractRowLine("For", ContractWords.term(days: second.termDays)),
            ContractRowLine("Total", "about \(cur.amount(second.contractPrice))"),
        ]
        for line in first.paidNow {
            sellerCard.append(ContractRowLine("\(line.label) today", cur.amount(line.amount)))
            bankCard.append(ContractRowLine("\(line.label) today", cur.amount(line.amount)))
        }
        s.pays = [
            ContractOption(id: ContractPayChoice.contract.rawValue, title: "Seller contract", subtitle: "Short and simple",
                           blocked: first.signBlock?.message, rows: sellerCard),
            ContractOption(id: ContractPayChoice.mortgage.rawValue, title: "Bank mortgage", subtitle: "Low payments, more interest",
                           blocked: second.signBlock?.message, rows: bankCard),
        ]
        var chosen: ContractPayChoice = pay == .mortgage ? .mortgage : .contract
        if chosen == .contract && first.signBlock != nil && second.signBlock == nil { chosen = .mortgage }
        s.pay = chosen
        s.payNote = "The mortgage needs the bank to approve you. Both are signed by hand and followed on the same payment screen."
        let picked: ContractQuote = chosen == .mortgage ? second : first
        s.blocked = picked.signBlock?.message
        s.paper = paper(chosen == .mortgage ? "Mortgage agreement" : "Sale of premises", picked, object: "\(name), \(ContractWords.size(place.squareMetres))", cur)
        return s
    }

    private static func simple(_ e: GameEngine, _ q: ContractQuote, title: String, subtitle: String, heading: String, object: String, note: String) -> ContractDealSummary {
        let cur: Currency = e.homeCurrency
        var s = ContractDealSummary()
        s.title = title
        s.subtitle = subtitle
        s.priceCaption = "Cash price"
        s.price = cur.amount(q.cashPrice)
        s.lines = costLines(q, cur)
        s.payTitle = "How you pay"
        s.payRows = sellerRows(q, cur)
        s.payNote = note
        s.blocked = q.signBlock?.message
        s.paper = paper(heading, q, object: object, cur)
        return s
    }

    private static func franchise(_ e: GameEngine, brand: String, city: String, listing: Int?, pay: ContractPayChoice) -> ContractDealSummary {
        let title: String = "Open a franchise"
        switch e.quoteFranchiseContract(brandID: brand, cityID: city) {
        case .failure(let why): return failed(title, why.message)
        case .success(let q):
            let s = simple(e, q, title: title, subtitle: q.title, heading: "Franchise agreement", object: "a \(q.title)",
                           note: "The business opens when you sign. Miss payments and it is frozen until you catch up.")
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
            return failed(base.title, ContractRefusal.premisesUnavailable.message)
        }
        var chosen: ContractPayChoice = pay == .mortgage ? .mortgage : .contract
        if chosen == .contract && first.signBlock != nil && second.signBlock == nil { chosen = .mortgage }
        let picked: ContractQuote = chosen == .mortgage ? second : first
        var s = base
        s.payTitle = "How you pay for the premises"
        s.pays = [
            ContractOption(id: ContractPayChoice.contract.rawValue, title: "Seller contract", subtitle: "\(cur.amount(first.deposit)) today", blocked: first.signBlock?.message),
            ContractOption(id: ContractPayChoice.mortgage.rawValue, title: "Bank mortgage", subtitle: "\(cur.amount(second.deposit)) today", blocked: second.signBlock?.message),
        ]
        s.pay = chosen
        var premisesRows: [ContractRowLine] = [
            ContractRowLine("Premises, cash price", cur.amount(picked.cashPrice)),
            ContractRowLine("Premises deposit today", cur.amount(picked.deposit)),
            ContractRowLine("Premises then", chosen == .mortgage ? "\(cur.amount(monthly(picked))) a month" : "\(cur.amount(picked.minimumDaily)) a day"),
        ]
        for line in picked.paidNow { premisesRows.append(ContractRowLine("\(line.label) today", cur.amount(line.amount))) }
        s.payRows += premisesRows
        s.payNote = "One signature opens the business and buys the place. Go back and nothing happens."
        s.blocked = picked.signBlock?.message
        s.paper.rows += premisesRows
        s.paper.button = "Sign and pay \(cur.amount(fee.dueAtSigning + picked.dueAtSigning))"
        return s
    }

    private static func listed(_ e: GameEngine, company: Int, offer: String) -> ContractDealSummary {
        let title: String = "Buy the premises"
        switch e.quoteListingContract(companyID: company, offerID: offer) {
        case .failure(let why): return failed(title, why.message)
        case .success(let q):
            return simple(e, q, title: title, subtitle: q.title, heading: "Sale of premises", object: q.title,
                          note: "The place is yours to use when you sign. Miss payments and it is frozen until you catch up.")
        }
    }

    private static func expansion(_ e: GameEngine, company: Int, country: String) -> ContractDealSummary {
        let title: String = "Expand abroad"
        switch e.quoteExpansionContract(companyID: company, countryCode: country) {
        case .failure(let why): return failed(title, why.message)
        case .success(let q):
            return simple(e, q, title: title, subtitle: q.title, heading: "Market entry", object: q.title,
                          note: "Registration starts when you sign. Share capital still comes from your own money.")
        }
    }
}

extension ContractPurchase {
    func sign(_ e: inout GameEngine, pay: ContractPayChoice) -> Result<ContractSignOutcome, ContractRefusal> {
        switch self {
        case .plot(let city, let district, let kind):
            return e.signPlotContract(cityID: city, district: district, intendedKind: kind).map { ContractSignOutcome(contractID: $0) }
        case .construction(let plot, let kind, let floors, let luxury):
            return e.signConstructionContract(plot: AssetRef(kind: .plot, id: plot), kind: kind, floors: floors, luxury: luxury).map { ContractSignOutcome(contractID: $0) }
        case .upgrade(let building, let work, let luxury):
            return e.signUpgradeContract(building: AssetRef(kind: .building, id: building), scope: work.scope, luxury: luxury).map { ContractSignOutcome(contractID: $0) }
        case .premises(let company, let index, let city):
            guard let place = ContractDealSummary.listing(e, company: company, listing: index, city: city) else { return .failure(.premisesUnavailable) }
            return e.signPremisesContract(companyID: company, listing: place, financing: pay == .mortgage ? .bankMortgage : .sellerContract, cityID: city)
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
        case .expansion(let company, let country):
            return e.signExpansionContract(companyID: company, countryCode: country).map { ContractSignOutcome(contractID: $0, companyID: company) }
        }
    }
}
