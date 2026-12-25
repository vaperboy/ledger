import Foundation

public enum PlayAction: String, CaseIterable, Sendable {
    case playDay, tutorial, foundCompany, runCompany, hireStaff, buyStock, buyEquipment, firstPremises, borrow, insure, localShares, dealerHome, missions, earnGold, localSave, buyPlan
    case cityPlace, playerMarket, auction, homeDeal, exchange, funding, supply, companyDeal, venture, franchise, friends, chat, race, rankings, playerGroup, election
    case spendGold, claimGold, openBoxes, buyWithMoney, redeemCode, report, sharedDeal
}

public enum AccountNeeds {
    public static func needsAccount(_ action: PlayAction) -> Bool {
        switch action {
        case .playDay, .tutorial, .foundCompany, .runCompany, .hireStaff, .buyStock, .buyEquipment, .firstPremises, .borrow, .insure, .localShares, .dealerHome,
             .missions, .earnGold, .localSave, .buyPlan:
            return false
        case .cityPlace, .playerMarket, .auction, .homeDeal, .exchange, .funding, .supply, .companyDeal, .venture, .franchise, .friends, .chat, .race, .rankings,
             .playerGroup, .election, .spendGold, .claimGold, .openBoxes, .buyWithMoney, .redeemCode, .report, .sharedDeal:
            return true
        }
    }

    public static var shared: [PlayAction] { PlayAction.allCases.filter(needsAccount) }

    public static func stops(_ action: PlayAction, guest: Bool) -> Bool { guest && needsAccount(action) }

    public static func cityAction(hasPremises: Bool, renting: Bool) -> PlayAction { renting && !hasPremises ? .firstPremises : .cityPlace }

    public static func action(op: String) -> PlayAction { exact[op] ?? byPrefix(op) ?? .sharedDeal }

    public static func action(call: String) -> PlayAction? { exact[call] }

    private static func byPrefix(_ op: String) -> PlayAction? {
        prefixes.first { (p: (start: String, action: PlayAction)) -> Bool in op.hasPrefix(p.start) }?.action
    }

    private static let prefixes: [(start: String, action: PlayAction)] = [
        ("city_", .cityPlace), ("player_market_", .playerMarket), ("market_", .playerMarket), ("home_", .homeDeal), ("sale_", .homeDeal), ("funding_", .funding),
        ("venture_", .venture), ("landmark_", .cityPlace), ("sponsor_", .cityPlace)
    ]

    private static let exact: [String: PlayAction] = {
        let groups: [(PlayAction, [String])] = [
            (.cityPlace, ["city_ask", "city_build", "city_style", "city_buy", "city_lease", "city_give_up"]),
            (.playerMarket, ["player_market_create", "player_market_buy", "player_market_renew", "player_market_withdraw", "player_market_start_lease",
                             "player_market_lease_notice", "player_market_evict", "market_list", "market_cancel", "market_offer", "market_respond", "market_answer",
                             "market_withdraw", "market_buy"]),
            (.auction, ["place_bid", "set_auction_limit", "buy_now", "list_auction", "cancel_auction"]),
            (.homeDeal, ["home_buy", "home_list", "home_withdraw", "home_rent_publish", "home_like", "home_note", "home_flip_buy", "home_flip_start", "home_flip_sell",
                         "home_flip_inspect", "home_flip_finish", "home_flip_stop", "sale_bid", "sale_offer", "sale_answer", "sale_choose", "sale_pay", "sale_list_place",
                         "sealed_bid"]),
            (.exchange, ["place_live_order", "cancel_exchange_order", "list_on_exchange", "delist_from_exchange"]),
            (.companyDeal, ["publish_company_listing", "place_company_bid", "counter_company_bid", "answer_company_bid", "withdraw_company_bid", "make_private_offer",
                            "answer_private_offer"]),
            (.venture, ["create_venture", "invite_venture_partner", "cast_venture_vote", "propose_venture_change", "pay_venture_dividend", "request_venture_exit",
                        "offer_venture_buyback", "reply_to_venture_offer", "reply_to_venture_buyback", "withdraw_venture_buyback", "close_venture_meeting"]),
            (.franchise, ["publish_franchise_listing", "withdraw_franchise_listing", "apply_to_franchise", "answer_franchise_applicant"]),
            (.friends, ["send_friend_request", "accept_friend_request", "drop_friend_request", "send_friend_gift", "accept_friend_gifts", "claim_friend_goal",
                        "renew_friend_invite", "revoke_friend_invite"]),
            (.chat, ["send_chat"]),
            (.race, ["send_friend_challenge", "answer_friend_challenge", "cancel_friend_challenge"]),
            (.playerGroup, ["create_player_group", "apply_to_group", "decide_group_application", "update_group_rules", "join_club", "leave_club"]),
            (.election, ["cast_ballot", "stand_for_election", "withdraw_candidacy", "set_country_policy"]),
            (.spendGold, ["store_buy", "quick_sell", "xray_buy"]),
            (.openBoxes, ["open_boxes"]),
            (.redeemCode, ["redeem_code"]),
            (.report, ["report_player", "submit_feedback"])
        ]
        var out: [String: PlayAction] = [:]
        for (action, calls) in groups { for call in calls { out[call] = action } }
        return out
    }()
}
