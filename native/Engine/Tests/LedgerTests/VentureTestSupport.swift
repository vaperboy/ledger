import XCTest
import GameCore
@testable import Ventures

enum VentureFixture {
    static let anna = OwnerRef.player("anna")
    static let ben = OwnerRef.player("ben")
    static let cleo = OwnerRef.player("cleo")
    static let building = AssetRef(kind: .building, id: 1)
    static let machine = AssetRef(kind: .equipment, id: 2)
    static let contract = AssetRef(kind: .employmentContract, id: 3)
    static let id = VentureID(rawValue: 7)

    static func founded() -> Venture {
        let result = VentureFounding.found(id: id, name: "Harbour Group", homeCountry: "NO", week: 3, contributions: [
            VentureContribution(owner: anna, cash: 60_000),
            VentureContribution(owner: ben, cash: 10_000, assets: [VentureAsset(ref: building, bookValue: 30_000)])
        ], totalShares: 100_000)
        return try! result.get().venture
    }
}

func unwrap(_ result: Result<VentureOutcome, VentureError>, file: StaticString = #filePath, line: UInt = #line) -> VentureOutcome {
    switch result {
    case .success(let outcome): return outcome
    case .failure(let error):
        XCTFail("unexpected \(error)", file: file, line: line)
        return VentureOutcome(venture: VentureFixture.founded(), effects: [])
    }
}

func failure(_ result: Result<VentureOutcome, VentureError>) -> VentureError? {
    if case .failure(let error) = result { return error }
    return nil
}

func moneyMoves(_ effects: [VentureEffect]) -> [VentureMove] {
    effects.compactMap { if case .money(let move) = $0 { return move } else { return nil } }
}
