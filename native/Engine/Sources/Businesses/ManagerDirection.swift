import Foundation
import GameCore
import Countries

public extension ManagerModel {
    enum Direction: String, CaseIterable, Sendable {
        case grow = "growth", lean, quality, cash

        public var title: String { OwnerMeetings.directiveLabel(rawValue) }

        public var priceSteps: Int {
            switch self { case .grow: return -1; case .lean: return 0; case .quality, .cash: return 1 }
        }

        public var marketingShare: Double {
            switch self { case .grow: return 0.12; case .lean: return 0.04; case .quality: return 0.06; case .cash: return 0.03 }
        }

        public static let steadyMarketingShare = 0.05

        var priceReason: String {
            switch self {
            case .grow: return "to draw more customers, as you asked"
            case .lean: return "to get back to the market price"
            case .quality: return "to match the quality you asked for"
            case .cash: return "to keep more cash coming in, as you asked"
            }
        }

        public var text: String { Direction.describe(steps: priceSteps, share: marketingShare) }

        static func describe(steps: Int, share: Double) -> String {
            let price = steps == 0 ? "at the market price" : steps < 0 ? "one step under the market price" : "one step over the market price"
            return "Prices \(price); marketing up to \(Figures.percent(share, decimals: 0)) of revenue."
        }
    }

    static func direction(of co: Company) -> Direction? { OwnerMeetings.directive(co).flatMap { Direction(rawValue: $0) } }

    static func setDirection(_ s: inout GameState, companyID: Int, direction: Direction?) {
        guard let ci = s.companyIndex(companyID) else { return }
        s.companies[ci].set("dir", direction?.rawValue ?? "")
    }
}
