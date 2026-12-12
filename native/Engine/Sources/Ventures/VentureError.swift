public enum VentureError: Error, Equatable, Sendable {
    case notActive
    case notWindingUp
    case emptyName
    case noContributions
    case invalidAmount
    case invalidShares
    case duplicateOwner
    case duplicateAsset
    case contributionTooSmall
    case notAHolder
    case notEnoughShares
    case selfDealing
    case priceOutsideBand
    case unknownProposal
    case proposalNotApproved
    case proposalAlreadyExecuted
    case alreadyVoted
    case notTheBoard
    case insufficientCash
    case unknownAsset
    case businessExists
    case unknownBusiness
    case assetsNotAccountedFor
    case duplicateSettlementAsset
    case companyStillRun
    case noCompany
}
