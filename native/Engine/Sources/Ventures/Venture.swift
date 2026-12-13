import GameCore

public struct Venture: Equatable, Codable, Sendable {
    public static let parValue = 1.0

    public var id: VentureID
    public var name: String
    public var homeCountry: String
    public var cash: Double
    public var debts: Double
    public var capTable: VentureCapTable
    public var foundedWeek: Int
    public var status: VentureStatus
    public var holdings: [VentureAsset]
    public var listedOnExchange: Bool
    public var director: OwnerRef?
    public var lossCarriedForward: Double
    public var proposals: [VentureProposal]
    public var nextProposalID: Int
    public var company: VentureCompanyStake?
    public var backerPayout: VentureBackerPayout?

    public init(id: VentureID, name: String, homeCountry: String, cash: Double, debts: Double = 0, capTable: VentureCapTable, foundedWeek: Int, status: VentureStatus = .active, holdings: [VentureAsset] = [], listedOnExchange: Bool = false, director: OwnerRef? = nil, lossCarriedForward: Double = 0, proposals: [VentureProposal] = [], nextProposalID: Int = 1, company: VentureCompanyStake? = nil, backerPayout: VentureBackerPayout? = nil) {
        self.id = id
        self.name = name
        self.homeCountry = homeCountry
        self.cash = cash
        self.debts = debts
        self.capTable = capTable
        self.foundedWeek = foundedWeek
        self.status = status
        self.holdings = holdings
        self.listedOnExchange = listedOnExchange
        self.director = director
        self.lossCarriedForward = lossCarriedForward
        self.proposals = proposals
        self.nextProposalID = nextProposalID
        self.company = company
        self.backerPayout = backerPayout
    }

    public var owner: OwnerRef { .venture(id.rawValue) }

    public var bookValue: Double {
        cash + holdings.reduce(0) { $0 + $1.bookValue } + (company?.bookValue ?? 0) - debts
    }

    public var bookValuePerShare: Double {
        let total = capTable.totalShares
        return total > 0 ? bookValue / Double(total) : 0
    }

    public var priceAnchor: Double {
        bookValuePerShare > 0 ? bookValuePerShare : Venture.parValue
    }

    public var board: OwnerRef? {
        if let director, capTable.shares(of: director) > 0 { return director }
        return capTable.largestHolder
    }

    public func holding(_ ref: AssetRef) -> VentureAsset? {
        holdings.first { $0.ref == ref }
    }

    public func business(_ id: Int) -> [VentureAsset] {
        holdings.filter { $0.businessID == id }
    }
}
