import Foundation
import OnlineLogic

struct SupabaseSession: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var userID: String
    var createdAt: Date
    var provider: SignInProvider?

    func needsRefresh(now: Date = Date(), skew: TimeInterval = 60) -> Bool { expiresAt.timeIntervalSince(now) <= skew }
}

struct SupabaseTokenResponse: Decodable {
    struct User: Decodable {
        struct Meta: Decodable {
            var provider: String?
            var providers: [String]?
        }
        struct Identity: Decodable { var provider: String }
        var id: String
        var createdAt: Date?
        var appMetadata: Meta?
        var identities: [Identity]?
        enum CodingKeys: String, CodingKey { case id, createdAt = "created_at", appMetadata = "app_metadata", identities }
    }
    var accessToken: String
    var refreshToken: String
    var expiresIn: Double?
    var expiresAt: Double?
    var user: User
    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token", refreshToken = "refresh_token", expiresIn = "expires_in", expiresAt = "expires_at", user
    }

    func session(now: Date = Date(), fallbackProvider: SignInProvider? = nil) -> SupabaseSession {
        let expiry: Date = expiresAt.map { Date(timeIntervalSince1970: $0) } ?? now.addingTimeInterval(expiresIn ?? 3600)
        let names: [String] = (user.identities ?? []).map { $0.provider } + (user.appMetadata?.providers ?? []) + [user.appMetadata?.provider].compactMap { $0 }
        let linked: SignInProvider? = names.compactMap { SignInProvider(rawValue: $0) }.first ?? fallbackProvider
        return SupabaseSession(accessToken: accessToken, refreshToken: refreshToken, expiresAt: expiry, userID: user.id,
                               createdAt: user.createdAt ?? now, provider: linked)
    }
}

enum SupabaseWire {

    static func request(base: URL, path: String, method: String = "GET", query: [URLQueryItem] = [], body: Data? = nil,
                        apiKey: String, accessToken: String? = nil, prefer: String? = nil, extra: [String: String] = [:]) -> URLRequest {
        var comps = URLComponents(url: base, resolvingAgainstBaseURL: false) ?? URLComponents()
        comps.path = (comps.path.hasSuffix("/") ? String(comps.path.dropLast()) : comps.path) + path
        comps.queryItems = query.isEmpty ? nil : query
        var req = URLRequest(url: comps.url ?? base)
        req.httpMethod = method
        req.setValue(apiKey, forHTTPHeaderField: "apikey")
        if let accessToken { req.setValue("Bearer " + accessToken, forHTTPHeaderField: "Authorization") }
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body { req.httpBody = body; req.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        for (name, value) in extra { req.setValue(value, forHTTPHeaderField: name) }
        return req
    }

    static func pairFilter(_ a: String, _ b: String) -> URLQueryItem {
        URLQueryItem(name: "or", value: "(and(requester_id.eq.\(a),addressee_id.eq.\(b)),and(requester_id.eq.\(b),addressee_id.eq.\(a)))")
    }

    static func privacyWire(_ p: PrivacyLevel) -> String {
        switch p { case .everyone: return "public"; case .friends: return "friends"; case .onlyMe: return "private" }
    }

    private static func parseDate(_ s: String) -> Date? {
        let trimmed: String = s.replacingOccurrences(of: #"(\.\d{3})\d+"#, with: "$1", options: .regularExpression)
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFraction.date(from: trimmed) { return d }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: trimmed)
    }

    static func makeDecoder() -> JSONDecoder {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .custom { decoder in
            let s: String = try decoder.singleValueContainer().decode(String.self)
            guard let d = parseDate(s) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad date \(s)"))
            }
            return d
        }
        return dec
    }

    static func makeEncoder() -> JSONEncoder { JSONEncoder() }

    private static let missingCodes: Set<String> = ["PGRST202", "PGRST204", "PGRST205", "42883", "42P01", "42703"]

    static func serverLacksCall(code: String, message: String) -> Bool {
        missingCodes.contains(code) || message == "unknown_action" || message.hasPrefix("permission denied for")
            || message == "Requested function was not found"
    }

    static func isBlankReply(_ data: Data) -> Bool {
        let text: String = String(decoding: data.prefix(8), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty || text == "null"
    }

    static func mapError(status: Int, body: Data) -> OnlineError {
        let json: [String: Any] = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        let message: String = ((json["message"] ?? json["msg"] ?? json["error_description"]) as? String) ?? ""
        let code: String = (json["code"] as? String) ?? (json["error_code"] as? String) ?? ""
        let hint: String = (json["details"] as? String) ?? ""

        if serverLacksCall(code: code, message: message) { return .notAvailable }
        if message.hasPrefix("name_rejected") {
            let why: String = message.drop(while: { $0 != ":" }).dropFirst().trimmingCharacters(in: .whitespaces)
            return .nameRejected(why.isEmpty ? "That name is not allowed." : why)
        }
        let key: String = message.split(separator: ":", maxSplits: 1).first.map(String.init) ?? message
        let amount: String = message.contains(":") ? message.drop(while: { $0 != ":" }).dropFirst().trimmingCharacters(in: .whitespaces) : ""
        switch key {
        case "not_signed_in": return .notSignedIn
        case "not_found": return .notFound
        case "blocked": return .blocked
        case "already_friends": return .alreadyFriends
        case "request_pending": return .requestPending
        case "cannot_target_self": return .cannotTargetYourself
        case "already_reported": return .rejected(key)
        case "adult_required": return .adultRequired
        case "not_admin": return .notAdmin
        case "forced_sale": return .rejected("The bank or the tax office is selling this. It cannot be taken back.")
        case "sealed_bids": return .rejected("This place is sold by sealed bids.")
        case "not_sealed": return .rejected("This place is not open for sealed bids.")
        case "already_bid": return .rejected("You have already placed your bid.")
        case "zone_refused", "not_built", "still_building": return .rejected(hint.isEmpty ? "The town rules do not allow this." : hint)
        case "not_live", "auction_low", "auction_cash", "too_low", "already_leading", "market_refund", "listing_closed", "offer_expired", "not_enough_gold", "rate_limited",
             "other_device", "save_conflict", "changed_meanwhile", "gone", "message_rejected", "not_your_thread",
             "company_band", "bid_too_low", "bid_limit", "bid_age", "same_device", "pair_limit", "sales_limit", "just_bought", "company_listed", "frozen", "hidden_debt", "value_not_backed", "no_value", "company_has_bids", "company_jump", "company_invalid", "round_limit", "buyer_cannot_pay":
            return .rejected(ConflictVoice.voice(serverKey: key, amount: amount, context: .none).text)
        case _ where LookMarketWords.problems[key] != nil: return .rejected(LookMarketWords.problems[key] ?? key)
        case "boxes_unavailable": return .rejected("Paid boxes are not offered where you are.")
        case "text_not_allowed": return .rejected("Those words are not allowed. Change them and try again.")
        case "suspended": return .rejected("Moderators have paused this for your account. Contact support if you think that is wrong.")
        case "reason_required": return .rejected("Give a reason of at least three characters.")
        case "outside_hard_limits": return .rejected("That value is outside the fixed limits of this rule.")
        case "rules_conflict": return .rejected("That would make two rules contradict each other.")
        case "unknown_rule": return .rejected("That rule does not exist.")
        case "own_proposal": return .rejected("You cannot decide a change you proposed yourself.")
        case "not_in_office": return .rejected("The proposer no longer holds the office.")
        case "too_soon": return .rejected("Too soon after the last change of that kind.")
        case "outside_limits", "change_too_large": return .rejected("The change is outside the current tax limits.")
        case "not_eligible": return .rejected("The winner is no longer eligible for the office.")
        case "lock_up": return .rejected("The owner cannot sell shares in the first 28 days after the listing.")
        case "blackout": return .rejected("The owner cannot sell shares around the results.")
        case "outside_day_limit": return .rejected("A price can move at most 10% from the last close in a day.")
        case "holder_cap": return .rejected("No outside holder may own more than a fifth of a company.")
        case "value_jump": return .rejected("The company's value can move at most 10% a report.")
        case "invalid_value": return .rejected("That figure is not allowed.")
        case "featured_offer": return .rejected("The featured offer always keeps a limit.")
        case "empty_gift": return .rejected("Add gold, an item or a box.")
        case "invalid_expiry": return .rejected("The last day cannot be in the past.")
        case "invalid_gift_item", "duplicate_gift_item": return .rejected("That item cannot be given: only items sold or won in boxes, never Season Pass rewards.")
        case "invalid_gift_box": return .rejected("That box cannot be given.")
        case "invalid_gift_gold", "invalid_gift_uses": return .rejected("Check the gold and the number of accounts.")
        case "unknown_player": return .rejected("That player no longer exists.")
        case "already_rewarded": return .rejected("This player already got the tester reward.")
        case "unknown_feedback": return .rejected("That feedback is not from this player.")
        case "tester_item_missing": return .rejected("The Tester badge is not in the store catalogue yet.")
        case "invalid_feedback_text": return .rejected("Write at least a few words, up to 2000 characters.")
        case "invalid_feedback_kind": return .rejected("Pick Bug, Idea or Other.")
        case "invalid_screenshot": return .rejected("The screenshot could not be attached. Send without it or try again.")
        case "invalid_office": return .rejected("Check the office name, city and fee.")
        case "own_office": return .rejected("You cannot hire your own office.")
        case "currency_mismatch": return .rejected("This office is paid in another currency.")
        case "already_hired": return .rejected("This office already keeps the books of that company.")
        case "already_rated": return .rejected("You have already rated this accountant.")
        case "too_early": return .rejected("Rate an accountant after a week of working together.")
        case "new_account": return .rejected("Shared deals open after the account is four weeks old.")
        case "already_requested": return .rejected("You already have a request waiting with this company.")
        case "requests_full": return .rejected("This company has as many requests as it can handle. Try again later.")
        case "too_many_requests": return .rejected("You have too many requests waiting. Wait for answers first.")
        case "no_price": return .rejected("This company no longer sells that.")
        case "buyer_short": return .rejected("You do not have the cash for that order.")
        case "own_company": return .rejected("You cannot order from your own company.")
        case "open_contracts": return .rejected("Something is still open with other players. Try again in a moment.")
        case "price_outside_market": return .rejected("That price is far from what the market pays.")
        case "too_many_orders": return .rejected("You have too many open orders. Cancel some first.")
        case "outside_band": return .rejected("That price is outside the range around the company's value.")
        case "too_many": return .rejected("You do not hold that many shares.")
        case "too_small": return .rejected("The company is too small for this.")
        case "invalid_order", "invalid_amount", "invalid_listing", "invalid_application", "invalid_reserve", "invalid_units", "invalid_progress": return .rejected("Check the figures and try again.")
        case "not_reportable", "invalid_event": return .rejected("That cannot be reported.")
        case "start_price_too_low": return .rejected("The starting price is too low.")
        case "not_enough_cash": return .rejected(amount.isEmpty ? "You cannot cover that bid." : "That is \(amount) more than you can bid for now.")
        case "seller_cannot_bid": return .rejected("You cannot bid on your own piece or one listed by a linked account.")
        case "has_bids": return .rejected("Someone has bid, so the listing cannot be taken back.")
        case "already_listed": return .rejected("This is already on offer.")
        case "gift_limit": return .rejected("You have already sent a gift today.")
        case "item_held": return .rejected("Items from a recent App Store purchase can be sent or sold after a week.")
        case "link_account": return .linkAccount
        case "apple_required": return .appleRequired
        case "attest_required", "attest_unknown_key", "attest_replay": return .deviceNotVerified
        case "apple_taken": return .rejected("That Apple ID already has a Magnate account. Sign in with it instead.")
        case "attest_device_full": return .rejected("Two accounts already use this iPhone.")
        case "attest_keys_full": return .rejected("This account has verified too many devices.")
        case "attest_challenge", "attest_known": return .rejected("Device check did not finish. Try again.")
        case "invalid_gift": return .rejected("That piece cannot be sent.")
        case "too_new": return .rejected("Both accounts need to be signed in and a week old.")
        case "challenge_open": return .rejected("You already have a challenge with this friend.")
        case "challenge_limit": return .rejected("Cancel or finish a waiting challenge first.")
        case "not_yours": return .rejected("That is not yours.")
        case "linked_account", "linked_parties", "linked_to_founder": return .rejected("Deals between accounts of the same person are not allowed.")
        case "listing_full": return .rejected("That supplier has no room left.")
        case "not_supplied": return .rejected("This company's trade does not supply that.")
        case "capacity_below_commitments": return .rejected("Capacity cannot go below what is already contracted.")
        case "deal_open": return .rejected("You already have a deal open on this.")
        case "own_listing": return .rejected("You cannot buy your own listing or one from a linked account.")
        case "rent_owed": return .rejected("You still owe rent on an earlier lease.")
        case "already_leased": return .rejected("Someone already rents this home.")
        case "listing_expired": return .rejected("This home is no longer to let.")
        case "implausible_rent_month": return .rejected(key)
        case "eviction_not_allowed": return .rejected("A tenant can only be removed after missed rent.")
        case "insufficient_funds": return .rejected("You do not have the first month\u{2019}s rent.")
        case "not_ready": return .rejected("The work is not finished yet.")
        case "offer_used": return .rejected("You have already made your offer on this.")
        case "offer_not_lower": return .rejected("An offer has to be lower than the asking price.")
        case "offer_too_low": return .rejected("That offer is too far below the asking price.")
        case "too_many_listings": return .rejected("You can have 12 listings at a time.")
        case "invalid_item": return .rejected("This item cannot be listed.")
        case "invalid_price": return .rejected("Check the price.")
        case "price_not_lower": return .rejected("The new price has to be lower than the asking price.")
        case "already_discussing": return .rejected("A price is already on the table.")
        case "invalid_action": return .rejected("That cannot be done now.")
        case "bidding": return .rejected("There is a bidding round. Place a bid.")
        case "closed": return .rejected("Bidding has closed.")
        case "binding": return .rejected("A bid at your price is binding.")
        case "not_the_custom": return .rejected("Homes are not sold that way in this country.")
        case "notice_already_given": return .rejected("You have already given notice.")
        case "warehouse_abroad": return .rejected("Your warehouse is in another country.")
        case "not_friends": return .rejected("Only a friend can be invited as a partner.")
        case "already_partner": return .rejected("That player is a partner already.")
        case "too_many_partners": return .rejected("The company has as many partners as it can have.")
        case "invalid_stake": return .rejected("That share is not allowed: a partner holds 2% to 49%.")
        case "chair_must_lead": return .rejected("You must stay the largest owner, so a partner cannot hold more than you keep.")
        case "reversal_limit": return .rejected("A purchase has already been undone for you this month. Please contact support.")
        case "already_offered": return .rejected("You already have an offer waiting on this company.")
        case "offers_full": return .rejected("This company has as many offers as it can handle. Try again later.")
        case "too_many_offers": return .rejected("You have too many offers waiting. Wait for answers first.")
        case "already_applied": return .rejected("You have already applied to this brand.")
        case "application_lock": return .rejected("This brand turned you down recently. Try again later.")
        case "applicants_full": return .rejected("This brand has as many applicants as it can handle. Try again later.")
        case "too_many_applications": return .rejected("You have too many applications open. Wait for answers first.")
        case "worthless": return .rejected("The company is worth nothing yet, so its shares cannot be priced.")
        case "offer_open": return .rejected("An offer for these shares is already waiting for an answer.")
        case "locked": return .rejected("These shares cannot be sold yet.")
        case "meeting_open": return .rejected("An emergency meeting is already open. Let it finish first.")
        case "agenda_full": return .rejected("The next board meeting is full. Try again after it.")
        case "vote_closed", "already_closed": return .rejected("Voting has closed.")
        case "already_set": return .rejected("That is already how it is set.")
        case "no_partners": return .rejected("There is no board yet: the company has no partners.")
        case "invalid_agenda", "too_many_settings": return .rejected("That cannot be put to the board.")
        case "barred": return .rejected("Your account cannot trade with other players right now.")
        case "in_debt": return .rejected("A refunded purchase left \(amount.isEmpty ? "some" : amount) gold owed. Spending opens again once new gold has covered it.")
        case "weekly_limit": return .rejected(amount == "0" || amount.isEmpty ? "You have bought all the money allowed this week. Try again in a few days." : "This week you can spend \(amount) more gold on money.")
        case "daily_limit": return .rejected("That is all for now. Come back after midnight, real time.")
        case "offer_limit": return .rejected(amount == "week" ? "You have bought this offer as often as it sells this week." : "You have bought this offer as often as it sells today.")
        case "already_owned": return .rejected("You already have this.")
        case "already_bought": return .rejected("You have already bought this.")
        case "already_claimed": return .rejected(StoreWireText.alreadyClaimed)
        case "no_reward": return .rejected(StoreWireText.noReward)
        case "unknown_item", "unknown_product": return .rejected("That is not in the store.")
        case "no_box": return .rejected("You have no box of that kind.")
        case "no_scan": return .rejected("Scan the box first.")
        case "needs_premium": return .rejected("This reward is on the premium track.")
        case "tier_not_reached": return .rejected("This step is not reached yet.")
        case "season_over": return .rejected("That season has ended.")
        case "invalid_receipt", "wrong_app", "mismatch": return .rejected("The App Store could not confirm this purchase.")
        case "wrong_account": return .rejected(StoreWireText.wrongAccount)
        case "sandbox_purchase": return .rejected(StoreWireText.testPurchase)
        case "invalid_request", "too_many_accounts": return .rejected("That did not work. Try again.")
        default:
            if key.hasPrefix("attest_") { return .deviceNotVerified }
            if key.hasPrefix("listing_") { return .rejected("That offer is not available.") }
            if key.hasPrefix("auction_") { return .rejected(AuctionWireText.message(key)) }
            if let text = AssociationWireText.message(key, amount) { return .rejected(text) }
            if let text = ExchangeWireText.message(key) { return .rejected(text) }
            if let text = LateGameWire.message(key) { return .rejected(text) }
        }
        if code == "23514", (message + hint).contains("display_name") { return .nameRejected("Use 2 to 20 letters, numbers and . - _ ' only.") }
        if code == "23505", (message + hint).contains("friendships") { return .requestPending }
        if code == "PGRST116" { return .notFound }
        if status == 401 || code == "bad_jwt" || code == "session_not_found" || code == "refresh_token_not_found"
            || code == "refresh_token_already_used" || message.localizedCaseInsensitiveContains("jwt expired") { return .notSignedIn }
        if status == 400 || status == 422, code == "invalid_credentials" || code == "bad_id_token" || code == "validation_failed" { return .notSignedIn }
        if status == 400, (json["error"] as? String) == "invalid_grant" { return .notSignedIn }
        if status == 404 { return .notFound }
        if status >= 500 { return .busy }
        if status == 0 && body.isEmpty { return .offline }
        if !key.isEmpty { return .rejected(ConflictVoice.voice(serverKey: key, amount: amount, context: .none).text) }
        return .busy
    }

    static func linkFailure(code: String, text: String, provider: SignInProvider) -> OnlineError? {
        let lower: String = text.lowercased()
        if code == "identity_already_exists" || lower.contains("already linked") || lower.contains("already been linked") {
            let mine: Bool = !lower.isEmpty && !lower.contains("another")
            return mine ? .rejected("This \(provider.title) account is already linked to you.") : .identityTaken(provider)
        }
        if code == "email_exists" || lower.contains("email address has already been registered") {
            return .rejected("Another Magnate account already uses the email of this \(provider.title) account. Sign in the way you did before.")
        }
        if code == "manual_linking_disabled" || lower.contains("manual linking") {
            return .rejected("Linking accounts is not switched on for the server yet.")
        }
        if code == "provider_disabled" || lower.contains("provider is not enabled") || lower.contains("unsupported provider") || lower.contains("provider not enabled") {
            return .rejected("\(provider.title) linking is not set up on the server yet. Try again later.")
        }
        if code == "access_denied" || lower.contains("access_denied") || lower.contains("access denied") {
            return .cancelled
        }
        return nil
    }

    static func mapLinkError(status: Int, body: Data, provider: SignInProvider) -> OnlineError {
        let json: [String: Any] = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        let text: String = ((json["msg"] ?? json["message"] ?? json["error_description"] ?? json["error"]) as? String) ?? ""
        let code: String = (json["error_code"] as? String) ?? ""
        return linkFailure(code: code, text: text, provider: provider) ?? mapError(status: status, body: body)
    }

    static func authorizationCode(from callback: URL, provider: SignInProvider) throws -> String {
        var items: [URLQueryItem] = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let fragment = callback.fragment {
            var comps = URLComponents()
            comps.query = fragment
            items += comps.queryItems ?? []
        }
        func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }
        if let code = value("code"), !code.isEmpty { return code }
        let code: String = value("error_code") ?? value("error") ?? ""
        let text: String = value("error_description") ?? ""
        throw linkFailure(code: code, text: text, provider: provider) ?? OnlineError.rejected("Linking did not finish. Try again.")
    }

    static func decodeProfile(_ data: Data) throws -> PlayerProfile { try makeDecoder().decode(PlayerProfile.self, from: data) }
}
