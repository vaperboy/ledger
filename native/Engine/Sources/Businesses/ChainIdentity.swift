import Foundation
import GameCore
import Countries

public enum ChainIdentity {
    public struct Service: Equatable, Sendable, Identifiable {
        public var id: String
        public var title: String
        public var detail: String
        public var active: Bool
    }

    public struct HeadOffice: Equatable, Sendable {
        public var chainID: Int
        public var brand: String
        public var title: String
        public var tradeID: String
        public var locations: Int
        public var cities: Int
        public var brandScore: Double
        public var services: [Service]
    }

    public static func headOffice(_ s: GameState, chainID: Int, data: GameData) -> HeadOffice? {
        guard let ch = Chains.chain(s, id: chainID) else { return nil }
        let L = Chains.stores(s, ch)
        guard let first = L.first else { return nil }
        let reach = Chains.reach(s, first, data: data)
        let std = ch["rules"]["knob"].object.count
        let papers = ["trademark", "ops_manual"].allSatisfy { first.value("docs")[$0]["st"].string == "ok" }
        let services = [
            Service(id: "brand", title: "Brand and trademark", detail: papers ? "One registered name and one operations manual for every location." : "Trademark or operations manual missing.", active: papers),
            Service(id: "standards", title: "Standards", detail: std == 0 ? "Each location decides how it sells." : "\(std) way\(std == 1 ? "" : "s") of selling fixed for every location.", active: std > 0),
            Service(id: "buying", title: "Shared buying", detail: reach.rebate > 0 ? "Suppliers give about \(Int(saturating: (reach.rebate * 100).rounded()))% back on what the chain buys together." : "Buying power grows with the number of locations.", active: reach.rebate > 0),
        ]
        return HeadOffice(chainID: chainID, brand: ch["name"].string, title: "\(ch["name"].string) head office", tradeID: ch["type"].string, locations: L.count,
                          cities: Set(L.map { $0.cityID }).count, brandScore: BrandValues.company(s, first).score, services: services)
    }
}
