import XCTest
import Businesses
import GameCore
import Property
import Simulation
@testable import Ledger

@MainActor
final class RealReplyShapeTests: XCTestCase {
    private var readers: [String: (Data) throws -> Any] {
        [
            "account_deletion_preview": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(DeletionPreview.self, from: d) },
            "account_status": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(AccountStatus.self, from: d) },
            "admin_activity": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(AdminActivity.self, from: d) },
            "admin_analytics_funnel": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(AdminFunnel.self, from: d) },
            "admin_analytics_retention": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(AdminRetention.self, from: d) },
            "admin_computer_players": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(AdminComputerPlayers.self, from: d) },
            "admin_console": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(AdminConsole.self, from: d) },
            "admin_crash_list": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([CrashBuild].self, from: d) },
            "admin_growth_ceiling": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(AdminCeilingList.self, from: d) },
            "admin_health": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(AdminHealth.self, from: d) },
            "admin_launch_config": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(LaunchConfig.self, from: d) },
            "admin_overview": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(AdminSnapshot.self, from: d) },
            "admin_reports": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(AdminReports.self, from: d) },
            "admin_reward_tester": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(TesterRewardResult.self, from: d) },
            "admin_usage": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(AdminUsage.self, from: d) },
            "auctions_snapshot": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(ServerAuctionHouse.self, from: d) },
            "bargain_list": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CityBargainRead.self, from: d) },
            "building_get": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(BuildingServerRead.self, from: d) },
            "building_rebuild_done": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(BuildingDoneAnswer.self, from: d) },
            "city_additions": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CityAdditionsRead.self, from: d) },
            "city_admin_state": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(AdminCityState.self, from: d) },
            "city_browse": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CityBrowseRead.self, from: d) },
            "city_changes": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CityChangesRead.self, from: d) },
            "city_job_market": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CityJobMarketRead.self, from: d) },
            "city_mine": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CityMineRead.self, from: d) },
            "city_records": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CityRecordsRead.self, from: d) },
            "city_service_inbox": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CityServiceInbox.self, from: d) },
            "city_service_map": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([CityServiceJob].self, from: d) },
            "city_service_more": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CityServiceMore.self, from: d) },
            "city_specials": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CitySpecials.self, from: d) },
            "city_street": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CityStreetRead.self, from: d) },
            "city_surveys_read": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CitySurveysRead.self, from: d) },
            "company_market": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(JSONValue.self, from: d) },
            "country_overview": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(ServerCountry.self, from: d) },
            "election_state": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(ServerElection.self, from: d) },
            "ensure_profile": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(PlayerProfile.self, from: d) },
            "exchange_board": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([LiveListing].self, from: d) },
            "exchange_me": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(LiveMe.self, from: d) },
            "feedback_access": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(FeedbackAccessInfo.self, from: d) },
            "friend_activity": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(FriendActivity.self, from: d) },
            "friends_presence": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(JSONValue.self, from: d) },
            "funding_badge": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CityFunderBadge.self, from: d) },
            "funding_read": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([CityFunding].self, from: d) },
            "goods_deal_inbox": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(GoodsDealInbox.self, from: d) },
            "goods_market": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(GoodsMarketBoard.self, from: d) },
            "heartbeat": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(WorldPulse.self, from: d) },
            "helpful_ranking": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(HelpfulRead.self, from: d) },
            "home_flips": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(HomeFlipBoard.self, from: d) },
            "launch_status": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(LaunchStatus.self, from: d) },
            "listing_market": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(MarketStats.self, from: d) },
            "look_market": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(LookMarketRead.self, from: d) },
            "market_browse": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([PlayerListing].self, from: d) },
            "my_friends": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(FriendsOverview.self, from: d) },
            "my_museum_loans": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(MuseumLoansRead.self, from: d) },
            "my_museum_visits": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(MuseumVisitors.self, from: d) },
            "my_sponsorships": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(SponsorshipsRead.self, from: d) },
            "my_venture_buybacks": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(VentureBuybacks.self, from: d) },
            "news_feed": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([ServerPlayerEvent].self, from: d) },
            "offer_targets": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(OfferTargets.self, from: d) },
            "online_access": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(OnlineAccess.self, from: d) },
            "party_list": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(CityPartyRead.self, from: d) },
            "pending_settlements": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([OnlineSettlementRow].self, from: d) },
            "player_market_browse": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([PlaceSaleRow].self, from: d) },
            "player_market_mine": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(HomeRentMine.self, from: d) },
            "player_profile_extras": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(ProfileExtras.self, from: d) },
            "popup_quote": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([CityPopupQuote].self, from: d) },
            "profile_by_code": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(PlayerProfile.self, from: d) },
            "property_market": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(MarketStats.self, from: d) },
            "read_board_changes": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(BoardChanges.self, from: d) },
            "read_leaderboards": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([LeaderboardRow].self, from: d) },
            "read_race_stake": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(RaceStake.self, from: d) },
            "road_state": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(RoadStateRead.self, from: d) },
            "sealed_read": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([StateLandRow].self, from: d) },
            "search_players": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([PlayerProfile].self, from: d) },
            "sponsor_room": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(SponsorRoomRead.self, from: d) },
            "store_state": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(StoreState.self, from: d) },
            "storefront_rules": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([StorefrontRule].self, from: d) },
            "use_quote": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode([CityUseQuote].self, from: d) },
            "view_profile": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(PlayerProfile.self, from: d) },
            "warehouse_space_board": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(WarehouseBoardWire.self, from: d) },
            "world_economy": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(WorldEconomyBoard.self, from: d) },
            "world_rules_read": { (d: Data) -> Any in try SupabaseWire.makeDecoder().decode(WorldRulesSnapshot.self, from: d) },
        ]
    }

    private func replies() throws -> [String: Any] {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Replies.json")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: try Data(contentsOf: file)) as? [String: Any])
    }

    func testEveryRealReplyDecodesAllTheWayDown() throws {
        let held = try replies()
        XCTAssertEqual(Set(held.keys), Set(readers.keys))
        var lost: [String] = []
        for (call, read) in readers {
            let reply = try XCTUnwrap(held[call], call)
            do {
                let value = try read(try JSONSerialization.data(withJSONObject: reply, options: [.fragmentsAllowed]))
                compare(reply, value, call, &lost)
            } catch {
                XCTFail("\(call): \(error)")
            }
        }
        XCTAssertEqual(lost.sorted(), [], lost.joined(separator: "\n"))
    }

    private func compare(_ reply: Any, _ value: Any, _ path: String, _ lost: inout [String]) {
        var mirror = Mirror(reflecting: value)
        var held: Any = value
        if mirror.displayStyle == .optional {
            guard let some = mirror.children.first?.value else {
                if !(reply is NSNull) { lost.append(path) }
                return
            }
            held = some
            mirror = Mirror(reflecting: some)
        }
        if let list = reply as? [Any], mirror.displayStyle == .collection {
            let items: [Any] = mirror.children.map { $0.value }
            if items.count != list.count { lost.append(path + " count") }
            for (i, pair) in zip(list, items).enumerated() { compare(pair.0, pair.1, path + "[\(i)]", &lost) }
        } else if let object = reply as? [String: Any], mirror.displayStyle == .struct, !(held is JSONValue) {
            for child in mirror.children {
                guard let label = child.label, let nested = object[label], !(nested is NSNull) else { continue }
                compare(nested, child.value, path + "." + label, &lost)
            }
        }
    }
}
