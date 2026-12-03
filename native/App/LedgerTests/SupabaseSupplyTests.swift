import XCTest
import GameCore
import Businesses
import Simulation
@testable import Ledger

final class SupabaseSupplyTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try SupabaseWire.makeDecoder().decode(type, from: Data(json.utf8))
    }

    private let me = "6a2f0f3e-0000-4000-8000-0000000000b1"

    private func marketJSON(owner: String = "c01233eb-54ca-4b38-9d09-dddf9e141678", companyKey: String = "sup-ads-mktg", availability: String = "available") -> String {
        """
        {"listings": [{"id": "fd73f49f-3331-448c-888e-cedda465b3c5", "city": "Kristiansand", "word": "Reliable", "lineID": "ads", "logoID": "anchor", "paused": false,
          "record": {"disputes": 0, "cleanWeeks": 12, "complaints": 0, "onTimeTrend": null, "ordersTotal": 900, "ordersOnTime": 885, "priceChanges": 0, "weeksTrading": 300,
                     "lifetimeUnits": 11400, "unitsPromised": 12000, "deliveredTrend": null, "unitsDelivered": 11400},
          "region": "", "country": "NO", "linkKey": "09696b34346f1bb50b8413fab8860372", "ownerID": "\(owner)", "stopped": false, "tradeID": "mktg",
          "currency": "NOK", "isFriend": false, "leadDays": 5, "minOrder": 1, "expiresAt": null, "ownerName": "maja_eriksen", "termsDays": 14,
          "unitPrice": 1000.00, "unitValue": 1000.00, "companyKey": "\(companyKey)", "companyName": "Eriksen Media", "profileCode": "GSB-JA6N",
          "availability": "\(availability)", "committedUnits": 30, "capacityPerWeek": 78, "effectiveCapacity": 78}],
         "marketPrices": {"NOK": 1000.00}}
        """
    }

    func testMarketRowsDecodeIntoListings() throws {
        let market = try decode(SupplyMarketRow.self, marketJSON())
        XCTAssertEqual(market.listings.count, 1)
        XCTAssertEqual(market.marketPrices?["NOK"], 1000)
        XCTAssertEqual(market.listings[0].currency, "NOK")
        let l = SupabaseSupply.listing(market.listings[0], me: me, tradeNames: ["mktg": "Marketing agency"], market: market.marketPrices ?? [:])
        XCTAssertEqual(l.id, "fd73f49f-3331-448c-888e-cedda465b3c5")
        XCTAssertEqual(l.ownerName, "maja_eriksen")
        XCTAssertEqual(l.profileCode, "GSB-JA6N")
        XCTAssertEqual(l.companyName, "Eriksen Media")
        XCTAssertEqual(l.tradeName, "Marketing agency")
        XCTAssertEqual(l.country, "NO")
        XCTAssertEqual(l.lineID, "ads")
        XCTAssertEqual(l.capacityPerWeek, 78)
        XCTAssertEqual(l.committedUnits, 30)
        XCTAssertEqual(l.logoID, "anchor")
        XCTAssertEqual(l.record.ordersOnTime, 885)
        XCTAssertNil(l.record.deliveredTrend)
        XCTAssertNil(l.companyID)
        XCTAssertNil(l.expiresDay)
        XCTAssertEqual(l.word, .reliable)
        XCTAssertEqual(l.unitFactor, 1)
        XCTAssertTrue(SupabaseSupply.isServerListing(l.id))
        XCTAssertEqual(SupplyGuards.availability(l, buyerLinkKeys: [SupabaseSupply.ownLinkKey], units: 10, today: 0), .available)
    }

    func testListingPriceIsAShareOfTheMarketPrice() {
        XCTAssertEqual(SupabaseSupply.factor(price: 900, currency: "NOK", market: ["NOK": 1000]), 0.9)
        XCTAssertEqual(SupabaseSupply.factor(price: 5000, currency: "NOK", market: ["NOK": 1000]), 2)
        XCTAssertEqual(SupabaseSupply.factor(price: 10, currency: "NOK", market: ["NOK": 1000]), 0.5)
        XCTAssertEqual(SupabaseSupply.factor(price: 900, currency: "SEK", market: ["NOK": 1000]), 1)
        XCTAssertEqual(SupabaseSupply.factor(price: nil, currency: "NOK", market: ["NOK": 1000]), 1)
    }

    func testOwnAndLinkedOffersCannotBeBought() throws {
        let own = try decode(SupplyMarketRow.self, marketJSON(owner: me.uppercased(), companyKey: "own.7"))
        let mine = SupabaseSupply.listing(own.listings[0], me: me, tradeNames: [:], market: [:])
        XCTAssertEqual(mine.companyID, 7)
        XCTAssertEqual(SupplyGuards.availability(mine, buyerLinkKeys: [SupabaseSupply.ownLinkKey], units: 10, today: 0), .linkedAccount)

        let linked = try decode(SupplyMarketRow.self, marketJSON(availability: "linkedAccount"))
        let other = SupabaseSupply.listing(linked.listings[0], me: me, tradeNames: [:], market: [:])
        XCTAssertNil(other.companyID)
        XCTAssertEqual(SupplyGuards.availability(other, buyerLinkKeys: [SupabaseSupply.ownLinkKey], units: 10, today: 0), .linkedAccount)

        let over = try decode(SupplyMarketRow.self, marketJSON(availability: "offerEnded"))
        let ended = SupabaseSupply.listing(over.listings[0], me: me, tradeNames: [:], market: [:])
        XCTAssertNotEqual(SupplyGuards.availability(ended, buyerLinkKeys: [SupabaseSupply.ownLinkKey], units: 10, today: 0), .available)

        XCTAssertEqual(SupabaseSupply.ordered([other, mine]).map { $0.companyID }, [7, nil])
    }

    func testContractsDecode() throws {
        let deals = try decode(SupplyContractsRow.self, """
        {"active": [{"id": "86852876-fca1-4a8d-ad17-68915f3a32c1", "need": 30, "lineID": "ads", "endedAt": null, "signedAt": "2026-11-14T17:39:26.046438+01:00",
                     "endReason": null, "listingID": "421ddf90-6a89-4655-a5cb-ecb4bd72f1f0", "unitPrice": 1000.00, "supplierName": "Player 4119", "unitsPerWeek": 30,
                     "buyerCompanyKey": "own.1", "supplierOwnerID": "29fc6872-dda7-45f5-be09-b0d1601ea73c"}],
         "fallbacks": [{"id": "86852876-fca1-4a8d-ad17-68915f3a32c2", "need": 400, "lineID": "bread", "endedAt": "2026-11-14T17:39:26.046438+01:00",
                        "signedAt": "2026-11-13T17:39:26+01:00", "endReason": "stopped", "listingID": "421ddf90-6a89-4655-a5cb-ecb4bd72f1f1", "unitPrice": null,
                        "supplierName": "Real Baker", "unitsPerWeek": 5, "buyerCompanyKey": "own.4", "supplierOwnerID": "29fc6872-dda7-45f5-be09-b0d1601ea73d"}],
         "asSupplier": 2}
        """)
        XCTAssertEqual(deals.active.count, 1)
        XCTAssertEqual(deals.active[0].buyerCompanyKey, SupabaseSupply.companyKey(1))
        XCTAssertEqual(deals.active[0].unitsPerWeek, 30)
        XCTAssertEqual(deals.active[0].unitPrice, 1000)
        XCTAssertNil(deals.active[0].endReason)
        XCTAssertEqual(deals.fallbacks[0].need, 400)
        XCTAssertNil(deals.fallbacks[0].unitPrice)
        XCTAssertEqual(SupabaseSupply.endReason(deals.fallbacks[0].endReason), .stopped)
        XCTAssertEqual(deals.asSupplier, 2)
    }

    func testEndReasonsTheBuyerCausedAreNotNews() {
        XCTAssertEqual(SupabaseSupply.endReason("bankrupt"), .bankrupt)
        XCTAssertEqual(SupabaseSupply.endReason("accountDeleted"), .accountDeleted)
        XCTAssertEqual(SupabaseSupply.endReason("expired"), .expired)
        XCTAssertNil(SupabaseSupply.endReason("replaced"))
        XCTAssertNil(SupabaseSupply.endReason("buyerEnded"))
        XCTAssertNil(SupabaseSupply.endReason(nil))
    }

    func testFallbackKeepsTheContract() {
        let c = SupplyContract(id: "S-1", buyerCompanyID: 4, lineID: "bread", listingID: "421ddf90-6a89-4655-a5cb-ecb4bd72f1f1", supplierOwnerID: "o", supplierName: "Real Baker",
                               unitsPerWeek: 5, startDay: 3)
        let f = SupabaseSupply.fallback(c, reason: .stopped)
        XCTAssertEqual(f?.contract, c)
        XCTAssertEqual(f?.reason, .stopped)
    }

    func testOwnOffersGoUpWithinTheServerLimits() {
        let o = OwnSupplyOffer(companyID: 7, companyName: "  Real Bakery  ", tradeID: "bakery", city: "Oslo", country: "NO", currency: "NOK", lineID: "bread", capacity: 9_000, logoID: "leaf")
        let p = SupabaseSupply.offerParams(o)
        XCTAssertEqual(p["companyKey"] as? String, "own.7")
        XCTAssertEqual(p["companyName"] as? String, "Real Bakery")
        XCTAssertEqual(p["capacity"] as? Int, OwnSupplyOffer.maxUnits)
        XCTAssertEqual(p["currency"] as? String, "NOK")
        XCTAssertEqual(p["lineID"] as? String, "bread")
        XCTAssertNil(p["unitValue"])
        XCTAssertTrue(JSONSerialization.isValidJSONObject(["p_offers": [p]]))
        XCTAssertEqual(OnlineSettlements.companyID(fromKey: SupabaseSupply.companyKey(7)), 7)
    }

    func testOfferSizesMoveInSteps() {
        XCTAssertEqual(SupabaseSupply.steady(0), 1)
        XCTAssertEqual(SupabaseSupply.steady(17), 17)
        XCTAssertEqual(SupabaseSupply.steady(63), 60)
        XCTAssertEqual(SupabaseSupply.steady(64), 60)
        XCTAssertEqual(SupabaseSupply.steady(249), 225)
        XCTAssertEqual(SupabaseSupply.steady(9_000), OwnSupplyOffer.maxUnits)
        let a = OwnSupplyOffer(companyID: 7, companyName: "A", tradeID: "bakery", city: "", country: "NO", currency: "NOK", lineID: "bread", capacity: 60)
        var b = a
        b.capacity = 80
        XCTAssertEqual(SupabaseSupply.offerKeys([a]), SupabaseSupply.offerKeys([b]))
        b.lineID = "beer"
        XCTAssertNotEqual(SupabaseSupply.offerKeys([a]), SupabaseSupply.offerKeys([b]))
    }

    func testTheBuyersEndFeeIsBookedOnce() {
        let buyer = OnlineSettlementRow(id: "1", amount: -30_000, currency: "NOK", kind: "supply_end_fee", label: "Fee for ending a supply deal early.",
                                        meta: .object(["companyKey": .string("own.2"), "lineID": .string("bread")]))
        let seller = OnlineSettlementRow(id: "2", amount: 30_000, currency: "NOK", kind: "supply_end_fee", label: "",
                                         meta: .object(["companyKey": .string("own.7"), "listingID": .string("x")]))
        let stopped = OnlineSettlementRow(id: "3", amount: -30_000, currency: "NOK", kind: "supply_end_fee", label: "",
                                          meta: .object(["companyKey": .string("own.7"), "listingID": .string("x")]))
        let sale = OnlineSettlementRow(id: "4", amount: 5_000, currency: "NOK", kind: "supply_sale", label: "", meta: .object(["companyKey": .string("own.7")]))
        XCTAssertEqual(SupabaseSupply.bookedAmount(buyer), 0)
        XCTAssertEqual(SupabaseSupply.bookedAmount(seller), 30_000)
        XCTAssertEqual(SupabaseSupply.bookedAmount(stopped), -30_000)
        XCTAssertEqual(SupabaseSupply.bookedAmount(sale), 5_000)
    }

    func testDeliveriesAreFullOrAShortWeek() {
        XCTAssertEqual(SupabaseSupply.delivered(of: 40, word: nil, key: "a:1"), 40)
        var short = 0
        for w in 0..<400 {
            let got: Int = SupabaseSupply.delivered(of: 40, word: .struggling, key: "a:\(w)")
            XCTAssertTrue(got == 40 || got == 30)
            XCTAssertEqual(got, SupabaseSupply.delivered(of: 40, word: .struggling, key: "a:\(w)"))
            if got == 30 { short += 1 }
        }
        XCTAssertGreaterThan(short, 20)
        XCTAssertLessThan(short, 300)
    }

    func testSupplyRefusalsHaveWords() {
        func words(_ key: String) -> OnlineError { SupabaseWire.mapError(status: 400, body: Data(#"{"code":"P0001","message":"\#(key)"}"#.utf8)) }
        XCTAssertEqual(words("not_supplied"), .rejected("This company's trade does not supply that."))
        XCTAssertEqual(words("price_outside_market"), .rejected("That price is far from what the market pays."))
        XCTAssertEqual(words("listing_stopped"), .rejected("That offer is not available."))
        XCTAssertEqual(words("too_soon"), .rejected("Too soon after the last change of that kind."))
        XCTAssertEqual(words("own_listing"), .rejected("You cannot buy your own listing or one from a linked account."))
        XCTAssertEqual(words("rate_limited"), .rejected("Too many requests. Wait a moment and try again."))
    }
}
