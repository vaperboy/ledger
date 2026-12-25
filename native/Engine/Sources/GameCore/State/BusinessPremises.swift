import Foundation

public struct BusinessPremises: Equatable, Sendable {
    public var building: AssetRef?
    public var kind: String?
    public var squareMetres = 0.0
    public var monthlyRent = 0.0
    public var owned = false
    public var value = 0.0
    public var cost = 0.0
    public var loanID = 0
    public var deposit = 0.0
    public var location: Double?
    public var tierName = ""
    public var title = ""
    public var photoSlot: Int?
    public var landlord: OwnerRef?
    public var leaseID: Int?
    public var receiptReference = ""
    public var receiptCompanyID = 0
    public var housingAtValuation = 0.0

    public init() {}

    public var hasPlace: Bool { squareMetres > 0 }
    public var rentPerM2Year: Double { squareMetres > 0 ? monthlyRent * 12 / squareMetres : 0 }
    public var weeklyRent: Double { owned ? 0 : LeaseTerms.weekly(monthly: monthlyRent) }
    public var isRented: Bool { hasPlace && !owned }
}

public enum BuildingDetail {
    public static let placeKind = "pk"
    public static let main = "main"
    public static let builtKind = "bk"
    public static let squareMetres = "m2"
    public static let value = "value"
    public static let cost = "cost"
    public static let loan = "loan"
    public static let deposit = "dep"
    public static let location = "loc"
    public static let tierName = "lname"
    public static let tierIndex = "tier"
    public static let title = "ltitle"
    public static let photoSlot = "lslot"
    public static let housing = "hw"
    public static let city = "city"
    public static let country = "cc"
    public static let wanted = "want"
    public static let receipt = "ref"
    public static let receiptCompany = "rc"
    public static let cityPlace = "cpl"
    public static let spent = "spent"
    public static let cityMoved = "cpm"
    public static let fitReady = "fitw"
    public static let movingIn = "mvin"
    public static let homeTeam = "hmtm"
    public static let look = "blk"
    public static let centre = "ctr"
}
