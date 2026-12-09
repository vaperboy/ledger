import XCTest
import GameCore
import Finance
import Businesses
import Simulation

final class CompanyModelContractTests: XCTestCase {
    private static let moneyKeys: Set<String> = [
        "cash", "bk", "hist", "tx", "pay", "recv", "lossCarry", "lc0", "ytdP", "taxAcc", "taxDue", "taxDueW", "taxPrev",
        "capital", "inj", "sur", "ownNet", "negW", "unpaid", "wageShort", "mgrWage", "mgrBonus", "own",
        "led", CompanyKey.dividendPolicy, "invb", "f30",
        "eqL", "loanCall"
    ]

    private static let ownedAssetKeys: Set<String> = [
        CompanyKey.premises, "eq", "units", "lease", "veh", "stk", "staff"
    ]

    private static let removedKeys: Set<String> = [
        "cash", "sur", "tx", "led", "bk", "hist", "pay", "recv", "f30", "invb", "wageShort", "unpaid", "negW",
        "eq", "units", "lease", "veh", "stk", "eqL", "loanCall", "staff", "mgrWage", "mgrBonus",
        "lossCarry", "lc0", "ytdP", "taxAcc", "taxDue", "taxDueW", "taxPrev"
    ]

    private static let legacyKeysStillAllowed: Set<String> = moneyKeys.union(ownedAssetKeys).subtracting(removedKeys)

    private static let weeksPlayed = 8

    private func newGameWithOpenCafe() throws -> GameEngine {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 2026)
        e.update { s, _, _ in Ledger.move(&s, 20_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID, quickSetup: false) else { throw SetupFailure("could not start a company") }
        e.update { s, d, _ in _ = CompanySetup.quickSetupReport(&s, companyID: id, data: d, options: CompanySetup.SetupOptions(optionalEquipment: true)) }
        return e
    }

    func testNoCompanyCarriesMoneyOrOwnedAssetsBeyondAllowList() throws {
        var e = try newGameWithOpenCafe()
        for _ in 0..<(Self.weeksPlayed * 7) { e.nextDay() }
        XCTAssertFalse(e.state.companies.isEmpty)
        let forbidden = Self.moneyKeys.union(Self.ownedAssetKeys)
        for company in e.state.companies {
            let present = Set(company.raw.keys).intersection(forbidden)
            for key in present.subtracting(Self.legacyKeysStillAllowed).sorted() {
                XCTFail("company type \(company.raw["type"]?.string ?? "unknown") carries money or owned-asset key \(key)")
            }
        }
    }

    func testAllowListNamesOnlyKnownLegacyKeys() {
        let known = Self.moneyKeys.union(Self.ownedAssetKeys)
        XCTAssertTrue(Self.legacyKeysStillAllowed.isSubset(of: known), "\(Self.legacyKeysStillAllowed.subtracting(known).sorted())")
    }
}
