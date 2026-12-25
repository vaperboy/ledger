import Foundation

public enum BuildRefusal: Error, Equatable, Sendable {
    case unknownCity
    case unknownDistrict
    case notEnoughCash
    case graceHold
    case noLandLeft
    case plotNotOwned
    case plotTooSmall
    case plotBusy
    case landTypeMismatch
    case buildingNotOwned
    case notAllowedHere
    case projectNotFound
    case projectBusy
    case notABuilder
    case crewTaken
    case wrongFloors
    case notRentable
    case inUseByBusiness
    case securesALoan
    case businessNotFound
    case needsBusiness
    case notAStorageBuilding
    case notAProductionBuilding
    case unknownRecipe
    case unknownGood
    case unknownMachine
    case lineNotFound
    case notEnoughStock
    case notEnoughRoom
    case workerNotFound
    case alreadyCold
    case marketFull
    case assetFrozen
    case plotLet
    case plotListedForSale
    case wrongPlotUse
    case rentOutsideBand
    case rentNobodyPays
    case plotNotLet
    case lettingAlreadyEnding
    case plotSecuresLoan
    case zone(String)

    public var message: String {
        switch self {
        case .unknownCity: return "That city is not on the map."
        case .unknownDistrict: return "That district does not exist."
        case .notEnoughCash: return "Not enough money in your account."
        case .graceHold: return "The bank has put your account on hold until you are back above your limit. Big purchases wait."
        case .noLandLeft: return "No land of this size is on sale in this country."
        case .plotNotOwned: return "You do not own that plot."
        case .plotTooSmall: return "The plot is too small for that building."
        case .plotBusy: return "Something is already being built on that plot."
        case .landTypeMismatch: return "The plot was bought for a different kind of building."
        case .buildingNotOwned: return "You do not own that building."
        case .notAllowedHere: return "That is not allowed for this building."
        case .projectNotFound: return "That building project does not exist."
        case .projectBusy: return "A building project is already running there."
        case .notABuilder: return "That person is not on your builder crew."
        case .crewTaken: return "That builder works on another project."
        case .wrongFloors: return "The number of floors is not allowed for that building."
        case .notRentable: return "This building cannot be rented to the town."
        case .inUseByBusiness: return "A business uses this building."
        case .securesALoan: return "The building secures a loan and must stay insured."
        case .businessNotFound: return "That business no longer exists."
        case .needsBusiness: return "A business must use the building first."
        case .notAStorageBuilding: return "Goods can only be stored in a factory, warehouse or farm."
        case .notAProductionBuilding: return "Only factories and farms can run production lines."
        case .unknownRecipe: return "That recipe does not exist."
        case .unknownGood: return "That good does not exist."
        case .unknownMachine: return "That machine does not exist."
        case .lineNotFound: return "That production line does not exist."
        case .notEnoughStock: return "There is not enough of that good in stock."
        case .notEnoughRoom: return "There is not enough room in that building."
        case .workerNotFound: return "That worker does not work for the business."
        case .alreadyCold: return "The building already has cold storage."
        case .marketFull: return "The market takes no more of this good this week."
        case .assetFrozen: return "A payment on this is late. It is frozen until you pay what is overdue."
        case .plotLet: return "The plot is let. End the letting first."
        case .plotListedForSale: return "The plot is listed for sale. Withdraw the listing first."
        case .wrongPlotUse: return "That use does not suit this land."
        case .rentOutsideBand: return "The rent must stay between half and double the fair rent."
        case .rentNobodyPays: return "Nobody will pay this rent. Ask for less."
        case .plotNotLet: return "The plot is not let."
        case .lettingAlreadyEnding: return "The letting is already ending."
        case .zone(let reason): return reason
        case .plotSecuresLoan: return "A loan is secured on this plot. Repay it first."
        }
    }
}
