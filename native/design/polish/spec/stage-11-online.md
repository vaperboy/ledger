# Stage 11. Online feel and server

## What the player gets (five lines at most)

- Every online action answers at once: the figure rolls, the card dims with a small pulsing dot, the server confirms a moment later, and a failure rolls back gently with the reason in plain words.
- Other players' bids, trades, listings, offers, votes, notes and news appear without pulling to refresh, with a short live pulse on the row that changed; friends show a presence dot and a typing line.
- One quiet link mark says how the connection is (slow, offline, reconnecting), every online screen says when it last updated, and a retry never doubles a purchase, a bid or a gift.
- Two players reaching for the same thing, a bid arriving at the close, an offer that expired, a seller who delists while you pay, two phones on one account and clocks that disagree each have one server rule and one sentence the loser reads.
- The owner gets new server files (four migrations, four SQL tests) to review and apply by hand; nothing here is applied or tested from this machine.

## Decisions this stage carries out (copy the Chosen lines from PLAN.md verbatim)

This stage is added after the plan of record. It carries no numbered decision of `PLAN.md` and changes none. It carries out the owner's instruction of 30 Nov 2026: "add a stage that makes online play feel instant and smooth between players, and includes the server work (written as new migration and edge-function files for the owner to apply; they are never applied from here and cannot be tested here)". It follows decisions 2.4 (no flying coins, receipts or ink: a pending write never moves anything across the screen, only figures roll), 3.1 (no engine call or decode in a `body`), 5.1 (every result of a player action that needs no answer is a toast), 10.1 (loading is `MBSkeletonCard`, empty is `MBEmptyState`, locked is `MBLockedCard`) and 10.2 (accessibility parity).

Findings that shaped the stage (all read in the code on 30 Nov 2026):

- Every call goes through one choke point, `SupabaseOnlineService.exchange` (`Core/Online/SupabaseOnlineService.swift:282`), with a fixed 20 s timeout (`SupabaseWire.request`, `SupabaseWire.swift:78`) and no retry. `SupabaseWire.mapError` returns `.offline` for every failure it does not know, including a 500, a 429 and a body that does not decode (`SupabaseWire.swift:224`, and `decode` at `SupabaseOnlineService.swift:223`). A busy server therefore reads as "Could not reach the server".
- Request keys are made inside each call: `UUID().uuidString` at `SupabaseAuctions.swift:190, 195, 207, 213`. A retry would make a new key and double the action. The server already de-duplicates on a key for the store, the auctions and startup investments (`private.store_request`, `0032_server_wallet.sql:970`; `invest_in_startup` `p_ref`, `0046_startups_open.sql:386`), but not for the marketplace, company sales, exchange orders, friends, gifts or votes.
- There is no Realtime anywhere (no `supabase_realtime` in any migration, no WebSocket in the app). The polls are: auctions every 2 s (`Features/Store/AuctionsApp.swift:48`), the players' exchange every 15 s (`Features/Market/MarketExchangeLive.swift:84`), everything else every 120 s from `OnlineSession.runPresence` (`OnlineSession.swift:437`).
- `OnlineSession.offline` flips in three places only (`OnlineSession.swift:122, 249, 251`) and nothing else reads link quality. The heartbeat answer carries the server clock (`now`, `0017_world_jobs_bots.sql:233`) but `WorldPulse` drops it, so countdowns use the phone clock.
- A marketplace purchase asks the server first and holds the cash afterwards (`Features/Phone/MarketplacePlayers.swift:103-105`): a crash between the two leaves an open deal with no money held.
- Cash lives in the save, not on the server. Settlements are booked per device (`OnlineSession.bookSettlements`, `OnlineSession.swift:484`) and acknowledged afterwards, so two phones reading `pending_settlements` together both credit the same money. The cloud save is a blind upsert (`saveAccountGame`, `SupabaseOnlineService.swift:92`): the last phone to write wins.
- The nine services the owner called mock-backed (supply market, startup market, joint ventures, player deals, exchange positions, associations, store purchases, auctions, marketplace) all have a Supabase client today. Every RPC name the app calls (150, found with `rpcData("...")` and `call("...")`) exists in `supabase/migrations`. What is mock is the fallback behind them: see 11-L. The gap this stage closes is not "no client", it is "no retry, no key, no live feed, no version check".

## Depends on, and what depends on it (stage and package ids)

Depends on (all merged before any 11-x package starts; this stage needs stages 1 to 10):
- Stage 0: `TestHooks`, `TestHookRunner`, `GalleryCatalog`, `FilmTests`, `film-list.txt`, `native/tools/filmstrip.sh`, the `which=proof` and `which=screens` jobs, launch arguments `-showcase`, `-ui-signed-in`, `-ui-open`, `-ui-event`, `-ui-slow`, `-ui-reduce-motion`.
- Stage 1 and 2: `MB` tokens, `MBMotion` and `\.mbMotion` (`reduceMotion`, `lowPower`), `MBRollingFigure`, `MBDeltaLabel`, `MBStatusPill` (`.ok`, `.tight`, `.bad`, `.closed`, `.live`), `MBChip`, `MBPill`, `MBRow`, `mbSheet`, `mbConfirm`, `MBHaptics`/`MBFeel` (`refuse`, `tick`, `dealLost`, `personJoin`), `MBSound`/`MBSoundCue` (`refuse`, `toast`), `MBAmbient` loops (`liveDot`).
- Stage 3: `GameStore` observation (`revision`), `ScreenSummary` (`Core/ScreenSummary.swift`), the one image loader.
- Stage 4 and 5: `MBHeader(home:)`, `MBEventCenter.post(_:)`, `MBToast`, `MBEvent` (fields of DESIGN.md 16.6.1), `GameStore.show/tell` routed to toasts, `MBErrorSheet`.
- Stage 6: `waitsForAnswer` on `PendingAction` (6-N), `AccountSettingsGroup`.
- Stage 7 and 8: Group, Boardroom, Startups, Joint ventures, Marketplace, Auctions (`AuctionsSummary`, `AuctionLadder`, `AuctionClock`, 8b-G), the order ticket (7c-K, 8c-C), Friends (8c-K), Player profile (8c-L), World (8c-G, 8c-H), `MBReceipt` (8b-A).
- Stage 9: `MBGoldPill`, the store session screens.
- Stage 10: `MBEmptyState` with its per-screen drawings, `MBLockedCard`, the CI consistency guard (10-F): every file this stage writes must pass it (tokens and components only).

Depended on by: nothing. Stage 11 runs after the stage 10 sign-off (10-H); a TestFlight build after this stage is the owner's call.

Inside this stage: 11-A.1 and 11-C.1 first; the waves are in "Order and parallel work".

## Work packages

Rules for every package:
- Read DESIGN.md sections 6, 7, 8, 9 and 16.0 to 16.2 before starting. Every component, token, curve, haptic and sound is spelled as in DESIGN.md; NEW marks a name this stage creates.
- Code comments say what and why in one or two lines. Never name a stage, package, plan or decision in code or in a commit message.
- No network call, sort, decode or engine call in a `body`. Every screen this stage touches keeps its `ScreenSummary` and is rebuilt in `.task(id:)`; live events only change a revision number.
- Haptics through `MBHaptics.play`, sounds through `MBSound.play`, curves through `MBMotion` names, `@Environment(\.mbMotion)` for Reduce Motion and Low Power. A failed write plays `refuse` once (haptic and sound), never once per retry.
- Wording: every sentence the player reads follows `.claude/skills/writing-for-interfaces/SKILL.md`: say what happened, then what to do; no "Oops", no "Sorry", no dashes, no exclamation marks, no "we"; a figure is named ("The lowest bid is now 1,515"), not "a higher bid". The word list: the player says "offline" (never "disconnected"), "bid" (never "offer" for an auction), "request" for a marketplace buy waiting for the seller, "queued" never: the screen says "Waiting to send".
- One chat system, owner's ruling: every conversation between players (friend messages, haggling, deal and joint-venture talk, gift notes) is drawn only with `MBChatScreen`, `MBChatThread`, `MBChatMessage` (kinds `theirs`, `yours`, `system`, `offer`, `figures`, `payTrack`, `vote`), `MBChatBubble`, `MBChatOfferCard`, `MBChatAnswerCards`, `MBChatComposer` (free text only in a friend thread), `MBChatTyping` and `MBChatHeader`, defined in DESIGN.md by the chat packages. This stage writes the live, optimistic, queued, delivered and typing behaviour against those components and the server table `chat_messages` (0070); it builds no chat screen of its own. If a name or field is missing when the package starts, the agent stops and reports (rule 1 of the README).
- Look: outlined buttons with a shine, never a solid gold fill (DESIGN.md 16.1); the airy zoomed-out scale of DESIGN.md (generous padding, fewer rows per screen); nothing is left behind: each package deletes the code it replaces in the same commit (poll loops, `OnlineWaiting`, per-call `UUID().uuidString` keys, hand-written offline notes), and no shim, adapter or "old path" stays.
- Run `native/tools/parse-check.sh` on every changed app file. Run `cd native/Engine && swift test --filter OnlineLogic` for the pure package (Linux). Local commits only; the lead integrates.
- SQL is written, never run: say so in the commit message body of the package ("not run"). The server files are listed in 11-C and 11-D; the lead gives the owner the list (see "Needed from the lead").

The numbers used everywhere (one table, so no package invents its own):

| Name | Value |
|---|---|
| Read timeout | 8 s |
| Keyed write timeout | 12 s (the server may be working) |
| Read retries | 3 attempts, delays 0.5 s base, doubling, cap 4 s, full jitter (random 0 to the delay) |
| Keyed write retries | 5 attempts, 1 s base, doubling, cap 15 s, full jitter, total budget 45 s |
| `Retry-After` | obeyed when it is 1 to 60 s, otherwise the backoff delay |
| Slow | a reply took over 2.5 s, or 2 replies in a row took over 1.5 s |
| Offline | the path is unsatisfied, or 2 requests in a row failed to connect |
| Reconnect probe | 1, 2, 4, 8, 15, 30 s, then every 30 s, full jitter, foreground only |
| Link toast | the state must hold 1.5 s; at most one link toast per 20 s; "Back online" only after more than 5 s offline |
| Unknown outcome | a keyed write with no answer after its budget stays pending up to 10 min and asks `request_status` with its key every 15 s |
| Offline queue | at most 50 intents, kept in `Application Support`, per account; time to live per kind in 11-E |
| Live cadence, socket up | no poll; a safety refetch every 120 s (60 s on the auctions screen) |
| Live cadence, socket down | auctions open 3 s, market and exchange open 6 s, any other online screen 15 s, background none; Low Power Mode and a constrained path multiply by 3 and 2 |
| Presence | heartbeat every 60 s in the foreground (120 s in Low Power); "online" is last seen under 150 s |
| Clock | skew is the median of the last 5 samples; a skew over 120 s shows the clock note |
| Rollback | the optimistic state stays until the answer; rolled back with `MBMotion.exit` 0.32 s |
| Pulse | a changed row flashes 0.6 s; at most 3 rows per refresh; none while scrolling |

---

### 11-A. OnlineLogic: the pure rules (backoff, link state, clock, queue, overlays, conflict words, live cadence, frames)

- Goal: everything about retrying, queueing, rolling back and wording that can be decided without a network lives in one pure Swift target that runs and is tested on Linux, so the app files are thin.
- Files:
  - Create: `native/Engine/Sources/OnlineLogic/Backoff.swift`, `native/Engine/Sources/OnlineLogic/LinkMachine.swift`, `native/Engine/Sources/OnlineLogic/ClockSkew.swift`, `native/Engine/Sources/OnlineLogic/RequestKey.swift`, `native/Engine/Sources/OnlineLogic/WriteQueue.swift`, `native/Engine/Sources/OnlineLogic/OverlayLedger.swift`, `native/Engine/Sources/OnlineLogic/ConflictVoice.swift`, `native/Engine/Sources/OnlineLogic/LiveCadence.swift`, `native/Engine/Sources/OnlineLogic/RealtimeFrames.swift`, `native/Engine/Tests/LedgerTests/OnlineLogicBackoffTests.swift`, `native/Engine/Tests/LedgerTests/OnlineLogicLinkTests.swift`, `native/Engine/Tests/LedgerTests/OnlineLogicClockTests.swift`, `native/Engine/Tests/LedgerTests/OnlineLogicQueueTests.swift`, `native/Engine/Tests/LedgerTests/OnlineLogicOverlayTests.swift`, `native/Engine/Tests/LedgerTests/OnlineLogicConflictTests.swift`, `native/Engine/Tests/LedgerTests/OnlineLogicCadenceTests.swift`, `native/Engine/Tests/LedgerTests/OnlineLogicFramesTests.swift`
  - Change: `native/Engine/Package.swift`
  - Delete: none
- Split (two agents, one after the other on the same branch; each runs `swift test --filter OnlineLogic` on Linux): `11-A.1` = Build steps 1 to 5; files: `Package.swift`, `Backoff.swift`, `LinkMachine.swift`, `ClockSkew.swift`, `RequestKey.swift` and their four test files; `11-A.2` = Build steps 6 to 10 and every line after Build; files: `WriteQueue.swift`, `OverlayLedger.swift`, `ConflictVoice.swift`, `LiveCadence.swift`, `RealtimeFrames.swift` and their test files.
- Build:
  1. `Package.swift`: add `.target(name: "OnlineLogic")` (no dependencies, Foundation only, so it builds on Linux), add `"OnlineLogic"` to the library product's `targets`, and to the `dependencies` of `.testTarget(name: "LedgerTests", ...)`. The app already links the `LedgerEngine` product, so `import OnlineLogic` works in app files with no `project.yml` change.
  2. `Backoff.swift`: `public struct Backoff: Sendable { public init(base: Double, cap: Double, factor: Double = 2); public func ceiling(attempt: Int) -> Double; public func delay(attempt: Int, random: Double) -> Double }`. `ceiling(attempt:)` is `min(cap, base * pow(factor, Double(attempt)))` (attempt 0 is the first retry); `delay` is `ceiling * random` with `random` in 0...1 (full jitter; the caller passes `Double.random(in: 0...1)`, the tests pass fixed values). Presets: `static let read = Backoff(base: 0.5, cap: 4)`, `static let write = Backoff(base: 1, cap: 15)`, `static let probe = Backoff(base: 1, cap: 30)`.
     `public enum RetryClass: Equatable, Sendable { case retry, retryAfter(Double), fail, auth }` and `public enum RetryPolicy { public static func classify(status: Int?, urlErrorCode: Int?, retryAfter: Double?) -> RetryClass }`: no status and a URL error of timed out (-1001), connection lost (-1005), cannot connect (-1004), not connected (-1009), DNS (-1003) is `.retry`; 408, 425, 500, 502, 503, 504 is `.retry`; 429 is `.retryAfter(retryAfter ?? 0)` when `retryAfter` is 1 to 60, else `.retry`; 401 is `.auth`; every other 4xx is `.fail` (the server decided); 2xx never reaches it. `public static func attempts(keyed: Bool, isRead: Bool) -> Int` returns 3 for a read, 5 for a keyed write, 1 for an unkeyed write. `public static func safeToRepeat(method: String, keyed: Bool, sent: Bool) -> Bool`: GET and HEAD always; a write only when `keyed`, or when the failure came before the request left the phone (`sent == false`).
  3. `LinkMachine.swift`: `public enum LinkQuality: String, Codable, Sendable { case online, slow, offline, reconnecting }`; `public enum LinkObservation: Equatable, Sendable { case reply(seconds: Double), failure(connect: Bool), path(satisfied: Bool, constrained: Bool), probeStarted, foreground, background }`; `public struct LinkMachine: Sendable { public private(set) var quality: LinkQuality; public private(set) var constrained: Bool; public mutating func observe(_ o: LinkObservation) -> LinkQuality }`. Rules (the table "numbers" above): `reply(seconds)` under 1.5 s sets `online` and clears the slow counter; 1.5 to 2.5 s increments the counter, 2 in a row make `slow`; over 2.5 s is `slow` at once; `failure(connect: true)` increments the failure counter, 2 in a row make `offline`, the first one keeps the old state; `failure(connect: false)` (a timeout or 5xx) counts as `slow`, never `offline`; `path(satisfied: false)` is `offline` at once; `path(satisfied: true)` from `offline` is `reconnecting` until a reply arrives; `probeStarted` while `offline` is `reconnecting`; a failed probe returns to `offline`. `background` freezes the machine (observations are ignored until `foreground`, which sets `reconnecting` if the state was `offline`). `public static func probeDelay(failures: Int, random: Double) -> Double` uses `Backoff.probe`.
  4. `ClockSkew.swift`: `public struct ClockSkew: Sendable { public init(); public mutating func sample(serverNow: Double, sentAt: Double, receivedAt: Double); public var offset: Double { get }; public func serverTime(phoneNow: Double) -> Double; public var isOff: Bool { get }; public var minutesOff: Int { get } }`. A sample's offset is `serverNow - (sentAt + receivedAt) / 2` (half the round trip assumed each way); samples with a round trip over 5 s are dropped; `offset` is the median of the last 5 samples (0 with none); `isOff` is `abs(offset) > 120`; `minutesOff` is `Int((abs(offset) / 60).rounded())`.
  5. `RequestKey.swift`: `public enum RequestKey { public static func make() -> String }` returns `"r-" + UUID().uuidString.lowercased()` (38 characters; the server accepts 8 to 64). `public struct Idempotent<Value: Sendable>: Sendable { public let key: String; public let value: Value }` is how a call carries its key: the key is made once where the player acts and travels with the intent through every retry and every replay after a relaunch. Tests: backoff ceilings and jitter bounds (a fixed `random` of 0, 0.5, 1), classification table, link transitions (slow after 2 replies of 2 s, offline after 2 connect failures, `reconnecting` after the path returns, frozen in the background), clock median with an outlier and the 5 s round-trip drop.
  6. `WriteQueue.swift`:
     ```swift
     public struct WriteIntent: Codable, Equatable, Identifiable, Sendable {
         public var id: String            // the request key, made once when the player acted
         public var op: String            // a run_once operation name, e.g. "send_friend_request"
         public var args: [String: JSONScalar]   // flat arguments; JSONScalar is string, number, bool
         public var label: String         // "Friend request to Mira", shown in the waiting list
         public var scope: String         // the overlay key it explains, e.g. "friend:<uuid>"
         public var createdAt: Double
         public var expiresAt: Double     // createdAt + the kind's time to live
         public var attempts: Int
         public var queueable: Bool       // false: needs a live answer, never kept after a relaunch
     }
     public enum JSONScalar: Codable, Equatable, Sendable { case string(String), number(Double), bool(Bool) }
     public enum QueueVerdict: Equatable, Sendable { case sent, retryLater(after: Double), rejected(serverKey: String), expired, dropped }
     public struct WriteQueue: Codable, Equatable, Sendable {
         public init(capacity: Int = 50)
         public private(set) var items: [WriteIntent]
         public mutating func enqueue(_ i: WriteIntent) -> Bool        // false when full or the key already exists
         public func next(now: Double) -> WriteIntent?                 // the oldest intent that is not backing off
         public mutating func settle(_ id: String, _ v: QueueVerdict, now: Double, random: Double)
         public mutating func prune(now: Double) -> [WriteIntent]      // expired intents, returned so the screen can say so
         public func pending(scope: String) -> [WriteIntent]
         public static let timeToLive: [String: Double]               // seconds per op, below
     }
     ```
     Order rule: strict first in, first out; an intent that is backing off blocks only intents with the same `scope`, other scopes go on (so one stuck friend request does not hold a vote). `retryLater` sets `notBefore = now + Backoff.write.delay(attempt: attempts, random:)` and increments `attempts`; after 8 attempts the intent is `dropped`. Only `queueable` intents are written to disk (`Codable` of the whole struct filtered), so a bid, a purchase, an offer, an order or an investment never survives a relaunch. Time to live: `send_friend_request`, `accept_friend_request`, `decline_friend_request`, `cancel_friend_request` 24 h; `send_friend_message` 6 h; `send_friend_gift` 6 h; `cast_ballot`, `cast_venture_vote` until the vote's deadline (the caller sets `expiresAt`); `market_cancel` 1 h; `claim_race_gold`, `claim_friend_goal` 24 h.
  7. `OverlayLedger.swift`: the pending picture of the screen, as values, so a screen can show "what I just did" before the server answers and remove it exactly when the answer comes.
     ```swift
     public struct Overlay: Equatable, Identifiable, Sendable {
         public enum Kind: Equatable, Sendable { case figure(delta: Double), mark(String), insert, remove, hold(Double) }
         public var id: String            // the request key
         public var scope: String         // "auction:<id>", "deal:<id>", "friend:<id>", "vote:<item>", "order:<listing>"
         public var kind: Kind
         public var startedAt: Double
     }
     public struct OverlayLedger: Equatable, Sendable {
         public init()
         public private(set) var all: [Overlay]
         public mutating func begin(_ o: Overlay)
         public mutating func confirm(_ id: String)                  // drops it; the real data now shows the result
         public mutating func rollBack(_ id: String, reason: String) -> RollbackNote?
         public func overlays(scope: String) -> [Overlay]
         public func figureDelta(scope: String) -> Double            // sum of .figure overlays
         public func isPending(scope: String) -> Bool
         public mutating func stale(now: Double, olderThan: Double) -> [Overlay]   // overlays that outlived their budget
     }
     public struct RollbackNote: Equatable, Sendable { public var scope: String; public var reason: String; public var id: String }
     ```
     `begin` ignores an overlay whose id exists. `rollBack` returns nil when the id is unknown (a replayed answer never makes a second toast).
  8. `ConflictVoice.swift`: the one table of what the player reads.
     ```swift
     public enum ConflictContext: Equatable, Sendable { case none, auction(endedSoldToOther: Bool), deal, startupOffer, friend, vote, message, queued }
     public struct Voice: Equatable, Sendable { public var text: String; public var rollBack: Bool; public var refetch: Bool; public var retry: Bool; public var tone: Tone }
     public enum Tone: String, Sendable { case good, warn, bad, info }
     public enum ConflictVoice {
         public static func voice(serverKey: String, amount: String, context: ConflictContext) -> Voice
         public static func transport(_ kind: TransportKind) -> Voice
         public enum TransportKind: Sendable { case offline, timedOut, busy, unknownOutcome, signedOut }
     }
     ```
     The texts are in 11-K step 1 (the table of cases); this step types them in once, with a test that every key of that table returns a non-empty `text` of at most 110 characters with no dash and no exclamation mark, and that `rollBack` is true for every key except `already_leading`, `deal_open`, `already_friends`, `request_pending` and `already_set` (the state already is what the player wanted: the overlay is confirmed, not rolled back).
  9. `LiveCadence.swift`: `public enum LiveTopic: Hashable, Sendable { case auctions, market, exchange, exchangeBook(String), startups, news, world, user(String) }` with `public var wire: String` ("auctions", "exchange:<uuid>", "u:<uuid>"); `public struct LiveEnvironment: Equatable, Sendable { public var socketUp: Bool; public var foreground: Bool; public var lowPower: Bool; public var constrained: Bool; public var screen: LiveScreenKind }` with `public enum LiveScreenKind: Sendable { case auctions, marketOrExchange, other, none }`; `public enum LiveCadence { public static func pollInterval(_ e: LiveEnvironment) -> Double? ; public static func safetyRefetch(_ e: LiveEnvironment) -> Double? ; public static func coalesce(lastRefetch: Double, now: Double) -> Bool }`. `pollInterval` is nil when `socketUp` or not `foreground` or `screen == .none`; otherwise 3, 6 or 15 s times 3 in Low Power Mode times 2 when constrained. `safetyRefetch` is nil when not foreground, else 60 s on `.auctions` and 120 s otherwise (times 3 in Low Power). `coalesce` is true when `now - lastRefetch >= 1.5`. `public enum LiveDiff { public static func changed<ID: Hashable>(old: [ID: Int], new: [ID: Int], limit: Int = 3) -> [ID] }` compares a hash per row id and returns at most `limit` ids that are new or whose hash changed, in `new`'s iteration order given by the caller as an array overload `changed(old:new:order:limit:)`.
  10. `RealtimeFrames.swift`: Phoenix framing for Supabase Realtime (version 1 object frames), no sockets. `public struct PhoenixFrame: Codable, Equatable, Sendable { topic, event, payload: JSONTree, ref: String?, joinRef: String? }` with `JSONTree` a small Codable enum (object, array, string, number, bool, null). `public enum RealtimeFrames`: `join(topic: String, filterTopics: [String], accessToken: String, ref: Int) -> PhoenixFrame` (event `phx_join`, payload `config.postgres_changes = [{event: "INSERT", schema: "public", table: "live_feed", filter: "topic=in.(a,b,c)"}]`, `config.broadcast.self = false`, `config.private = false`, `access_token`); `joinPair(topic:accessToken:ref:)` (a private broadcast channel, `config.private = true`, no postgres changes); `heartbeat(ref:)` (topic `phoenix`, event `heartbeat`); `accessToken(topic:token:ref:)` (event `access_token`); `leave(topic:ref:)`; `typing(topic:from:ref:)` (event `broadcast`, payload `{type: "broadcast", event: "typing", payload: {from}}`); `decode(_ data: Data) -> Incoming` with `enum Incoming: Equatable { case ok(ref), error(ref, String), change(LiveRow), typing(from: String), closed, other }` and `struct LiveRow: Equatable { id: Int, topic: String, kind: String, ref: String }` read from `payload.data.record`. Tests: encode and decode a join, a change record, a reply with `status: "error"`, a heartbeat, and a typing broadcast.
- Beats: none (pure logic).
- Reduce Motion: not applicable.
- Do not: import UIKit, SwiftUI or Network in this target; read the clock inside a function (every function takes `now`); use `Date()` or `Double.random` inside the target; add a dependency.
- Bugs to fix in passing: none.
- Proof: `cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --filter OnlineLogic` prints all eight suites green on Linux (about 2 minutes); `grep -rn "import UIKit\|import SwiftUI\|Date()\|\.random" native/Engine/Sources/OnlineLogic` prints nothing.
- Size: L

---

### 11-B. OnlineLink: one place for the connection, a retrying transport and a quiet mark

- Goal: the app knows one answer to "am I online", every request is timed, retried with jitter and counted, a failure says what happened in plain words, and a small mark in the Home header and on every online screen says so only when it matters.
- Files:
  - Create: `native/App/Ledger/Core/Online/OnlineLink.swift`, `native/App/Ledger/Core/Online/ResilientTransport.swift`, `native/App/Ledger/Design/Components/MBLinkMark.swift`, `native/App/LedgerTests/ResilientTransportTests.swift`, `native/App/LedgerTests/OnlineLinkTests.swift`
  - Change: `native/App/Ledger/Core/Online/OnlineService.swift`, `native/App/Ledger/Core/Online/SupabaseWire.swift`, `native/App/Ledger/Core/Online/SupabaseOnlineService.swift`, `native/App/Ledger/Core/Online/OnlineSession.swift`, `native/App/Ledger/Core/Online/OnlineWiring.swift`, `native/App/Ledger/Design/Components/MBScreen.swift`, `native/App/Ledger/Features/Online/OnlineStates.swift`
  - Delete: none
- Split (two agents, one after the other on the same branch): `11-B.1` = Build steps 1 to 6; files: `OnlineLink.swift`, `ResilientTransport.swift`, `OnlineService.swift`, `SupabaseWire.swift`, `SupabaseOnlineService.swift`, `OnlineSession.swift`, `OnlineWiring.swift`, both test files; `11-B.2` = Build steps 7 to 10 and every line after Build; files: `MBLinkMark.swift`, `MBScreen.swift`, `OnlineStates.swift`.
- Build:
  1. `OnlineLink.swift` (NEW): `@MainActor @Observable final class OnlineLink { static let shared = OnlineLink() }`. Fields: `private(set) var quality: LinkQuality = .online`, `private(set) var constrained = false`, `private(set) var lastOK: Date?`, `private(set) var skew = ClockSkew()`, `private(set) var queueCount = 0`, `private(set) var notice: LinkNotice?` with `struct LinkNotice: Equatable { let id: Int; let text: String; let tone: Tone }`. `@ObservationIgnored private var machine = LinkMachine()`. `func observe(_ o: LinkObservation)` runs `machine.observe`, publishes `quality` only when it changed, and derives the toast (step 5). `func sample(serverNow: Double, sentAt: Date, receivedAt: Date)` feeds `skew`. `var serverNow: Date { Date(timeIntervalSince1970: skew.serverTime(phoneNow: Date().timeIntervalSince1970)) }`. `var isUsable: Bool { quality != .offline }`. `var canWrite: Bool { quality == .online || quality == .slow }`. It owns an `NWPathMonitor` (`import Network`) on a utility queue: each path update becomes `.path(satisfied: path.status == .satisfied, constrained: path.isConstrained || path.isExpensive)` on the main actor. It observes `UIApplication.didBecomeActiveNotification` and `willResignActiveNotification` as `.foreground` and `.background`, and `NSProcessInfoPowerStateDidChange` into `var lowPower`.
  2. The probe: while `quality` is `.offline` or `.reconnecting` and the app is in the foreground, one `Task` calls `func probe() async -> Bool` with `HEAD <projectURL>/auth/v1/health` (header `apikey`, 5 s timeout, no retry) and waits `LinkMachine.probeDelay(failures:, random: .random(in: 0...1))` between tries; a success is `.reply(seconds:)`, a failure `.failure(connect: true)`. The probe stops on success, in the background and when `OnlineSession` is signed out of a server-less service (the mock). Exactly one probe task exists.
  3. `ResilientTransport.swift` (NEW): `struct ResilientTransport: HTTPTransport { init(base: any HTTPTransport = URLSession.shared, link: OnlineLinkSink = .live, sleep: @escaping @Sendable (Double) async -> Void = { try? await Task.sleep(nanoseconds: UInt64($0 * 1e9)) }) ; func send(_ request: URLRequest) async throws -> (Data, Int) }`. `OnlineLinkSink` is a small `Sendable` struct of closures (`observe`, `sample`) so the transport is testable without the main actor. Algorithm: read the headers `X-Ledger-Key` (set by the call site for a keyed write) and `X-Ledger-Class` (`read` or `write`, set by `SupabaseWire.request`); `keyed = request.value(forHTTPHeaderField: "X-Ledger-Key") != nil`; `isRead = method == GET || HEAD || (POST to /rest/v1/rpc/* with X-Ledger-Class: read)`; set `timeoutInterval` to 8 (read) or 12 (write) and strip both private headers before sending; loop up to `RetryPolicy.attempts(keyed:isRead:)`: send, time it, on 2xx `observe(.reply(seconds))`, return; on a status classify with `RetryPolicy.classify`; `.fail` and `.auth` return the response unchanged (the caller maps it); `.retry` and `.retryAfter` wait `Backoff.read/write.delay(attempt:, random: .random(in: 0...1))` (or the `Retry-After` seconds) and loop while the 45 s write budget lasts; on a thrown `URLError` call `observe(.failure(connect: code is a connect error))` and loop only when `RetryPolicy.safeToRepeat`. After the last attempt throw `OnlineError.timedOut` (every attempt timed out), `.busy` (last status 429/503) or `.offline` (could not connect). Also read the `Date` response header and `X-Server-Now` is not used: skew comes from `heartbeat`, `server_now` and `live_since` (step 4).
  4. Skew feed: `SupabaseOnlineService.heartbeat()` decodes `now` (`WorldPulse` gains `var now: Double?`, optional so old servers still decode) and calls `OnlineLink.shared.sample(serverNow:sentAt:receivedAt:)` around the call; the same in the live feed read (11-F) and the device claim (11-C). `WorldPulse` is declared in `OnlineService.swift`.
  5. Toasts and the notice (all in `OnlineLink.observe`): when `quality` changes and the new state has held 1.5 s (a `Task` that checks again), post one event through `MBEventCenter.post(_:)` with `MBEvent(id: "link.<state>", level: .toast, family: .decision, title: "", text: <below>, tone: <below>, feel: nil, sound: .toast)`: `.slow` "Slow connection. Actions may take a moment." tone info; `.offline` "You are offline. Bids and purchases need a connection." tone warn; `.online` after an `.offline` that lasted over 5 s: "Back online." tone good, or "Back online. 2 waiting actions were sent." when the queue sent any; `.reconnecting` posts nothing (the mark shows it). At most one link toast per 20 s (the id is reused so `MBEventCenter` drops a duplicate within 10 s as DESIGN.md 16.6.2 says). No haptic, sound `toast` only (a link change is not a refusal). A clock skew over 120 s posts once per launch: "Your phone's clock is 7 minutes off. Countdowns follow the server." tone info.
  6. Error cases. `OnlineService.swift`: add `case timedOut, busy` to `OnlineError` with `errorDescription` "The server took too long. Check your connection and try again." and "The server is busy. Try again in a moment."; `OnlineError.offline` keeps "Could not reach the server. Check your connection and try again."; grep every `switch` over `OnlineError` (`grep -rn "case .offline" native/App`) and add the two cases where the switch is exhaustive. `SupabaseWire.mapError`: the last line `return .offline` becomes `status >= 500 ? .busy : .rejected(ConflictVoice.voice(serverKey: key, amount: amount, context: .none).text)` when the key is non-empty and unknown to the switch, and `.offline` only when the body is empty and the status is 0; every `case` of the switch stays as it is (the table in 11-K step 1 adds keys, it does not change an existing sentence). `SupabaseOnlineService.decode` throws `OnlineError.busy` for a body that does not decode (the server answered, the shape is wrong) instead of `.offline`. `SupabaseOnlineService.exchange`: `transport.send(req)` failures are no longer wrapped (the transport throws the right `OnlineError`); `rpcData(_ name:, _ params:, key: String? = nil, read: Bool = false)` sets `X-Ledger-Key` and `X-Ledger-Class` through `SupabaseWire.request(..., extra:)`. `OnlineSession.offline` becomes `var offline: Bool { OnlineLink.shared.quality == .offline }` (a computed property; the three assignments at `:122`, `:249`, `:251` are deleted and `connect()` calls `OnlineLink.shared.observe(.reply(seconds: 0))` on success). `OnlineBackend.make()`: `SupabaseOnlineService(..., transport: ResilientTransport())`.
  7. `MBLinkMark.swift` (NEW, `Design/Components/`): `struct MBLinkMark: View` (no parameters) reads `OnlineLink.shared.quality` and `\.mbMotion`. Online: draws nothing (zero size). Otherwise a capsule of height 22, an `MBStatusPill` of the matching state: `.slow` `MBStatusPill(text: "Slow", state: .tight)`, `.offline` `MBStatusPill(text: "Offline", state: .closed)`, `.reconnecting` `MBStatusPill(text: "Reconnecting", state: .live)` (the dot pulses on the `liveDot` loop; static under Reduce Motion and Low Power). Appears and leaves with `cardIn`/`cardOut` on `MBMotion.enter`/`MBMotion.exit` (cross-fade 0.15 s under Reduce Motion). Accessibility: one element, label "Connection: slow", "Connection: offline. It reconnects by itself.", "Connection: reconnecting"; identifier `link-mark`. NEW modifier `func mbOnline(updated: Date?, refresh: (() async -> Void)? = nil) -> some View` (same file) that every online screen applies: it overlays `MBLinkMark` at the top trailing corner of the screen's header area, adds `MBStaleStamp` (11-J) under the header when `updated` is more than 90 s old or the link is not `.online`, and, when `refresh` is given, `.refreshable { await refresh() }` (Reduce Motion safe: the system control).
  8. `MBScreen.swift`: `MBHeader(home:)` shows `MBLinkMark()` immediately left of the gold pill (never when the link is online, so the header is unchanged in the normal case; the header's trailing layout gives it 6 pt gap); `mbScreen(...)` gains no parameter: online screens call `.mbOnline(updated:refresh:)` themselves. The home header shows the mark only for `.offline` and `.reconnecting` (a slow link is not worth the space on Home).
  9. `OnlineStates.swift`: `OnlineWords.friendly(_ error:)` returns `ConflictVoice.transport(...)` text for `OnlineError.offline/.timedOut/.busy` and `OnlineError.errorDescription` otherwise, and `URLError` as before; `OnlineWaiting` is deleted (grep its callers: `OnlineListState` is the only one); `OnlineListState` `.loading` draws `MBSkeletonCard`s itself and, after 8 s without an answer, `MBEmptyState(drawing: .error, title: OnlineWords.loadFailed, actionTitle: "Try again", action: retry)`.
  10. Tests (`LedgerTests`, run by `which=proof`): `ResilientTransportTests` with a scripted `HTTPTransport` (a queue of results) and an injected `sleep` that records delays: a GET that fails twice with 503 then succeeds returns the third answer and recorded two delays within the backoff ceilings; a keyed POST that times out once is repeated with the same `X-Ledger-Key`; an unkeyed POST that fails after sending is not repeated; a 429 with `Retry-After: 3` waits 3 s; a 400 is returned at once; five attempts end in `OnlineError.timedOut`; the private headers are not sent. `OnlineLinkTests`: a `.path(satisfied: false)` makes `quality == .offline`, `.reply(0.2)` after it gives `.online` through `.reconnecting`, a second state change within 20 s posts no second toast (a recording `MBEventCenter` sink).
- Beats: the link mark.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | link goes slow, offline or reconnecting | none | none |
  | 1500 | the state still holds: the mark enters (`cardIn`) and one toast posts | none | `toast` |
  | back online | the mark leaves (`cardOut`), "Back online." toast only if offline over 5 s | none | `toast` |

- Reduce Motion: the mark cross-fades; its dot does not pulse.
- Do not: show a modal for a connection problem; show the mark when the link is online; play a haptic for a link change; read `NWPath` anywhere but `OnlineLink`; retry an unkeyed write after it was sent.
- Bugs to fix in passing: `SupabaseWire.swift:224` and `SupabaseOnlineService.swift:223` (every failure read as offline); `SupabaseWire.swift:78` (one 20 s timeout for everything); `OnlineSession.swift:122, 249, 251` (offline set in three places only); `OnlineWaiting` waits 12 s with a bare spinner.
- Proof: `ResilientTransportTests` and `OnlineLinkTests` green in the `which=proof` job; gallery entries `gallery-s11-link-slow`, `gallery-s11-link-offline`, `gallery-s11-link-reconnecting` (11-M) show the mark in the Home header and on Friends; `grep -rn "NWPathMonitor" native/App/Ledger` prints only `OnlineLink.swift`; `grep -rn "timeoutInterval" native/App/Ledger/Core/Online` prints only `ResilientTransport.swift` and the probe.
- Size: L

---

### 11-C. Server, part one: the live feed and the device lease (migrations 0067 and 0068)

- Goal: a change another player should see becomes one small row that Realtime pushes and a cursor read returns; one phone at a time holds an account's money writes, settlements are reserved to one phone, and the cloud save refuses a blind overwrite.
- Files:
  - Create: `supabase/migrations/0067_live_feed.sql`, `supabase/migrations/0068_device_lease.sql`, `supabase/tests/live_feed.sql`, `supabase/tests/device_lease.sql`
  - Change: none (the workflow list is in "Needed from the lead")
  - Delete: none
- Split (two agents, one after the other; neither can run SQL: each re-reads its file once against `migrations/0001`, `0002`, `0032` for names): `11-C.1` = Build steps 1 to 3 (0067 and its test); `11-C.2` = Build steps 4 to 6 and every line after Build (0068 and its test).
- Existing migrations, highest first, so the numbers are not guessed: 0066_auction_holds, 0064_player_company_sales, 0063_xray_boxes, 0061_player_directory, 0060_exchange_live, 0059_world_auto, 0057_player_groups_fix, 0054_player_franchises, 0053_apple_tokens, 0052_player_groups, 0051_company_backdrop, 0050_competitor_owner_look, 0049_grant_notices, 0048_auctions_open, 0047_market_competitors, 0046_startups_open, 0045_backdrop_use, 0044_admin_app, 0043_supply_open, 0041_event_tiers, 0040_faces, 0039_store_limits, 0038_store_ladder_events ... down to 0001_accounts_profiles (numbers 0042, 0055, 0056, 0058, 0062, 0065 do not exist). New files: 0067, 0068, 0069, 0070. They run in file order in the `sql-tests` job (`for f in supabase/migrations/*.sql`) on plain `postgres:16`, so every use of the `realtime` schema is guarded.
- Build:
  1. `0067_live_feed.sql`, the table and the writer:
     ```sql
     -- One small row per change another player may want to see. Rows carry ids, never figures: the app reads the data through the calls that already decide who may see what.
     create table public.live_feed (
       id bigint generated always as identity primary key,
       topic text not null check (char_length(topic) between 1 and 80),
       kind text not null check (char_length(kind) between 1 and 40),
       ref text not null default '' check (char_length(ref) <= 80),
       at timestamptz not null default now()
     );
     create index live_feed_topic_id on public.live_feed (topic, id);
     create index live_feed_at on public.live_feed (at);
     alter table public.live_feed enable row level security;
     revoke all on public.live_feed from anon, authenticated;
     grant select on public.live_feed to authenticated;
     -- Public topics are open to every signed-in player; "u:<id>" only to that player. Realtime applies this policy to each subscriber.
     create policy live_feed_read on public.live_feed for select to authenticated using (
       topic in ('auctions', 'market', 'exchange', 'startups', 'news', 'world')
       or topic like 'exchange:%'
       or topic = 'u:' || auth.uid()::text);

     create function private.pulse(p_topic text, p_kind text, p_ref text default '') returns void
     language plpgsql security definer set search_path = '' as $$
     declare fid bigint; r text := left(coalesce(p_ref, ''), 80); k text := left(coalesce(p_kind, ''), 40);
     begin
       if p_topic is null or p_topic = 'u:' or k = '' then return; end if;
       -- The same change twice within a second is one row, so a busy market does not flood the feed.
       if exists (select 1 from public.live_feed where topic = p_topic and kind = k and ref = r and at >= now() - interval '1 second') then return; end if;
       insert into public.live_feed (topic, kind, ref) values (p_topic, k, r) returning id into fid;
       if fid % 500 = 0 then delete from public.live_feed where at < now() - interval '2 days'; end if;
     end $$;
     ```
  2. Triggers, in the same file. One trigger function reads the table name and writes the pulses (columns checked against the migrations: `market_listings.seller_id`, `market_offers.buyer_id/seller_id/listing_id`, `auction_bids.auction_id`, `exchange_orders.listing_id`, `exchange_trades.listing_id`, `startup_offers.startup_id`, `startup_investments.startup_id`, `friendships.requester_id/addressee_id`, `friend_gifts.recipient_id`, `settlements.recipient_id`, `company_offers.listing_id/buyer_id`, `company_listings.owner_id`, `venture_votes.item_id`, `venture_invites.invitee_id`, `venture_buybacks.buyer_id/seller_id`, `supply_contracts.buyer_id/supplier_id`):
     ```sql
     create function private.pulse_row() returns trigger language plpgsql security definer set search_path = '' as $$
     declare j jsonb := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end; k text := lower(tg_op);
     begin
       case tg_table_name
         when 'market_listings' then perform private.pulse('market', k, j ->> 'id'); perform private.pulse('u:' || (j ->> 'seller_id'), 'listing', j ->> 'id');
         when 'market_offers' then perform private.pulse('u:' || (j ->> 'seller_id'), 'deal', j ->> 'id'); perform private.pulse('u:' || (j ->> 'buyer_id'), 'deal', j ->> 'id');
         when 'auctions' then perform private.pulse('auctions', k, j ->> 'id');
         when 'auction_bids' then perform private.pulse('auctions', 'bid', j ->> 'auction_id');
         when 'exchange_listings' then perform private.pulse('exchange', k, j ->> 'id');
         when 'exchange_orders' then perform private.pulse('exchange:' || (j ->> 'listing_id'), 'order', j ->> 'id');
         when 'exchange_trades' then perform private.pulse('exchange:' || (j ->> 'listing_id'), 'trade', j ->> 'id'); perform private.pulse('exchange', 'trade', j ->> 'listing_id');
         when 'startups' then perform private.pulse('startups', k, j ->> 'id');
         when 'startup_offers' then perform private.pulse('startups', 'offer', j ->> 'startup_id');
         when 'startup_investments' then perform private.pulse('startups', 'invest', j ->> 'startup_id');
         when 'friendships' then perform private.pulse('u:' || (j ->> 'requester_id'), 'friends', j ->> 'id'); perform private.pulse('u:' || (j ->> 'addressee_id'), 'friends', j ->> 'id');
         when 'friend_gifts' then perform private.pulse('u:' || (j ->> 'recipient_id'), 'gift', j ->> 'id');
         when 'settlements' then perform private.pulse('u:' || (j ->> 'recipient_id'), 'settlement', j ->> 'id');
         when 'company_listings' then perform private.pulse('market', 'company', j ->> 'id');
         when 'company_offers' then
           perform private.pulse('u:' || (j ->> 'buyer_id'), 'deal', j ->> 'id');
           perform private.pulse('u:' || (select l.owner_id::text from public.company_listings l where l.id = (j ->> 'listing_id')::uuid), 'deal', j ->> 'id');
         when 'venture_votes' then
           perform private.pulse('u:' || p.member_id::text, 'vote', j ->> 'item_id')
             from public.venture_items i join public.venture_meetings m on m.id = i.meeting_id join public.venture_partners p on p.venture_id = m.venture_id
            where i.id = (j ->> 'item_id')::uuid;
         when 'venture_invites' then perform private.pulse('u:' || (j ->> 'invitee_id'), 'venture', j ->> 'id');
         when 'venture_buybacks' then perform private.pulse('u:' || (j ->> 'buyer_id'), 'venture', j ->> 'id'); perform private.pulse('u:' || (j ->> 'seller_id'), 'venture', j ->> 'id');
         when 'supply_contracts' then perform private.pulse('u:' || (j ->> 'buyer_id'), 'supply', j ->> 'id'); perform private.pulse('u:' || (j ->> 'supplier_id'), 'supply', j ->> 'id');
         when 'elections' then perform private.pulse('world', 'election', j ->> 'id');
         when 'election_ballots' then perform private.pulse('world', 'ballot', j ->> 'election_id');
         when 'world_rules' then perform private.pulse('world', 'rule', j ->> 'key');
         when 'country_policy' then perform private.pulse('world', 'policy', j ->> 'country_code');
         when 'player_events' then perform private.pulse('news', 'event', j ->> 'id');
         else null;
       end case;
       return null;
     end $$;

     do $$
     declare t text;
     begin
       foreach t in array array['market_listings', 'market_offers', 'auctions', 'auction_bids', 'exchange_listings', 'exchange_orders', 'exchange_trades', 'startups',
                                'startup_offers', 'startup_investments', 'friendships', 'friend_gifts', 'settlements', 'company_listings', 'company_offers', 'venture_votes',
                                'venture_invites', 'venture_buybacks', 'supply_contracts', 'elections', 'election_ballots', 'world_rules', 'country_policy', 'player_events'] loop
         execute format('drop trigger if exists %I on public.%I', t || '_pulse', t);
         execute format('create trigger %I after insert or update or delete on public.%I for each row execute function private.pulse_row()', t || '_pulse', t);
       end loop;
     end $$;
     ```
  3. The cursor read, the publication and the grants (same file), then `supabase/tests/live_feed.sql`:
     ```sql
     create function public.live_since(p_after bigint default null, p_topics text[] default null) returns jsonb
     language plpgsql stable security definer set search_path = '' as $$
     declare uid uuid := private.require_player(); want text[]; rows jsonb; last bigint; oldest bigint;
     begin
       select coalesce(array_agg(t), '{}') into want from unnest(coalesce(p_topics, array['auctions', 'market', 'exchange', 'startups', 'news', 'world'])) t
        where t in ('auctions', 'market', 'exchange', 'startups', 'news', 'world') or t like 'exchange:%';
       want := want || array['u:' || uid::text];
       if p_after is null then
         return jsonb_build_object('cursor', coalesce((select max(id) from public.live_feed), 0), 'events', '[]'::jsonb, 'reset', false, 'now', extract(epoch from now()));
       end if;
       select min(id) into oldest from public.live_feed;
       select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'topic', f.topic, 'kind', f.kind, 'ref', f.ref) order by f.id), '[]'::jsonb), coalesce(max(f.id), p_after)
         into rows, last from (select * from public.live_feed where id > p_after and topic = any (want) order by id limit 200) f;
       -- Rows the feed no longer holds may have been missed: the app refetches everything on "reset".
       return jsonb_build_object('cursor', last, 'events', rows, 'reset', oldest is not null and p_after < oldest - 1 and p_after > 0, 'now', extract(epoch from now()));
     end $$;
     revoke execute on function public.live_since(bigint, text[]) from public, anon;
     grant execute on function public.live_since(bigint, text[]) to authenticated;
     do $$ begin
       if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
          and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'live_feed') then
         alter publication supabase_realtime add table public.live_feed;
       end if;
     end $$;
     ```
     `supabase/tests/live_feed.sql` (the style of `tests/auctions_open.sql`: `pg_temp.as_user`, `pg_temp.expect_error`, `pg_temp.mk_player`, `do $$ ... raise exception`): players a, b, c. (1) as a: `c0 := (public.live_since(null) ->> 'cursor')::bigint`; `public.send_friend_request(b)`; as b: `live_since(c0)` has one event of kind `friends` on topic `u:<b>`, as c: none, signed out: `expect_error('select public.live_since(null)', 'not_signed_in')`. (2) `private.pulse('auctions','test','x')` twice in one transaction leaves one row (the one-second rule); as c the event shows for a public topic. (3) with `set local role authenticated` and claims of c, `select count(*) from public.live_feed where topic = 'u:' || b::text` is 0 and a public topic count is above 0 (the policy); `reset role`. (4) `reset`: delete all rows older than the newest three, call with a cursor below the oldest: `reset` is true. (5) `has_function_privilege('anon', 'public.live_since(bigint,text[])', 'execute')` is false. Untested: this file has never run; the owner runs the workflow (`supabase-migrate`, `apply: no`) first.
  4. `0068_device_lease.sql`, the lease:
     ```sql
     -- One phone at a time may spend an account's money: the lease is renewed by every money write and by the heartbeat, and lapses after 120 s of silence.
     create table public.device_leases (
       user_id uuid primary key references public.profiles (id) on delete cascade,
       device_id text not null check (char_length(device_id) between 8 and 200),
       epoch bigint not null default 1,
       leased_at timestamptz not null default now(),
       renewed_at timestamptz not null default now()
     );
     alter table public.device_leases enable row level security;
     revoke all on public.device_leases from anon, authenticated;

     create function private.require_lease(uid uuid, p_device text) returns void
     language plpgsql security definer set search_path = '' as $$
     declare l public.device_leases;
     begin
       if p_device is null then return; end if;   -- a build from before the lease: allowed until it is retired
       if char_length(p_device) not between 8 and 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
       select * into l from public.device_leases where user_id = uid for update;
       if not found then
         insert into public.device_leases (user_id, device_id) values (uid, p_device) on conflict (user_id) do nothing;
         return;
       end if;
       if l.device_id = p_device then
         if l.renewed_at < now() - interval '20 seconds' then update public.device_leases set renewed_at = now() where user_id = uid; end if;
         return;
       end if;
       if l.renewed_at > now() - interval '120 seconds' then raise exception 'other_device' using errcode = 'P0001'; end if;
       update public.device_leases set device_id = p_device, epoch = epoch + 1, leased_at = now(), renewed_at = now() where user_id = uid;
     end $$;

     create function public.claim_device(p_device text, p_takeover boolean default false) returns jsonb
     language plpgsql security definer set search_path = '' as $$
     declare uid uuid := private.require_player(); l public.device_leases;
     begin
       if p_device is null or char_length(p_device) not between 8 and 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
       select * into l from public.device_leases where user_id = uid for update;
       if not found then
         insert into public.device_leases (user_id, device_id) values (uid, p_device) returning * into l;
       elsif l.device_id <> p_device and (p_takeover or l.renewed_at <= now() - interval '120 seconds') then
         update public.device_leases set device_id = p_device, epoch = epoch + 1, leased_at = now(), renewed_at = now() where user_id = uid returning * into l;
       elsif l.device_id = p_device then
         update public.device_leases set renewed_at = now() where user_id = uid returning * into l;
       end if;
       return jsonb_build_object('holder', case when l.device_id = p_device then 'me' else 'other' end, 'epoch', l.epoch,
                                 'since', extract(epoch from l.leased_at), 'idleSeconds', extract(epoch from (now() - l.renewed_at)), 'now', extract(epoch from now()));
     end $$;
     ```
  5. Same file, the save and the settlements:
     ```sql
     alter table public.save_blobs add column if not exists rev bigint not null default 0;

     create function public.save_game(p_slot int, p_payload text, p_expect bigint default null, p_force boolean default false, p_device text default null) returns jsonb
     language plpgsql security definer set search_path = '' as $$
     declare uid uuid := private.require_player(); cur public.save_blobs;
     begin
       if p_slot is null or p_slot not between 0 and 9 or p_payload is null or char_length(p_payload) > 8000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
       perform private.require_lease(uid, p_device);
       select * into cur from public.save_blobs where user_id = uid and slot = p_slot for update;
       if not found then
         insert into public.save_blobs (user_id, slot, payload, version, updated_at, rev) values (uid, p_slot, p_payload, 1, now(), 1);
         return jsonb_build_object('rev', 1);
       end if;
       if not p_force and coalesce(p_expect, 0) <> cur.rev then raise exception 'save_conflict' using errcode = 'P0001'; end if;
       update public.save_blobs set payload = p_payload, updated_at = now(), rev = cur.rev + 1 where user_id = uid and slot = p_slot;
       return jsonb_build_object('rev', cur.rev + 1);
     end $$;
     create function public.save_rev(p_slot int default 0) returns bigint language sql stable security definer set search_path = '' as $$
       select coalesce((select rev from public.save_blobs where user_id = private.require_player() and slot = p_slot), 0);
     $$;

     -- Settlements are reserved to the phone that reads them for 5 minutes, so two phones cannot book the same money.
     alter table public.settlements add column if not exists reserved_by text, add column if not exists reserved_until timestamptz;
     create function public.reserve_settlements(p_device text) returns jsonb
     language plpgsql security definer set search_path = '' as $$
     declare uid uuid := private.require_player(); rows jsonb;
     begin
       if p_device is null or char_length(p_device) not between 8 and 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
       with picked as (
         select id from public.settlements where recipient_id = uid and claimed_at is null
            and (reserved_until is null or reserved_until < now() or reserved_by = p_device) order by created_at, id limit 200 for update skip locked),
       upd as (
         update public.settlements s set reserved_by = p_device, reserved_until = now() + interval '5 minutes' from picked where s.id = picked.id returning s.*)
       select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'amount', u.amount, 'currency', u.currency, 'kind', u.kind, 'ref', u.ref, 'label', u.label,
                'meta', u.meta, 'createdAt', u.created_at) order by u.created_at, u.id), '[]'::jsonb) into rows from upd u;
       return rows;
     end $$;
     revoke execute on function public.claim_device(text, boolean), public.save_game(int, text, bigint, boolean, text), public.save_rev(int), public.reserve_settlements(text) from public, anon;
     grant execute on function public.claim_device(text, boolean), public.save_game(int, text, bigint, boolean, text), public.save_rev(int), public.reserve_settlements(text) to authenticated;
     ```
     The existing `pending_settlements` and `ack_settlements` stay for builds in the field; the new app uses `reserve_settlements` then `ack_settlements`.
  6. `supabase/tests/device_lease.sql`: (1) `claim_device('device-aaaa1111')` is `holder: me`, epoch 1; the same device again renews; `claim_device('device-bbbb2222')` is `holder: other` and changes nothing; with `p_takeover true` it is `me` and epoch 2; (2) `private.require_lease(a, 'device-aaaa1111')` after the takeover raises `other_device`; after `update public.device_leases set renewed_at = now() - interval '3 minutes'` it succeeds and takes over (epoch 3); a null device never raises; (3) `save_game(0, 'x', null)` creates rev 1; `save_game(0, 'y', 0)` raises `save_conflict`; `save_game(0, 'y', 1)` returns rev 2; `save_game(0, 'z', 0, true)` returns rev 3; (4) `reserve_settlements('device-aaaa1111')` returns two seeded settlements (`private.settle(a, 100, 'USD', 'test', 'r1', 'one')`), a second device gets `[]`, after `update public.settlements set reserved_until = now() - interval '1 minute'` the second device gets both; `ack_settlements` of them makes both devices see `[]`; (5) execute rights of the four functions are denied to `anon`. Untested.
- Beats: none (server).
- Reduce Motion: not applicable.
- Do not: run or apply any SQL; edit an existing migration; put a figure, a name or a price in a `live_feed` row; give `anon` any right; add a trigger to `profiles` (a heartbeat must not write the feed).
- Bugs to fix in passing: `saveAccountGame` last write wins (`SupabaseOnlineService.swift:92`, client change in 11-K); two phones booking the same settlement (`OnlineSession.swift:484`, client change in 11-K).
- Proof: the files exist; `grep -c "^create function" supabase/migrations/0067_live_feed.sql supabase/migrations/0068_device_lease.sql` prints 3 and 5; the owner's `supabase-migrate` run with `apply: no` is green for `live_feed.sql` and `device_lease.sql` (stated plainly: never run from here).
- Size: L

---

### 11-D. Server, part two: run once, versions, chat and presence (migrations 0069 and 0070)

- Goal: every write the player makes can carry one key and be repeated without doing it twice, a stale screen cannot act on terms that changed, a request's outcome can be asked for after a dropped answer, and every conversation lives in one message table with delivery, read and typing.
- Files:
  - Create: `supabase/migrations/0069_write_once.sql`, `supabase/migrations/0070_chat_presence.sql`, `supabase/tests/write_once.sql`, `supabase/tests/chat_presence.sql`
  - Change: none
  - Delete: none
- Split (two agents, one after the other; both read `0027_marketplace.sql` and `0032_server_wallet.sql` first): `11-D.1` = Build steps 1 to 3 (0069 and its test); `11-D.2` = Build steps 4 to 6 and every line after Build (0070 and its test).
- Build:
  1. `0069_write_once.sql`, versions. A `rev` column and a trigger on every table a stale screen can act on; the two JSON builders that send market rows to the app gain `rev` (copied from `0027_marketplace.sql:96-130` with one added key each; the agent opens that file and copies the bodies exactly):
     ```sql
     create function private.bump_rev() returns trigger language plpgsql as $$
     begin new.rev := old.rev + 1; return new; end $$;
     do $$
     declare t text;
     begin
       foreach t in array array['market_listings', 'market_offers', 'company_listings', 'company_offers', 'startup_offers', 'venture_invites', 'venture_buybacks', 'auctions'] loop
         execute format('alter table public.%I add column if not exists rev int not null default 0', t);
         execute format('drop trigger if exists %I on public.%I', t || '_rev', t);
         execute format('create trigger %I before update on public.%I for each row execute function private.bump_rev()', t || '_rev', t);
       end loop;
     end $$;
     -- create or replace private.market_deal_json(o, viewer) and private.market_listing_json(l, viewer): the 0027 bodies with 'rev', o.rev / 'rev', l.rev added to jsonb_build_object.
     create function private.check_expect(a jsonb) returns void language plpgsql security definer set search_path = '' as $$
     declare t text := a #>> '{expect,table}'; cur int;
     begin
       if a -> 'expect' is null then return; end if;
       if t is null or t not in ('market_listings', 'market_offers', 'company_listings', 'company_offers', 'startup_offers', 'venture_invites', 'venture_buybacks', 'auctions') then
         raise exception 'invalid_request' using errcode = 'P0001';
       end if;
       execute format('select rev from public.%I where id = $1', t) into cur using (a #>> '{expect,id}')::uuid;
       if cur is null then raise exception 'gone' using errcode = 'P0001'; end if;
       if cur <> (a #>> '{expect,rev}')::int then raise exception 'changed_meanwhile' using errcode = 'P0001'; end if;
     end $$;
     ```
  2. Same file, the dispatcher. `run_once` wraps an existing write: it checks the phone's lease for money operations, returns the first answer when the key was seen (the existing `public.store_requests` table and `private.store_request`/`store_done` of 0032 are reused, so the 30-day clean-up and the per-minute limit already exist), checks `expect`, then calls the function. Operations that already carry their own key (`place_bid`, `buy_now`, `invest_in_startup`) skip the outer record so the key is stored once.
     ```sql
     create function private.money_ops() returns text[] language sql immutable as $$
       select array['market_buy', 'market_offer', 'market_answer', 'market_respond', 'make_company_offer', 'answer_company_offer', 'place_live_order', 'sign_supply_contract',
                    'buy_startup_offer', 'place_bid', 'buy_now', 'invest_in_startup', 'reply_to_venture_offer', 'reply_to_venture_buyback'] $$;

     create function private.dispatch(p_op text, a jsonb, p_request text) returns jsonb
     language plpgsql security definer set search_path = '' as $$
     declare r jsonb;
     begin
       case p_op
         when 'market_buy' then r := public.market_buy((a ->> 'listing')::uuid);
         when 'market_offer' then r := public.market_offer((a ->> 'listing')::uuid, (a ->> 'price')::numeric);
         when 'market_list' then r := public.market_list(a -> 'item', (a ->> 'price')::numeric, a ->> 'currency');
         when 'market_cancel' then perform public.market_cancel((a ->> 'listing')::uuid);
         when 'market_respond' then r := public.market_respond((a ->> 'deal')::uuid, a ->> 'action', (a ->> 'price')::numeric);
         when 'market_answer' then r := public.market_answer((a ->> 'deal')::uuid, (a ->> 'accept')::boolean);
         when 'market_withdraw' then r := public.market_withdraw((a ->> 'deal')::uuid);
         when 'make_company_offer' then r := public.make_company_offer((a ->> 'listing')::uuid, (a ->> 'price')::numeric, (a ->> 'cash')::numeric);
         when 'answer_company_offer' then r := public.answer_company_offer((a ->> 'offer')::uuid, (a ->> 'accept')::boolean);
         when 'place_live_order' then r := public.place_live_order((a ->> 'listing')::uuid, (a ->> 'side')::public.exchange_side, (a ->> 'shares')::bigint, (a ->> 'price')::numeric, a ->> 'currency', (a ->> 'cash')::numeric);
         when 'cancel_exchange_order' then perform public.cancel_exchange_order((a ->> 'order')::uuid);
         when 'send_friend_request' then perform public.send_friend_request((a ->> 'target')::uuid);
         when 'accept_friend_request' then perform public.accept_friend_request((a ->> 'from')::uuid);
         when 'send_friend_gift' then r := jsonb_build_object('giftID', public.send_friend_gift((a ->> 'to')::uuid, a ->> 'def', (a ->> 'serial')::int));
         when 'claim_race_gold' then r := public.claim_race_gold((a ->> 'week')::int);
         when 'claim_friend_goal' then r := jsonb_build_object('claimed', public.claim_friend_goal((a ->> 'week')::int));
         when 'cast_ballot' then perform public.cast_ballot((a ->> 'election')::uuid, (a ->> 'candidate')::uuid);
         when 'cast_venture_vote' then perform public.cast_venture_vote((a ->> 'item')::uuid, (a ->> 'choice')::public.venture_choice);
         when 'reply_to_venture_offer' then perform public.reply_to_venture_offer((a ->> 'invite')::uuid, (a ->> 'accept')::boolean, a ->> 'currency');
         when 'reply_to_venture_buyback' then perform public.reply_to_venture_buyback((a ->> 'offer')::uuid, (a ->> 'accept')::boolean);
         when 'buy_startup_offer' then r := public.buy_startup_offer((a ->> 'offer')::uuid, a ->> 'currency');
         when 'sign_supply_contract' then r := public.sign_supply_contract(a ->> 'company', a ->> 'line', (a ->> 'listing')::uuid, (a ->> 'units')::int, a ->> 'currency');
         when 'place_bid' then r := public.place_bid((a ->> 'auction')::uuid, (a ->> 'amount')::bigint, (a ->> 'cash')::bigint, p_request);
         when 'buy_now' then r := public.buy_now((a ->> 'auction')::uuid, (a ->> 'cash')::bigint, p_request);
         when 'invest_in_startup' then r := public.invest_in_startup((a ->> 'startup')::uuid, (a ->> 'amount')::numeric, a ->> 'currency', p_request);
         else raise exception 'unknown_action' using errcode = 'P0001';
       end case;
       return case when r is null then '{}'::jsonb when jsonb_typeof(r) = 'object' then r else jsonb_build_object('value', r) end;
     end $$;

     create function public.run_once(p_request text, p_op text, p_args jsonb default '{}'::jsonb, p_device text default null) returns jsonb
     language plpgsql security definer set search_path = '' as $$
     declare uid uuid := private.require_player(); a jsonb := coalesce(p_args, '{}'::jsonb); prev jsonb; out jsonb;
             own boolean := p_op in ('place_bid', 'buy_now', 'invest_in_startup');
     begin
       if p_request is null or char_length(p_request) not between 8 and 64 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
       if p_op = any (private.money_ops()) then perform private.require_lease(uid, p_device); end if;
       if not own then
         prev := private.store_request(uid, p_request, 'once:' || left(p_op, 32), 120, 3000);
         if prev is not null then return prev || jsonb_build_object('replayed', true); end if;
       end if;
       perform private.check_expect(a);
       out := private.dispatch(p_op, a, p_request);
       if not own then perform private.store_done(uid, p_request, 'once:' || left(p_op, 32), out); end if;
       return out;
     end $$;

     create function public.request_status(p_request text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
     declare uid uuid := private.require_player(); r public.store_requests;
     begin
       select * into r from public.store_requests where user_id = uid and request_id = p_request;
       if not found then
         -- startup investments keep their key in their own table
         if exists (select 1 from public.startup_investments where investor_id = uid and ref = p_request) then return jsonb_build_object('done', true, 'kind', 'invest'); end if;
         return jsonb_build_object('done', false);
       end if;
       return jsonb_build_object('done', true, 'kind', r.kind, 'result', r.result);
     end $$;
     revoke execute on function public.run_once(text, text, jsonb, text), public.request_status(text) from public, anon;
     grant execute on function public.run_once(text, text, jsonb, text), public.request_status(text) to authenticated;
     ```
     (`private.startups` ref column: `startup_investments.ref` exists, added in `0046_startups_open.sql:414`; `private.dispatch`, `check_expect`, `money_ops` are not granted to anyone.) A failed call raises, the whole call rolls back, nothing is stored, so the same key can be sent again and runs once the cause is gone.
  3. `supabase/tests/write_once.sql`: (1) as a, `run_once('r-test-00000001', 'send_friend_request', '{"target":"<b>"}')` returns `{}`, the same key again returns `replayed: true`, `select count(*) from public.friendships` is 1; a new key then raises `request_pending`; `request_status` of the first key is `done: true`, of an unseen key `done: false`. (2) a listing and a pending offer inserted directly (`item = '{"id":"i1","kind":"car","title":"Test car"}'`, offer `kind 'buy'`, `status 'pending'`), as the buyer `run_once('r-test-00000002', 'market_withdraw', ... expect {table: market_offers, id, rev: 5})` raises `changed_meanwhile`, with `rev: 0` it succeeds and the offer's `rev` is 1, a repeat of the same key is `replayed`. (3) an unknown operation raises `unknown_action`; a key shorter than 8 characters raises `invalid_request`. (4) after `claim_device` for device X, `run_once(..., 'market_buy', ..., 'device-yyyy2222')` raises `other_device`, and `place_bid` with a null device is not refused by the lease. (5) signed out raises `not_signed_in`; `anon` has no execute right. Untested.
  4. `0070_chat_presence.sql`, the one message table. Threads: `friend:<lo>:<hi>` (two friends, free text allowed), `deal:<market_offers.id>` (buyer and seller), `venture:<ventures.id>` (its partners). A thread key is text so a new kind of talk needs no new table.
     ```sql
     create table public.chat_messages (
       id bigint generated always as identity primary key,
       thread text not null check (char_length(thread) between 8 and 90),
       sender_id uuid references public.profiles (id) on delete set null,   -- null: a system line
       kind text not null check (kind in ('text', 'offer', 'figures', 'payTrack', 'vote', 'system')),
       body text not null default '' check (char_length(body) <= 200),
       data jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object' and pg_column_size(data) <= 2000),
       request_id text check (request_id is null or char_length(request_id) between 8 and 64),
       created_at timestamptz not null default now()
     );
     create unique index chat_messages_once on public.chat_messages (sender_id, request_id) where request_id is not null;
     create index chat_messages_thread on public.chat_messages (thread, id);
     create table public.chat_reads (
       thread text not null, user_id uuid not null references public.profiles (id) on delete cascade,
       delivered_upto bigint not null default 0, read_upto bigint not null default 0, primary key (thread, user_id));
     alter table public.chat_messages enable row level security; alter table public.chat_reads enable row level security;
     revoke all on public.chat_messages, public.chat_reads from anon, authenticated;

     create function private.chat_members(p_thread text) returns uuid[] language plpgsql stable security definer set search_path = '' as $$
     declare k text := split_part(p_thread, ':', 1); r uuid[];
     begin
       if k = 'friend' and p_thread ~ '^friend:[0-9a-f-]{36}:[0-9a-f-]{36}$' then
         r := array[split_part(p_thread, ':', 2)::uuid, split_part(p_thread, ':', 3)::uuid];
         if r[1] >= r[2] or not private.are_friends(r[1], r[2]) or private.is_blocked_between(r[1], r[2]) then return '{}'; end if;
         return r;
       elsif k = 'deal' and p_thread ~ '^deal:[0-9a-f-]{36}$' then
         select array[o.buyer_id, o.seller_id] into r from public.market_offers o where o.id = split_part(p_thread, ':', 2)::uuid;
         return coalesce(r, '{}');
       elsif k = 'venture' and p_thread ~ '^venture:[0-9a-f-]{36}$' then
         select coalesce(array_agg(member_id), '{}') into r from public.venture_partners where venture_id = split_part(p_thread, ':', 2)::uuid;
         return r;
       end if;
       return '{}';
     end $$;

     create function private.message_problem(t text) returns text language plpgsql immutable as $$
     declare flat text := regexp_replace(translate(lower(t), '0134578@$', 'oieatsass'), '[^a-z0-9]', '', 'g'); w text;
     begin
       if t ~ '[[:cntrl:]]' then return 'bad'; end if;
       foreach w in array array['fuck', 'shit', 'cunt', 'nazi', 'bitch', 'whore', 'rape', 'nigg', 'fagg'] loop
         if position(w in flat) > 0 then return 'bad'; end if;
       end loop;
       return null;
     end $$;

     create function public.send_chat(p_thread text, p_kind text, p_body text, p_data jsonb, p_request text) returns jsonb
     language plpgsql security definer set search_path = '' as $$
     declare uid uuid := private.require_player(); m public.chat_messages; b text := btrim(coalesce(p_body, '')); mem uuid[]; u uuid;
     begin
       if p_request is null or char_length(p_request) not between 8 and 64 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
       select * into m from public.chat_messages where sender_id = uid and request_id = p_request;
       if found then return jsonb_build_object('id', m.id, 'at', extract(epoch from m.created_at), 'replayed', true); end if;
       mem := private.chat_members(p_thread);
       if not (uid = any (mem)) then raise exception 'not_your_thread' using errcode = 'P0001'; end if;
       if p_kind not in ('text', 'offer', 'figures', 'payTrack', 'vote') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
       -- Free text only between friends; deals and ventures speak in cards (the money rules stay in their own calls).
       if p_kind = 'text' and split_part(p_thread, ':', 1) <> 'friend' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
       if p_kind = 'text' and (char_length(b) not between 1 and 200 or private.message_problem(b) is not null) then raise exception 'message_rejected' using errcode = 'P0001'; end if;
       if (select count(*) from public.chat_messages where sender_id = uid and created_at > now() - interval '1 minute') >= 20 then raise exception 'rate_limited' using errcode = 'P0001'; end if;
       insert into public.chat_messages (thread, sender_id, kind, body, data, request_id) values (p_thread, uid, p_kind, b, coalesce(p_data, '{}'::jsonb), p_request) returning * into m;
       foreach u in array mem loop
         if u <> uid then perform private.pulse('u:' || u::text, 'chat', p_thread); end if;
       end loop;
       return jsonb_build_object('id', m.id, 'at', extract(epoch from m.created_at));
     end $$;

     create function public.chat_since(p_thread text, p_after bigint default 0, p_limit int default 60) returns jsonb
     language plpgsql security definer set search_path = '' as $$
     declare uid uuid := private.require_player(); rows jsonb; top bigint; other record;
     begin
       if not (uid = any (private.chat_members(p_thread))) then raise exception 'not_your_thread' using errcode = 'P0001'; end if;
       select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'sender', c.sender_id, 'kind', c.kind, 'body', c.body, 'data', c.data, 'at', extract(epoch from c.created_at)) order by c.id), '[]'::jsonb),
              coalesce(max(c.id), 0) into rows, top
         from (select * from public.chat_messages where thread = p_thread and id > coalesce(p_after, 0) order by id limit least(greatest(coalesce(p_limit, 60), 1), 100)) c;
       -- Fetching a message is delivery.
       insert into public.chat_reads (thread, user_id, delivered_upto) values (p_thread, uid, top)
         on conflict (thread, user_id) do update set delivered_upto = greatest(public.chat_reads.delivered_upto, excluded.delivered_upto);
       return jsonb_build_object('messages', rows,
         'theirs', coalesce((select jsonb_object_agg(r.user_id::text, jsonb_build_object('delivered', r.delivered_upto, 'read', r.read_upto)) from public.chat_reads r where r.thread = p_thread and r.user_id <> uid), '{}'::jsonb));
     end $$;

     create function public.chat_read(p_thread text, p_upto bigint) returns void
     language plpgsql security definer set search_path = '' as $$
     declare uid uuid := private.require_player(); u uuid;
     begin
       if not (uid = any (private.chat_members(p_thread))) then raise exception 'not_your_thread' using errcode = 'P0001'; end if;
       insert into public.chat_reads (thread, user_id, delivered_upto, read_upto) values (p_thread, uid, p_upto, p_upto)
         on conflict (thread, user_id) do update set read_upto = greatest(public.chat_reads.read_upto, p_upto), delivered_upto = greatest(public.chat_reads.delivered_upto, p_upto);
       foreach u in array private.chat_members(p_thread) loop
         if u <> uid then perform private.pulse('u:' || u::text, 'chat-read', p_thread); end if;
       end loop;
     end $$;

     create function public.chat_unread() returns jsonb language sql stable security definer set search_path = '' as $$
       select coalesce(jsonb_agg(jsonb_build_object('thread', t.thread, 'count', t.n, 'last', t.last)), '[]'::jsonb) from (
         select c.thread, count(*) as n, max(c.id) as last from public.chat_messages c
          left join public.chat_reads r on r.thread = c.thread and r.user_id = private.require_player()
          where c.sender_id is distinct from private.require_player() and c.id > coalesce(r.read_upto, 0)
            and private.require_player() = any (private.chat_members(c.thread)) group by c.thread order by max(c.id) desc limit 50) t
     $$;
     ```
     Presence (same file): `public.friends_presence()` returns `{now, friends: [{playerID, lastSeen, online}]}` where `online` is `last_seen_at > now() - interval '150 seconds'`, for friends whose `privacy <> 'private'` and who are not blocked (the filter of `friend_activity`, `0016_presence_links_activity.sql:117`). Typing is not stored: it is a Realtime broadcast on the private channel `thread:<key>` and needs a policy on `realtime.messages`, guarded because the plain Postgres of the test job has no such table:
     ```sql
     create function private.may_talk(topic text) returns boolean language sql stable security definer set search_path = '' as $$
       select case when topic ~ '^thread:(friend|deal|venture):[0-9a-f:-]+$' then auth.uid() = any (private.chat_members(substr(topic, 8))) else false end $$;
     do $$ begin
       if to_regclass('realtime.messages') is not null then
         execute 'drop policy if exists chat_listen on realtime.messages';
         execute 'create policy chat_listen on realtime.messages for select to authenticated using (realtime.messages.extension = ''broadcast'' and private.may_talk((select realtime.topic())))';
         execute 'drop policy if exists chat_speak on realtime.messages';
         execute 'create policy chat_speak on realtime.messages for insert to authenticated with check (realtime.messages.extension = ''broadcast'' and private.may_talk((select realtime.topic())))';
       end if;
     end $$;
     ```
     Grants: revoke from `public, anon`, grant to `authenticated` for `send_chat`, `chat_since`, `chat_read`, `chat_unread`, `friends_presence`.
  5. `supabase/tests/chat_presence.sql`: (1) a and b friends (insert an accepted `public.friendships` row); `lo`/`hi` ordered thread; as a, `send_chat(thread, 'text', 'hello', '{}', 'r-chat-0000001')` returns an id, the same key again returns `replayed`, one row; as b, `chat_since(thread, 0)` returns it and `theirs` shows a's delivered 0; `chat_read(thread, id)` then as a `chat_since` shows b `read = id`. (2) a stranger c: `send_chat` and `chat_since` raise `not_your_thread`; after a blocks b both raise. (3) kind `text` on a `deal:<id>` thread raises `invalid_request`; an `offer` card is accepted; a 201-character text raises `message_rejected`; a body containing a denylisted word raises `message_rejected`; the 21st message in a minute raises `rate_limited`. (4) `chat_unread()` for b lists the thread with count 1 before the read and `[]` after. (5) `friends_presence()` shows b online after `update public.profiles set last_seen_at = now()` and offline with `now() - interval '10 minutes'`; a private-profile friend is absent. (6) `private.may_talk('thread:friend:' || lo || ':' || hi)` is true for a, false for c (the policy function the Realtime table would call). Untested.
  6. Account deletion: the new tables reference `profiles` with `on delete cascade` (`chat_reads`) or `set null` (`chat_messages.sender_id`); the data export of `0033_account_delete.sql:205` lists tables by hand and is not changed here. Open point for the owner (see the end): chat text should be in the export; a follow-up edit of `private.acct_rows` calls is needed.
- Beats: none (server).
- Reduce Motion: not applicable.
- Do not: run or apply SQL; edit an existing migration; let `run_once` call a function it does not list; allow free text in a deal or venture thread; store typing; give `anon` any right.
- Bugs to fix in passing: marketplace and company-sale writes have no key, so a repeated tap or retry runs twice or fails with `deal_open` (`MarketplacePlayers.swift:103`); `send_pass_notices` is the only friend message and it is fixed text.
- Proof: the files exist; `grep -c "^create function" supabase/migrations/0069_write_once.sql supabase/migrations/0070_chat_presence.sql` prints 6 and 9 (the two `create or replace` JSON builders are not counted); the owner's `supabase-migrate` run with `apply: no` is green for `write_once.sql` and `chat_presence.sql`; none of the four server files has ever run.
- Size: L

---

### 11-E. The write pipeline: one key, an overlay, a rollback and a short waiting list

- Goal: every online write is made through one pipeline that makes the key once, shows the pending state at once, repeats safely, confirms or rolls back with the reason, and keeps only the cheap writes across a relaunch.
- Files:
  - Create: `native/App/Ledger/Core/Online/OnlineActions.swift`, `native/App/Ledger/Core/Online/WriteQueueStore.swift`, `native/App/Ledger/Core/Online/LiveFeedClient.swift`, `native/App/Ledger/Design/Components/MBPendingMark.swift`, `native/App/LedgerTests/OnlineActionsTests.swift`, `native/Engine/Tests/LedgerTests/RenameHoldTests.swift`
  - Change: `native/App/Ledger/Core/Online/SupabaseOnlineService.swift`, `native/App/Ledger/Core/Online/SupabaseAuctions.swift`, `native/App/Ledger/Core/Online/StoreSession.swift`, `native/App/Ledger/Core/Online/OnlineSession.swift`, `native/Engine/Sources/Businesses/PlayerInventory.swift`, `native/Engine/Sources/Simulation/InventoryActions.swift`
  - Delete: none (the four `UUID().uuidString` keys in `SupabaseAuctions.swift` are deleted inside the file)
- Split (two agents, one after the other): `11-E.1` = Build steps 1 to 6; files: `OnlineActions.swift`, `WriteQueueStore.swift`, `LiveFeedClient.swift`, `SupabaseOnlineService.swift`, `OnlineSession.swift`, `OnlineActionsTests.swift`; `11-E.2` = Build steps 7 to 10 and every line after Build; files: `MBPendingMark.swift`, `SupabaseAuctions.swift`, `StoreSession.swift`, `PlayerInventory.swift`, `InventoryActions.swift`, `RenameHoldTests.swift`.
- Build:
  1. `LiveFeedClient.swift` (NEW): `extension SupabaseOnlineService` with the typed calls of 11-C and 11-D, all through `rpcData`: `runOnce(key: String, op: String, args: [String: Any], device: String) async throws -> RunOnceResult` (`rpcData("run_once", ["p_request": key, "p_op": op, "p_args": args, "p_device": device], key: key)`; `struct RunOnceResult: Decodable { var replayed: Bool?; var raw: JSONValue }` decoded with the generic `JSONValue` the app has), `requestStatus(key:) -> (done: Bool, result: JSONValue?)`, `claimDevice(_ device: String, takeover: Bool) -> DeviceClaim` (`holder`, `epoch`, `idleSeconds`, `now`), `liveSince(after: Int?, topics: [String]) -> LiveBatch` (`cursor`, `events: [LiveEventRow]`, `reset`, `now`), `friendsPresence()`, `sendChat/chatSince/chatRead/chatUnread` (11-H), `saveGame(slot:payload:expect:force:device:)`, `saveRev()`, `reserveSettlements(device:)`. Each decodes with `decode` and feeds the skew (`OnlineLink.shared.sample`) where the answer has `now`. Add the matching requirements to the `OnlineService` protocols only for the ones the mock must answer (`claimDevice`, `reserveSettlements`, `saveGame`): `MockOnlineService` returns holder `me`, an empty list and a stored string (offline play and tests keep working).
  2. `OnlineActions.swift` (NEW): `@MainActor @Observable final class OnlineActions { static let shared }`. Core API:
     ```swift
     struct WriteSpec {
         var op: String                    // a run_once operation
         var args: [String: Any]           // sent as p_args; Codable subset kept for the queue
         var label: String                 // "Bid 1,515 on Brass abacus" (waiting list and accessibility)
         var scope: String                 // overlay scope, e.g. "auction:<id>"
         var overlay: Overlay.Kind?        // what the screen shows at once
         var needsLiveLink: Bool           // money: refused at once when offline, never queued
         var timeToLive: Double?           // queue time to live; nil for a live-only write
         var expect: (table: String, id: String, rev: Int)?   // optimistic lock
     }
     enum WriteResult { case done(RunOnceResult), rolledBack(Voice), pending(key: String) }
     func perform(_ spec: WriteSpec, apply: (() -> Void)? = nil, undo: (() -> Void)? = nil) async -> WriteResult
     ```
     `perform`: (a) makes the key once (`RequestKey.make()`); (b) when `spec.needsLiveLink` and `!OnlineLink.shared.canWrite`, returns `.rolledBack(ConflictVoice.transport(.offline))` at once without any overlay and without queueing (the button's blocked reason shows the same words); (c) `OverlayLedger.begin`, then `apply?()` (the local effect, for example the cash hold), in the same main-actor turn as the tap so the screen answers in the same frame; (d) calls `service.runOnce` through `ResilientTransport` (it repeats with the same key); (e) `.done`: `OverlayLedger.confirm`, return; `replayed == true` confirms with no toast; (f) a server refusal (`OnlineError.rejected`): `ConflictVoice.voice(serverKey:…)`; if `voice.rollBack`: `undo?()`, `OverlayLedger.rollBack`, post one toast through `MBEventCenter` (tone from the voice, haptic `refuse`, sound `refuse`), return `.rolledBack`; if not, confirm; (g) a transport failure after the whole budget: a queueable spec (timeToLive set) is stored in `WriteQueue` and returns `.pending`; a live-only spec stays an overlay in `unknownOutcome` and `requestStatus(key:)` is asked every 15 s for up to 10 min: `done` confirms (and applies the result), 10 minutes without it rolls back with `ConflictVoice.transport(.unknownOutcome)` ("Not confirmed. Check your orders before trying again."); the same key is reused if the player taps again on the same overlay (the button is disabled while its scope is pending).
  3. `device` is `DeviceIdentity.current`; `OnlineActions` calls `claimDevice` at launch, every 60 s with the heartbeat and when a write comes back `other_device` (11-K shows the sheet). It is the only place that knows the device id.
  4. `WriteQueueStore.swift` (NEW): saves the queueable part of `WriteQueue` as JSON at `Application Support/Ledger/online-queue-<accountID>.json` (atomic write, `completeFileProtectionUntilFirstUserAuthentication`), loads at launch after sign-in, drops a file whose account differs from the signed-in one. `OnlineActions.drain()` runs when the link becomes `.online`, at launch, and every 30 s while the queue is not empty: it takes `WriteQueue.next`, calls `runOnce`, settles with `.sent`, `.retryLater` (a transport failure), `.rejected(serverKey)` (a refusal: posts the queued-voice toast naming the label, for example "Friend request to Mira was not sent: you are already friends.") or `.expired` ("Not sent: it waited too long offline." with the label); `prune` runs at launch. `OnlineLink.queueCount` is updated after each change; the Home header and the screens show "Waiting to send: 2" only through `MBLinkMark`'s accessibility value and the chat bubbles' pending state (11-H), never as a modal.
  5. `OnlineSession.swift`: `syncWorld` stops calling `registerDevice` more than once per launch, calls `OnlineActions.shared.drain()` after a successful heartbeat, and `bookSettlements` uses `service.reserveSettlements(device:)` then `acknowledgeSettlements` (a reserved row held by another phone is not returned). `runPresence`'s fixed 120 s sleep is deleted (11-F owns the cadence). `uploadGame` calls `saveGame(slot: 0, payload:, expect: lastSaveRev, force: false, device:)` and stores the returned rev; `save_conflict` posts the chooser of 11-K.
  6. Tests, `OnlineActionsTests` (LedgerTests, a scripted `OnlineService` fake): a write made offline with `needsLiveLink` returns `.rolledBack` without calling the service; a write whose first call times out and second succeeds sends the same key twice; a `replayed` answer posts no toast; a refusal with `rollBack` calls `undo` once and posts one toast; a queueable write survives `WriteQueueStore` save and load; a live-only write is not in the saved file; an unknown outcome confirms when `requestStatus` returns done.
  7. `MBPendingMark.swift` (NEW): `extension View { func mbPending(_ pending: Bool, label: String = "Sending") -> some View }`: while `pending`, opacity 0.62 on `MBMotion.fade` (not the disabled 0.4, so it still reads as the player's own), a 6 pt flat `MB.brassHi` dot at the top trailing corner pulsing on the `liveDot` loop (static under Reduce Motion and Low Power), `.allowsHitTesting(false)` for the controls inside, accessibility value "Sending". Figures that roll while pending are `MBRollingFigure(... feedback: false, flash: .none)`; on rollback they roll back on `MBMotion.roll` and the dot leaves with `MBMotion.exit`.
  8. `SupabaseAuctions.swift`: the four per-call keys (`:190, :195, :207, :213`) are deleted; `placeBid`, `buyNow`, `list`, `cancel` take `key: String` from the caller and `StoreSession.bid/buyNow/list/cancel` go through `OnlineActions.perform` with ops `place_bid`, `buy_now`, and, for list and cancel (kept as their own calls because they have no `run_once` operation), the key is still made by `OnlineActions` and passed down. `StoreSession.bid`: `WriteSpec(op: "place_bid", args: [auction, amount, cash], label: "Bid \(money) on \(title)", scope: "auction:<id>", overlay: .figure(delta:), needsLiveLink: true, timeToLive: nil)`; `apply` sets nothing locally (the server holds the cash); the auctions summary reads `OverlayLedger.figureDelta(scope:)` to roll the displayed current bid to the player's amount (`currentPrice` is `max(server, mine)` while pending). `StoreSession.problem` strings are produced by `ConflictVoice` (the old `message(_:)` is deleted).
  9. Engine: `PlayerInventory.renameHold(_ s: inout GameState, from: String, to: String) -> Bool` (moves the `holdKey` entry; false when `from` is missing or `to` exists) and `GameEngine.renameDealHold(from:to:)` in `InventoryActions.swift`. `RenameHoldTests` (Linux): hold 100 under "r-1", rename to "deal-9", `inventoryHeld(dealID: "deal-9") == 100`, `releaseDealHold` returns it; a missing source returns false.
  10. Delete in the same commit: `StoreSession.message(_:)`, the `runOnce`/`run` problem strings that 11-K replaces, and `OnlineSession.runPresence`'s sleep loop body (replaced by 11-F's call in the same package order: if 11-F has not landed, leave the loop and let 11-F delete it, and say so in the commit).
- Beats: pending and rollback.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | tap: the figure rolls, the card dims 0.62, the dot starts | the control's own (`tick` or `pressMain`) | none |
  | 200 to 800 | the server answers: the dot leaves, the card returns to full | the event's own (`sealThud` for a deal) | the event's own |
  | refused | the figure rolls back (`MBMotion.roll`), the card returns, one toast with the reason | `refuse` | `refuse` |
  | unknown | the dot stays; after 45 s the card reads "Checking" in `caption` | none | none |

- Reduce Motion: figures cross-fade; the dot is static.
- Do not: make a key anywhere but `OnlineActions`; queue a bid, a purchase, an offer, an order, an investment or any write that moves cash; play the success cue before the answer (6-N's `waitsForAnswer` rule); post a toast for a replayed answer; keep the queue file after sign-out.
- Bugs to fix in passing: `SupabaseAuctions.swift:190, 195, 207, 213` (a new key per call: a retry would double); `MarketplacePlayers.swift:103-105` (server first, hold after: fixed in 11-G.2 with the key hold); `GiftSender.send` returning a string error after the item left the cabinet.
- Proof: `OnlineActionsTests` green in `which=proof`; `RenameHoldTests` green on Linux (`swift test --filter RenameHold`); `grep -rn "UUID().uuidString" native/App/Ledger/Core/Online/Supabase*.swift` prints nothing; gallery `gallery-s11-pending` (11-M).
- Size: L

---

### 11-F. The live manager: one socket, a cursor fallback and the live pulse

- Goal: other players' changes appear without refresh through one subscription manager that no screen bypasses, with a battery-safe cadence and a short pulse on the row that changed.
- Files:
  - Create: `native/App/Ledger/Core/Online/OnlineLive.swift`, `native/App/Ledger/Core/Online/RealtimeSocket.swift`, `native/App/Ledger/Design/Motion/MBLivePulse.swift`, `native/App/LedgerTests/OnlineLiveTests.swift`
  - Change: `native/App/Ledger/LedgerApp.swift`, `native/App/Ledger/Core/Online/OnlineSession.swift`, `native/App/Ledger/Features/Store/AuctionsApp.swift`, `native/App/Ledger/Features/Market/MarketExchangeLive.swift`
  - Delete: none
- Split (two agents, one after the other): `11-F.1` = Build steps 1 to 5; files: `OnlineLive.swift`, `RealtimeSocket.swift`, `OnlineLiveTests.swift`; `11-F.2` = Build steps 6 to 9 and every line after Build; files: `MBLivePulse.swift`, `LedgerApp.swift`, `OnlineSession.swift`, `AuctionsApp.swift`, `MarketExchangeLive.swift`.
- Build:
  1. `RealtimeSocket.swift` (NEW): `final class RealtimeSocket` wraps one `URLSessionWebSocketTask` to `wss://<project>.supabase.co/realtime/v1/websocket?apikey=<key>&vsn=1.0.0`. It is the only file that names `URLSessionWebSocketTask` (`grep` proof). API: `connect(token:)`, `join(topics: [LiveTopic])` (one channel named `realtime:live` with the `RealtimeFrames.join` filter for every topic), `joinThread(_ key: String)` / `leaveThread(_:)` (private channels `realtime:thread:<key>` for typing), `sendTyping(thread:from:)`, `updateToken(_:)`, `close()`, and an `AsyncStream<RealtimeEvent>` of `.joined`, `.row(LiveRow)`, `.typing(thread:from:)`, `.closed`. It sends `RealtimeFrames.heartbeat` every 25 s, answers nothing else, and reports `.closed` on any error. No retry logic inside: `OnlineLive` decides.
  2. `OnlineLive.swift` (NEW): `@MainActor @Observable final class OnlineLive { static let shared }`, the single subscription manager. API: `func subscribe(_ topics: Set<LiveTopic>, screen: LiveScreenKind, owner: String, handler: @escaping @MainActor (LiveEvent) -> Void) -> LiveTicket`, `func unsubscribe(_ t: LiveTicket)`, `func typing(thread:) -> Set<String>` (observable: who is typing now), `func announceTyping(thread:)`, `var socketUp: Bool`, `var cursor: Int`. `LiveEvent { topic: LiveTopic; kind: String; ref: String }`. Internals: the union of every ticket's topics (at most 12) is the join filter; when it changes, the manager re-joins (debounced 0.3 s). The player's own `u:<accountID>` topic is always joined while signed in. No screen opens a socket, a poll loop or a `live_since` call itself.
  3. Connection life: `connect` when signed in, in the foreground, `OnlineLink.quality != .offline` and at least one ticket exists; close 20 s after the app resigns active (a short grace for a call or a notification) and when the last ticket goes; reconnect with `Backoff.probe` and full jitter; after 3 failed joins in a row, or a join rejected twice, set `socketDown` and use the cursor fallback for 10 minutes, then try the socket again. On `.joined` and on every reconnect run one catch-up: `liveSince(after: cursor)`; on `reset == true` call every ticket's handler with a `.reset` event so screens refetch fully. A socket row updates `cursor = max(cursor, row.id)`.
  4. Cursor fallback: while `socketUp` is false and `LiveCadence.pollInterval(env)` is non-nil, a single `Task` calls `liveSince(after:topics:)` at that interval with jitter of plus or minus 10 percent; events go to the same handlers; the first call (`after: nil`) only returns the cursor (no history flood). Every handler call is coalesced: per ticket at most one refetch per 1.5 s (`LiveCadence.coalesce`), with the trailing event kept so the last change is never lost. The safety refetch (`safetyRefetch`) calls the handler with `.safety` so a screen reloads even when no event arrived.
  5. Presence of the environment: `LiveEnvironment` is built from `OnlineLink` (`constrained`, `lowPower`), `scenePhase` (from `LedgerApp`) and the top ticket's `screen`; any change recomputes the poll and safety timers. In the background nothing runs except the existing push. Tests, `OnlineLiveTests` (LedgerTests, a fake socket and a fake `liveSince`): two tickets on `auctions` produce one join with one topic; the last unsubscribe closes the socket; three failed joins switch to polling at 3 s on the auctions screen and 15 s elsewhere; a `reset` reaches the handler; two events inside 1.5 s give one refetch with the trailing event; background stops all timers.
  6. `MBLivePulse.swift` (NEW, `Design/Motion/`): `struct MBLivePulse: ViewModifier` and `extension View { func mbLivePulse(_ active: Bool) -> some View }`: on `active` going true, the row's edge shows a 1 pt `MB.brassHi` line, opacity 0 to 1 on `MBMotion.flashIn`, holding 0.2 s, back to 0 on `MBMotion.flashOut` (the `edgeFlash` animation of DESIGN.md 7.2, no glow); figures inside roll through `MBRollingFigure`. Reduce Motion: the row's fill goes to `MB.brassWash` and back over 0.15 s each. No haptic, no sound. Not played while the screen scrolls (`onScrollPhaseChange`), not for more than 3 rows per refetch (`LiveDiff.changed(limit: 3)`), not for a row the player's own pending overlay produced.
  7. `LedgerApp.swift`: the `.task(id: online.isSignedIn && scenePhase == .active) { ... runPresence ... }` becomes `.task(id: online.isSignedIn && scenePhase == .active) { await online.runPresence(store: store) }` where `runPresence` now only runs the heartbeat every 60 s (120 s in Low Power Mode, none in the background), `syncWorld`, and `OnlineActions.drain()`; the world sync is also triggered by `OnlineLive` events on `u:` (`settlement`, `friends`, `gift`, `deal`, `venture`, `supply`, `vote`) and `world`, so a sale or a refund books within a second instead of at the next 120 s tick. `OnlineLive.shared.setScene(_:)` is called from the existing `onChange(of: scenePhase)`.
  8. `AuctionsApp.swift`: delete the 2 s polling `.task` (`:43-49` in the file as stage 8 left it; grep `Task.sleep` and `refreshAuctions`) and subscribe with `.mbLive(topics: [.auctions], screen: .auctions) { event in await session.refreshAuctions() }` (modifier below); the summary rebuild compares the previous and the new rungs (8b-G step 4) and calls `mbLivePulse` on rows `LiveDiff` names. `AuctionClock` reads `OnlineLink.shared.serverNow` (11-K). `MarketExchangeLive.swift`: delete the 15 s loop (`:81-86`) and subscribe `[.exchange, .exchangeBook(listingID)]` for the open listing, `screen: .marketOrExchange`; `refresh` no longer calls `reportValue` from the view poll (move that call to the heartbeat in `OnlineSession.syncWorld`, once per game week, as the file's own comment says it is a hidden side effect).
  9. NEW view modifier (in `OnlineLive.swift`): `func mbLive(topics: Set<LiveTopic>, screen: LiveScreenKind, refresh: @escaping @MainActor () async -> Void) -> some View`: `.task` subscribes on appear and unsubscribes on disappear, runs `refresh` on every coalesced event and once when the link returns to `.online`, and reports `updatedAt` to its screen through `@Binding var updated: Date?`-free state: the modifier stores `lastUpdated` in `OnlineLive.updated[owner]` which `mbOnline(updated:)` reads. Screens never call `Task.sleep` for polling.
- Beats: a changed row.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | an event arrives; the screen refetches (coalesced) | none | none |
  | 150 to 450 | the changed row's edge lights and fades; figures roll | none | none |
  | the player was outbid | the 8b-G beat: `dealLost` | `dealLost` | `dealLost` |

- Reduce Motion: the row tint cross-fades; figures cross-fade.
- Do not: open a second socket or a second poll; refetch inside the handler without the coalesce; poll in the background; pulse more than 3 rows; animate while scrolling.
- Bugs to fix in passing: `AuctionsApp.swift:48` (a 2 s poll that rebuilds every list); `MarketExchangeLive.swift:84` (15 s poll, and `:29-34` a server write from the view's loop); `OnlineSession.swift:437` (one 120 s sleep for everything).
- Proof: `OnlineLiveTests` green in `which=proof`; `grep -rn "URLSessionWebSocketTask" native/App/Ledger` prints only `RealtimeSocket.swift`; `grep -rn "Task.sleep" native/App/Ledger/Features/Store/AuctionsApp.swift native/App/Ledger/Features/Market/MarketExchangeLive.swift native/App/Ledger/Core/Online/OnlineSession.swift` prints nothing; filmstrip `testF110_LiveRow` (11-M). Untested against the real Realtime server: the framing follows Supabase's documented Phoenix protocol and is checked only against the frames in `OnlineLogicFramesTests`.
- Size: L

---

### 11-G. Auctions, exchange and marketplace: instant bids, orders, requests and sales

- Goal: a bid, an order, a purchase request, an offer, a listing and a sale answer in the same frame, confirm or roll back with the reason, and other players' moves show on the lot, the book and the deals without refresh.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Store/AuctionsApp.swift`, `native/App/Ledger/Features/Market/MarketExchangeLive.swift`, `native/App/Ledger/Features/Phone/MarketplacePlayers.swift`, `native/App/Ledger/Features/Phone/MarketplaceListing.swift`, `native/App/Ledger/Features/Phone/MarketplaceApp.swift`, `native/App/Ledger/Core/MarketplaceBridge.swift`, `native/App/Ledger/Features/Companies/CompanySaleSection.swift`, `native/App/Ledger/Features/Companies/CompanySales.swift`
  - Delete: none
- Split (two agents, one after the other): `11-G.1` = Build steps 1 to 4 (Auctions and the exchange); files: `AuctionsApp.swift`, `MarketExchangeLive.swift`, and the order ticket file (grep `OrderTicket`; its file is not named here because 8c-N removed the old `MarketTrade.swift`); `11-G.2` = Build steps 5 to 8 and every line after Build (Marketplace and company sales); files: the other six. Files named by earlier stages may have moved: grep the type (`AuctionsSummary`, `MarketplacePlayersModel`, `MarketDealsView`, `PlayerListingPage`, `BuyerTalkSheet`) and use the file that holds it.
- Build:
  1. Auctions, bid: the Bid button calls `OnlineActions.perform(WriteSpec(op: "place_bid", scope: "auction:<id>", overlay: .figure(delta: amount - current), needsLiveLink: true, ...))` (11-E step 8). While pending: the ladder (`AuctionLadder`) shows the player's rung at the top with `mbPending`, the current bid rolls to the player's amount, the button shows its loading dots and the stepper is disabled. Confirmed: the rung loses the dot. Refused: the rung leaves with `MBMotion.exit`, the price rolls back, one toast from `ConflictVoice` (cases `not_live`, `too_low`, `auction_cash`, `already_leading` in 11-K). Buy now goes through `buy_now` the same way: the lot shows `MBStatusPill(text: "Buying", state: .live)` until the answer, then the 8b-A receipt.
  2. Auctions, others' bids: `.mbLive(topics: [.auctions], screen: .auctions)` (11-F step 8); the lot sheet also refetches on `bid` events whose `ref` is its auction id. A new rung from another player slides in on `MBMotion.enter`; when it takes the lead from the player the 8b-G beat runs. The 120 s anti-snipe extension is shown by `AuctionClock` through the server's `endsAt` only: a clock that grows by 15 s reads "Extended" in `MBStatusPill(.tight)` for 3 s.
  3. Exchange: an order placed from the ticket (7c-K, 8c-C) is `WriteSpec(op: "place_live_order", scope: "order:<listing>", overlay: .insert, needsLiveLink: true, args: listing, side, shares, price, currency, cash)`. The "Orders" list shows the new order dimmed with `mbPending` and the label "Sending" until the answer; the answer's `filled` figure rolls the position (`MBRollingFigure`) and a partial fill reads "40 of 100 shares filled. The rest waits in the book." as the toast text. Cancel is `cancel_exchange_order` (not money, queueable one hour, overlay `.remove` that fades the row to 0.4 until confirmed). Live trades and the book arrive through `.exchangeBook(listingID)`; the 8c-D board rows `mbLivePulse` on `trade` events.
  4. The cash for an order or a bid is read once, at the tap, from `purse` (as today); the server's `p_cash` check (`auction_cash`, `exchange_cash`) is the authority, and its refusal text is the one shown.
  5. Marketplace, buy and offer: replace the order "server first, hold after" (`MarketplacePlayers.swift:103-120`) by "hold first, server second": `apply:` holds the cash under the key (`holdForDeal(dealID: "req-" + key, amount: cost, label: ...)`), then `OnlineActions.perform(WriteSpec(op: "market_buy" or "market_offer", scope: "deal:new:<listing>", overlay: .insert, needsLiveLink: true, expect: (market_listings, id, rev)))`; on `.done` the hold is renamed to the deal id (`renameDealHold(from: "req-" + key, to: deal.id)`, 11-E step 9); on `.rolledBack` `undo:` calls `releaseDealHold(dealID: "req-" + key)` and the money returns at once. The deal row appears in Deals dimmed with the status "Waiting for the seller" (`MBStatusPill(.live)`). A crash between the hold and the answer is safe: `req-<key>` is held, the key is not in the queue (money is never queued), and at the next launch `OnlineActions` asks `requestStatus(key)` for every `req-` hold: done releases nothing and renames to the deal id from the result, not done releases the hold. `MarketplacePlayers.buy`, `offer` lose the `marketWithdraw` compensation path (deleted).
  6. Marketplace, answers: seller `accept`, `decline`, `discuss` (`market_respond`) and buyer `market_answer`, `market_withdraw` go through `perform` with `expect: (market_offers, id, rev)` from the deal JSON (`rev` added in 0069). A stale answer is refused with `changed_meanwhile` and the screen refetches. Haggling words are `MBChatOfferCard` and `MBChatAnswerCards` in the deal thread (`deal:<id>`), written in 11-H; this step only moves the money call.
  7. Marketplace, list and cancel: `market_list` is live-only (the server checks the price band); the listing card appears at the top of Mine with `mbPending`, the item is locked locally (`lockInventory(itemID:, listingID: "req-" + key)`) and renamed on the answer (`PlayerInventory.renameHold` is for money; add `lockInventory`'s rename as `unlockInventory`+`lockInventory` in one `act`, no new engine function); a refusal unlocks. `market_cancel` is queueable (1 hour). The `listings` and `deal` pulses refetch `marketBrowse`/`marketMine`; a listing that another player bought away shows `MBStatusPill(text: "Sold", state: .closed)` with `mbLivePulse`.
  8. Company sales (`CompanySaleSection`, `BuyerTalkSheet`): `make_company_offer` and `answer_company_offer` through `perform` (money, live-only); the buyer's `buyer_cash` hold uses the same "hold first" rule with the key. `company` and `deal` pulses refetch `PlayerDealsStore`; the seller's offers list pulses new rows.
- Beats: a bid (see 11-E) and an incoming offer.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | request or order sent: row appears dimmed with the dot | `pressMain` | none |
  | answer | the dot leaves; the deal row reads "Waiting for the seller" | none | none |
  | other player's offer arrives | the deal row enters with `cardIn` and `mbLivePulse` | `tick` | `toast` |

- Reduce Motion: rows fade in place; no slide.
- Do not: queue any of these writes; let a failed call leave a hold; poll; show "Offline" as a refusal text for a 5xx (it is "The server is busy").
- Bugs to fix in passing: `MarketplacePlayers.swift:103-105` and `:118-120` (hold after the request, with a withdraw on failure); `AuctionsApp.swift:457` (a bid answered by a haptic only; its answer is now the pending rung and the refusal toast); `MarketExchangeLive.swift:29-34` (`reportValue` from the view).
- Proof: `testF111_BidPending` and `testF112_BidRefused` (11-M) under `-ui-net slow` and the harness's refused bid; unit test `OnlineActionsTests` already covers the pipeline; `grep -rn "marketWithdraw" native/App/Ledger/Features/Phone/MarketplacePlayers.swift` shows only the buyer's explicit "Withdraw" button call.
- Size: L

---

### 11-H. Friends, presence and every conversation on the one chat system

- Goal: friend requests, gifts, races and every chat (friend messages, haggling, deal and venture talk, gift notes) answer at once, show who is online and typing, and arrive live; chats are drawn only with the chat components.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Online/FriendsScreen.swift`, `native/App/Ledger/Features/Online/FriendPlayViews.swift`, `native/App/Ledger/Features/Online/PlayerProfileView.swift`, `native/App/Ledger/Features/Online/OnlineKit.swift`, `native/App/Ledger/Core/Online/FriendPlayModel.swift`, `native/App/Ledger/Core/Online/FriendPlayService.swift`
  - Delete: none
- Build:
  1. The thread key: `ChatThreadKey.friend(a, b)` builds `friend:<lo>:<hi>` with the two ids in ascending text order; `.deal(id)` is `deal:<id>`, `.venture(id)` is `venture:<id>` (a small enum in `FriendPlayModel.swift`). The chat screens of the chat packages take a `ChatThreadSource` (protocol, defined by them) that this package implements as `ServerChatThread` over `sendChat`, `chatSince`, `chatRead`, `chatUnread` (11-E step 1).
  2. Sending: the composer's send makes the key, appends an `MBChatMessage(kind: .yours, state: .sending)` to the thread at once (rendered by `MBChatBubble` with `mbPending`), then calls `OnlineActions.perform(WriteSpec(op: nil, ...))` through `sendChat` (chat has its own call, so `WriteSpec` gains `call: (() async throws -> JSONValue)?` replacing `op` when set; the pipeline, key, queue and rollback are the same). A friend message is queueable (6 hours): offline, the bubble stays dimmed with `MBStatusPill(text: "Waiting to send", state: .closed)` under it and sends when the link returns, in order. On `message_rejected` or `not_your_thread` the bubble turns to `MBStatusPill(text: "Not sent", state: .bad)` with a "Try again" and "Delete" pair in `MBChatAnswerCards`; the text is never lost (the one write that does not roll back by disappearing). Delivery states under the last bubble of the player: "Sent" (the server row exists), "Delivered" (`theirs.delivered >= id`), "Read" (`theirs.read >= id`) in `caption` `MB.inkFaint`; a state change cross-fades.
  3. Receiving: the thread subscribes `.user(accountID)` events of kind `chat` and `chat-read` whose `ref` equals its key (`OnlineLive.subscribe`, `screen: .other`); a `chat` event calls `chatSince(after: lastID)` and appends with `MBChatMessage` entering on `MBMotion.enter`; the open thread calls `chatRead` for the newest id 0.5 s after it is visible (and never while the app is in the background). The unread count of the Friends list and of the Home inbox card comes from `chatUnread()`, refetched on `chat` events.
  4. Typing: while the composer holds text, `OnlineLive.announceTyping(thread:)` sends at most one broadcast per 2.5 s on `thread:<key>`; `MBChatTyping` shows while `OnlineLive.typing(thread:)` contains the other player and for 4 s after the last signal; typing is not stored, not queued and not sent from the background. In deal and venture threads there is no free text, so no typing line.
  5. Presence: `PlayerRow` shows the 8 pt `MB.gain` presence dot at the avatar's bottom-right (8c-K) fed by `OnlineLive`-driven `friendsPresence()` every 45 s while a friend list is on screen (never when none is), `online` meaning last seen under 150 s; "Active 5 min ago" text refreshes with the existing 60 s `TimelineView`; the chat header's status line (`MBChatHeader`) reads "Online", "Active 5 min ago" or the date. Presence is read only for friends whose privacy is not private (the server filter); a private friend shows no dot.
  6. Friend requests and answers: `send_friend_request`, `accept_friend_request` through `perform` (queueable 24 h). Send: the row's button becomes `MBStatusPill(text: "Requested", state: .closed)` at once. Accept: the request card leaves with `cardOut` and the friend row enters with `cardIn` at once (the 8c-K beats), then the server answer; refused (`already_friends`, `request_pending`) confirms the state without a toast, `not_found` or `blocked` rolls back with the voice. Decline, cancel and remove use the existing direct calls but through `perform` with `overlay: .remove` (queueable). The `friends` pulse refetches `friends()` (so an accepted request appears on the other phone without a refresh) and posts the 8c-K toast "You and <name> are friends." once.
  7. Gifts: `send_friend_gift` through `perform` (queueable 6 h): the piece leaves the cabinet row at once (`overlay: .remove`), the gift travel of 8c-K runs on the answer, a refusal (`gift_limit`: "You have already sent a gift today.", `invalid_gift`) puts the piece back with the voice. The recipient's `gift` pulse refetches `receivedGifts()` and posts "A gift from <name>." (toast, `rewardRise`). A gift note is one `MBChatMessage(kind: .system)` in the friend thread written by the server's `send_chat` with `kind 'text'` from the sender's note field only when the player typed one; no new call.
  8. Race and shared goal: `claim_race_gold` and `claim_friend_goal` through `perform`; the claim row folds on the answer (8c-K) and the gold pill rolls; `FriendPlayModel.refresh` runs on `friends` and `world` events and every 120 s only as the safety refetch. The podium rows `mbLivePulse` when the order changes.
  9. Delete in the same commit: `FriendsScreen.act(id:call:)`'s direct `await` and its post-action `reload` plus `search` (the pipeline and the `friends` pulse replace them), `GiftSender.send`'s string-returning error path, the `OnlineKit` "seen" text that never refreshes (replaced by the 60 s timeline), and `sendPassNotice` and `passNotices` calls when no screen uses them (grep first).
- Beats: send and receive.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | send: the bubble enters dimmed with the dot | `tick` | none |
  | answer | the dot leaves; "Sent" shows | none | none |
  | 0 (incoming) | their bubble enters on `MBMotion.enter` | none (the open thread) or `tick` (list row) | `toast` only when the thread is closed |
  | typing | `MBChatTyping` dots appear for 4 s | none | none |

- Reduce Motion: bubbles and rows fade; typing dots are static.
- Do not: build a chat screen, bubble, composer or typing line (the chat set owns them); store typing; queue more than the kinds in 11-A step 6; play a sound for a message in an open thread; show a presence dot for a private profile.
- Bugs to fix in passing: `FriendsScreen.swift:44, :55, :204-205` (far errors, system spinner, reload and re-search after each action, already planned in 8c-K; this package removes the remaining direct `act` path); `OnlineKit.swift:46` (seen text stale); `PlayerProfileView.swift:53-54` (report sent with `try?` and "Report sent" shown on failure: the call goes through `perform` and a failure reads "The report was not sent. Try again.").
- Proof: `testF113_FriendLive`, `testF114_ChatSend` (11-M) show the pending bubble and the presence dot; gallery `gallery-s11-chat-pending`; unit tests for the thread key ordering in `OnlineActionsTests` (`friend(a, b) == friend(b, a)`).
- Size: L

---

### 11-I. Votes, shared companies, startups and supply

- Goal: a vote, a ballot, a joint-venture answer, a startup investment, a startup stake and a supply contract answer at once, and other players' votes, offers and orders arrive live.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/JointVenturePartnerShares.swift`, `native/App/Ledger/Features/Companies/JointVentureMeetings.swift`, `native/App/Ledger/Features/Companies/JointVenturePartners.swift`, `native/App/Ledger/Core/Online/JointVentureCoordinator.swift`, `native/App/Ledger/Features/World/OnlineWorldScreens.swift`, `native/App/Ledger/Core/Online/ServerWorldStore.swift`, `native/App/Ledger/Features/Phone/StartupFlows.swift`, `native/App/Ledger/Features/Phone/StartupMarketView.swift`, `native/App/Ledger/Core/Online/StartupMarketService.swift`, `native/App/Ledger/Core/Online/SupabaseStartupMarketService.swift`, `native/App/Ledger/Core/Online/SupabaseSupplyMarketService.swift`, `native/App/Ledger/Features/Companies/SupplierKit.swift`
  - Delete: none
- Build:
  1. Votes: `cast_venture_vote` and `cast_ballot` through `perform` (queueable until the deadline: `expiresAt` is the meeting's `deadline` or the election's `voting_until`). The chosen `MBChip` fills at once (`overlay: .mark("yes")`), the tally rolls by one, the chip carries `mbPending`; a refusal (`vote_closed`: "Voting has closed.", `not_eligible`, `barred`) clears the choice with the voice. The vote that came back `replayed` or an already-cast choice confirms silently. `JointVentureCoordinator.followServer` stops casting votes on its own timer for votes the player already made through the pipeline (it reads the key map in `OverlayLedger`); its direct `castVentureVote` call at `:350` is deleted in favour of `perform`.
  2. Live votes: `JointVentureMeetings` and the board subscribe `.user(accountID)` kind `vote` and `venture` (`screen: .other`); another partner's vote refetches the meeting and the tally row `mbLivePulse`s; the meeting thread (`venture:<id>`) shows each vote as an `MBChatMessage(kind: .vote)` written by the chat packages. Elections: `OnlineElectionScreen` subscribes `.world`; `ballot` events roll the turnout figure; the vote bar the cast removed (`pick` cleared before the call, `OnlineWorldScreens.swift:342`) stays visible with `mbPending` until the answer.
  3. Startups: `invest_in_startup` (already keyed by `p_ref`) through `perform(op: "invest_in_startup")` with the key as `ref`; `StartupMarketStore.invest` no longer makes its own `ref`; pending: the "Your shares" line shows the amount with `mbPending` and the 6-N `waitsForAnswer` cue plays on the answer; `stage_full`, `investor_cap`, `ticket_too_small`, `startup_closed` roll back with the voice. `buy_startup_offer` through `perform` (money, live-only); two buyers reaching for one stake: the second reads "Someone took this stake a moment before you." (11-K). The `startups` pulse refetches `refresh(currency:today:)`; a changed startup row `mbLivePulse`s; its raised-so-far figure rolls.
  4. Supply: `sign_supply_contract` through `perform` (money-like, live-only); `supply` pulses (a contract signed or ended by the other player) refetch `SupplyMarketStore` and `syncWorld`; the supplier row's status pill changes with `mbLivePulse`. Delete the 400 ms sleep at `SupabaseSupplyMarketService.swift:261` (a poll-after-write delay the pulse replaces).
  5. Associations and franchises keep their own screens; their `apply_to_group`, `apply_to_franchise` go through `perform` (live-only, overlay `.insert` of a "Sent" row); answers arrive by `u:` events of kind `supply`/`deal`/`venture` as today's `sync` does, now without the 120 s wait.
  6. Delete in the same commit: the hand-made `ref` in `StartupMarketStore.invest` (`:275`) and the poll-after-write sleep named above.
- Beats: a vote.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | the chip fills, the tally rolls +1, the dot shows | `select` | none |
  | answer | the dot leaves | `sealThud` only when the vote closes the item (as stage 7c says) | `stamp` then |
  | refused | the chip clears, toast "Voting has closed." | `refuse` | `refuse` |

- Reduce Motion: chips cross-fade; the tally cross-fades.
- Do not: cast a vote twice from the coordinator and the screen; queue an investment; show the other partners' choices before the meeting rules allow it (the server decides what `meeting` returns).
- Bugs to fix in passing: `JointVentureCoordinator.swift:350` (a vote repeated on a timer without a key); `OnlineWorldScreens.swift:342` (the vote bar vanishes at the tap); `StartupMarketService.swift:275` (a key made in the store).
- Proof: unit test in `OnlineActionsTests`: a vote key sent twice is applied once with the same result; `testF115_VoteLive` (11-M).
- Size: M

---

### 11-J. Loading, empty, error and stale states for every online screen

- Goal: every online screen has a skeleton while it loads, a designed empty state, an error with a retry in the screen's own words, a "last updated" stamp when its data is old or the link is poor, and pull to refresh.
- Files:
  - Create: `native/App/Ledger/Design/Components/MBStaleStamp.swift`, `native/App/Ledger/Features/Online/OnlineScreenState.swift`
  - Change: the screens in the coverage table, each in its own file (listed there)
  - Delete: none
- Split (two agents, one after the other): `11-J.1` = Build steps 1 to 3 (the two NEW files); `11-J.2` = Build steps 4 to 6 and every line after Build (the screens).
- Build:
  1. `MBStaleStamp.swift`: `struct MBStaleStamp: View { let updated: Date? }`: one `caption` line in `MB.inkFaint`, "Updated just now", "Updated 3 min ago", "Updated 2 h ago", "Not updated yet" (a `TimelineView(.periodic(from: .now, by: 30))`, the wording from `RelativeDateTimeFormatter` in short style); when the link is `.offline` it reads "Showing what you saw 3 min ago." (clarity before brevity); identifier `stale-stamp`. It is shown by `mbOnline(updated:)` only when the data is over 90 s old or the link is not online.
  2. `OnlineScreenState.swift`: `enum OnlineScreenPhase<Value: Equatable>: Equatable { case loading, ready(Value, updated: Date), empty(String), failed(String, stale: Value?, updated: Date?) }` and `struct OnlineScreenBody<Value: Equatable, Content: View>: View` that draws: `.loading` two to three `MBSkeletonCard(kind:)` of the screen's kind; `.empty(text)` `MBEmptyState(drawing:, title: text)`; `.failed(text, stale:, updated:)` the stale content (when any) with `MBStaleStamp` and an inline `MBStatusPill(text: "Could not refresh", state: .tight)` plus the error text and "Try again" when there is no stale content (`MBEmptyState(drawing: .error, title: text, actionTitle: "Try again", action: retry)`); `.ready` the content. Content never disappears when a refresh fails: stale data stays with the stamp (a failed refresh is a caption, not an empty screen). A locked feature stays `MBLockedCard` (stage 10-B). Loading to ready cross-fades on `MBMotion.fade`.
  3. Rules in the file's header comment: skeleton kind matches the real card (`.strip` for rows, `.half` for tiles, `.wide` for lots); the first load shows the skeleton only after 150 ms (a fast answer shows none); a refresh never shows the skeleton; pull to refresh is `.refreshable` through `mbOnline(refresh:)`; empty text is the screen's own sentence from the table; a failed read says what failed ("Could not load auctions.") then the cause ("Check your connection and try again.").
  4. Apply to every screen in the coverage table: wrap the screen's data in `OnlineScreenBody`, move its load into `.mbLive(...)` or a `.task` that sets the phase, apply `.mbOnline(updated:refresh:)`, set the empty text from the table. Where stage 8c, 7c or 10-C already made a designed empty state, keep its text and drawing and only add the phase handling around it.
  5. Delete in the same commit, per screen: hand-written `ProgressView`, `OnlineLoading`, `OnlineWaiting` call sites, `OfflineNote` (replaced by `MBLinkMark`), red stale captions (`ServerWorldGate`'s note at `OnlineWorldScreens.swift:64`), and the per-screen `loaded`/`loadFailed` flags the phase replaces.
  6. Accessibility: a skeleton is one element "Loading"; the stale stamp is read after the screen title; the link mark is read as a status; pull to refresh keeps the system accessibility action.
- Beats: skeleton to content cross-fade 0.15 s; the stamp text changes without animation.
- Reduce Motion: the skeleton pulses (DESIGN.md 6.12), no shimmer.
- Do not: show a spinner; replace stale content with an empty state because a refresh failed; show "Offline" as the empty text.
- Bugs to fix in passing: `ServerWorldGate` loader and red stale note; `FriendPlayGroups` empty until loaded (8c-K added a skeleton; this wires the phase); `PlayerProfileView.swift:186-208` 12 s timer.
- Proof: gallery entries `gallery-s11-state-loading`, `-empty`, `-failed`, `-stale` (11-M) show Friends in each phase; shots `S11-friends-stale`, `S11-auctions-offline`, `S11-market-failed`; `grep -rn "ProgressView" native/App/Ledger/Features/Online native/App/Ledger/Features/Market native/App/Ledger/Features/Store/AuctionsApp.swift` prints nothing.
- Size: L

---

### 11-K. Conflict and fairness: the server rule and the sentence the loser reads

- Goal: each contested case has one server rule (written in 0067 to 0070 or already present) and one sentence on the loser's screen; two phones on one account cannot both spend or both book; clocks do not decide anything.
- Files:
  - Create: `native/App/Ledger/Features/Online/DeviceLeaseSheet.swift`
  - Change: `native/App/Ledger/Core/Online/OnlineSession.swift`, `native/App/Ledger/Core/Online/SupabaseWire.swift`, `native/App/Ledger/Features/Online/AccountSettingsGroup.swift`, `native/App/Ledger/Features/Store/AuctionsApp.swift`
  - Delete: none
- Build:
  1. The case table. `ConflictVoice.voice` returns these exact texts (the rule column is the reason the text is true):

     | Case | Server rule | Server key | Loser reads | Client does |
     |---|---|---|---|---|
     | Two players buy the same auction at buy now | `auction_for_bid` locks the auction row; the first commit ends it; the second finds it not live (`0048_auctions_open.sql:401`) | `not_live` | "Someone bought it a moment before you. You were not charged." (when the refetched auction is sold to another) else "This auction ended before your bid arrived. You were not charged." | rolls back, refetches the lot |
     | Bid at the moment of the close | the bid takes the auction lock before `ends_at <= now()`; the server clock decides; a bid in the last 120 s adds 15 s, at most 12 times | `not_live` | as above | same |
     | Outbid by a bid made at the same time | the lower amount is refused by the lock order | `auction_low` / `too_low` | "Someone bid first. The lowest bid is now {amount}." | rolls back, refetches, keeps the stepper at the new minimum |
     | Bid with cash held elsewhere | `auction_cash_check` counts the player's other leading bids under an advisory lock (`0066_auction_holds.sql`) | `auction_cash` | "Not enough cash, counting what is held in your bids." | rolls back |
     | Already leading | server refuses `already_leading` | `already_leading` | "You already lead this auction." | confirms, no rollback |
     | Two buyers, one marketplace listing | both requests are kept; the seller chooses; the others are closed and refunded (`market_settle`, `0027_marketplace.sql:130`) | notice `market_refund` | "{title} was sold to someone else. Your money is back." | the refund settlement releases the hold; one toast |
     | Seller delists while you pay | `market_cancel` closes every open deal and refunds (`private.market_close_open`); a request after the cancel finds the listing not active | `not_found` / `listing_closed` | "The seller took {title} off the market. Your money is back." | the key hold is released at once (rollback) |
     | Offer or listing expired | listings run 21 days; `private.market_expire` closes deals and refunds | `offer_expired` | "That offer is no longer open." | rolls back |
     | Two buyers, one startup stake | `buy_startup_offer` locks the offer; the first wins | `offer_expired` with context `startupOffer` | "Someone took this stake a moment before you." | rolls back |
     | Stale screen acts on changed terms | `check_expect` compares `rev` (0069) | `changed_meanwhile` | "This changed while you were looking. Check it and try again." | refetches, no rollback needed (nothing was applied) |
     | The row is gone | `check_expect` finds no row | `gone` | "This is no longer available." | rolls back, refetches |
     | Exchange order partly taken | price-time matching in `place_live_order` | answer with `filled` | "{n} of {m} shares filled. The rest waits in the book." | not an error: toast tone info |
     | Gold double spend | gold writes hold `pg_advisory_xact_lock('store:' || uid)` and a key (`0032:970`) | `not_enough_gold` | "You need {amount} more gold." | rolls back |
     | Cash on two phones | the lease: one phone holds money writes for 120 s of silence (0068) | `other_device` | "Ledger is open on another phone. Use this one here to continue." | shows `DeviceLeaseSheet` |
     | Cloud save from two phones | `save_game` compares `rev` (0068) | `save_conflict` | "Another phone saved this game more recently." | shows the chooser (step 3) |
     | The same settlement on two phones | `reserve_settlements` reserves rows to one device for 5 minutes (0068) | none | nothing: the second phone simply receives none | none |
     | Repeat of a finished write | `store_requests` returns the first answer (0069) | `replayed` | nothing | confirms silently |
     | Clocks differ | the server's `now()` decides every deadline; the phone clock only draws countdowns, corrected by `ClockSkew` | none | when over 2 minutes off: "Your phone's clock is {n} minutes off. Countdowns follow the server." (once per launch) | `AuctionClock`, seen text, expiry rings read `OnlineLink.serverNow` |
     | Too many writes | per-minute limit in `store_request`, 20 chat messages a minute | `rate_limited` | "Too many requests. Wait a moment and try again." | rolls back |
     | Queued write no longer valid | the server refuses on replay | any | "{label} was not sent: {reason}." (the reason is the voice text without its first capital) | removes it from the waiting list, one toast |
     | A write that waited too long offline | time to live (11-A step 6) | none | "{label} was not sent. It waited too long offline." | drops it |

  2. `SupabaseWire.mapError`: the new keys `other_device`, `save_conflict`, `changed_meanwhile`, `gone`, `message_rejected`, `not_your_thread` are added to its `switch` as `.rejected(ConflictVoice.voice(...).text)` so every old call site that already shows `OnlineError.rejected` text gets them; the existing keys keep their sentences unless they appear in the table above (then the table's sentence replaces the old one in `ConflictVoice` and the `case` line is deleted from `mapError`, so one sentence has one home).
  3. `DeviceLeaseSheet.swift` (NEW): `mbSheet(item:title: "Open on another phone", detent: .fit)`: `body` text "Ledger is open on another phone. Use this one here to continue.", `MBPrimaryButtonStyle` is not used (no solid gold button): a `MBSecondaryButtonStyle(.regular)` outlined "Use this phone" calling `claimDevice(takeover: true)`, and `MBQuietButtonStyle` "Not now"; while it is open, money controls show the blocked reason "Open on another phone." The save chooser is the same sheet kind with two rows: "Load the newer game" (loads `accountGame()` through the existing account-switch path, 6-A) and "Keep this phone's game" (`saveGame(force: true)`); both with `mbConfirm` because one replaces a game.
  4. `OnlineSession.swift`: `uploadGame` and `bookSettlements` handle `other_device` by pausing both until the lease returns; `signOut` and `clearAccount` clear `lastSaveRev`, the queue file and the overlay ledger.
  5. Clocks: `AuctionClock`, `PlayerProfile` seen text, expiry rings and `StartupMarketStore` week maths read `OnlineLink.shared.serverNow` instead of `Date()`; the clock note is posted from 11-B step 5.
  6. Delete in the same commit: the old sentences replaced by the table in `SupabaseWire.mapError` and `AuctionWireText`, and `StoreSession`'s `offlineText` use for non-offline failures.
- Beats: the lease sheet enters with `sheetIn`; refusals play `refuse` once.
- Reduce Motion: the system sheet fade.
- Do not: refuse a read because of the lease (only money writes); block play offline (the lease applies only online and a missing lease row allows the first phone); use the phone's clock to decide anything the server decides.
- Bugs to fix in passing: `SupabaseOnlineService.swift:92` (blind cloud save); `OnlineSession.swift:484` (two phones book one settlement); `WorldPulse` dropping the server clock.
- Proof: unit tests in `OnlineLogicConflictTests` cover every row's text (11-A); `testF116_LeaseSheet` (11-M) under the harness's `other_device`; shots `S11-lease`, `S11-save-conflict`.
- Size: M

---

### 11-L. Real clients, honest fallbacks: what the mock-backed services still need

- Goal: the nine services the owner named are checked one by one against the code; each keeps its real client, gains the new calls, and loses the silent device fallback while a signed-in player is online; the mocks stay for offline play and tests.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Core/Online/SupabaseSupplyMarketService.swift`, `native/App/Ledger/Core/Online/SupplyMarketService.swift`, `native/App/Ledger/Core/Online/SupabaseStartupMarketService.swift`, `native/App/Ledger/Core/Online/StartupMarketService.swift`, `native/App/Ledger/Core/Online/OnlineWiring.swift`, `native/App/Ledger/Core/Online/AssociationService.swift`, `native/App/Ledger/Core/Online/SupabasePlayerDealsService.swift`, `native/App/Ledger/Core/Online/StoreService.swift`, `native/App/Ledger/Core/Online/JointVentureCoordinator.swift`
  - Delete: none
- Build:
  1. The decision table (read from the code on 30 Nov 2026):

     | Service | Real client today | Gap for play between players | Decision |
     |---|---|---|---|
     | Supply market | `SupabaseSupplyMarketService` (`device` market behind it) | answers from the device market while the first read has not succeeded | keep the client; while signed in and `quality != .offline` show the skeleton, not the device list; contracts through `perform` (11-I) |
     | Startup market | `SupabaseStartupMarketService`, `device` fallback until `isLive` | same; `OnlineDirectoryCache.refresh` attaches the stand-in even with a real server (`OnlineWiring.swift:19`) | same rule; the attach of the stand-in stays only for the offline roster |
     | Joint ventures | `VentureBoardService` on `SupabaseOnlineService` (full) and `ServerJointVentureService` whose methods return nothing by design | none: the empty methods are correct (the board service carries everything) | keep; delete the sample coordinator branch for signed-in players only if grep shows no saved offline sample partners (otherwise keep, documented) |
     | Player deals (company and franchise sales) | `SupabasePlayerDealsService` | no key, no live feed, a failed reverse is retried only at the next sync | route offers through `perform` (11-G.2) and answers through pulses |
     | Exchange positions | `SupabaseOnlineService: ExchangeLiveService`, `OfflineExchangeService` offline | no live book | 11-F and 11-G.1 |
     | Associations | `SupabaseAssociationService`, `MockAssociationService` until `attachBackend` | `isLive` is decided after the first sync, so a first open can show device groups | `AssociationStore.shared` is built with the server service whenever `OnlineBackend.shared` is a `SupabaseOnlineService` (already) and shows the skeleton until the first answer |
     | Store purchases | `ServerStore` (wallet, boxes, offers) with `LocalStoreService` for the vault import | keyed already; no retry, no `request_status` | gold writes keep their own keys through `OnlineActions` (11-E step 8); a dropped answer asks `requestStatus` |
     | Auctions | `SupabaseAuctionService`, `MockAuctionService` offline | per-call keys; 2 s poll | 11-E, 11-F |
     | Marketplace | `SupabaseMarketplace` on `SupabaseOnlineService`, `MockMarketBook` offline | no key, hold after request | 11-G.2 |

     Result: no service needs a new Mock replacement or a brand-new real client; the stage adds the calls of 11-E step 1 and makes the real clients authoritative.
  2. In each Supabase service listed first, `device`/`sample` answers are used only when `OnlineBackend.shared` is not a `SupabaseOnlineService` or the player is signed out; for a signed-in player a failed first read leaves the screen's phase `failed` (11-J) instead of showing device data. The flag is one computed `var serverAuthoritative: Bool { online.isSignedIn }` read from `OnlineSession`; delete the `isLive` flips that only existed to pick the fallback.
  3. `OnlineWiring.install()` keeps its three installs; `OnlineDirectoryCache.refresh` stops attaching the stand-in startup roster when a real server is attached; its `searchPlayers` call goes through the retrying transport and reports `OnlineLink` health.
  4. Tests (LedgerTests): a `SupabaseStartupMarketService` whose first read throws `OnlineError.offline` returns an empty list with `live == false` for a signed-in session (no device startups appear); the supply service likewise.
- Beats: none.
- Reduce Motion: not applicable.
- Do not: add a new Mock; show device-market rows to a signed-in player; remove a Mock used by `-showcase` or a test.
- Bugs to fix in passing: `OnlineWiring.swift:19` (the stand-in is attached even with a real server); the device fallbacks named above.
- Proof: the two tests; `grep -rn "device.startups()\|device.myHoldings()" native/App/Ledger/Core/Online/SupabaseStartupMarketService.swift` shows each use guarded by `!serverAuthoritative`.
- Size: M

---

### 11-M. Proof: the unreliable-network harness, gallery entries, clips and the Mac budget

- Goal: slow, failing and dropped networks can be played on CI against the real client code, every state of this stage has a gallery entry and a filmstrip, and the Mac minutes are stated.
- Files:
  - Create: `native/App/Ledger/Core/Online/Sim/NetSim.swift`, `native/App/Ledger/Core/Online/Sim/FakeSupabase.swift`, `native/App/Ledger/Core/Online/Sim/SimTokens.swift`, `native/App/LedgerUITests/FilmTests+Online.swift`, `native/design/polish/proof/stage-11/runs.txt`
  - Change: `native/App/Ledger/Core/TestHooks.swift`, `native/App/Ledger/Core/TestHookRunner.swift`, `native/App/Ledger/Core/Online/OnlineSession.swift`, `native/App/Ledger/Features/Gallery/GalleryCatalog.swift`, `native/App/LedgerUITests/film-list.txt`, `native/App/LedgerUITests/ScreenShotsMore.swift`, `native/App/LedgerTests/OnlineLiveTests.swift`
  - Delete: none
- Split (two agents, one after the other): `11-M.1` = Build steps 1 to 4 (the harness); `11-M.2` = Build steps 5 to 8 and every line after Build.
- Build:
  1. `TestHooks.swift`: NEW `let net: NetMode?` from `-ui-net slow|offline|flaky` (acts only with `-showcase`, like every hook). `NetSim.swift`: `enum NetMode { case slow, offline, flaky }`; `struct NetSimTransport: HTTPTransport` wraps another transport: `slow` waits 1.8 s before every call (so the link reads `.slow`), `offline` throws `URLError(.notConnectedToInternet)` for every call, `flaky` fails every second call with `URLError(.timedOut)` and answers 503 once in five (counters, not random, so a film is repeatable). `-ui-net-for <seconds>` (default 0 = forever) ends the mode after that time so a clip can show recovery.
  2. `FakeSupabase.swift`: `struct FakeSupabase: HTTPTransport` answers `/rest/v1/rpc/<name>` from an in-memory model (one actor): `heartbeat` (with `now`), `account_status`, `view_profile`, `my_friends` (two friends, one request), `search_players`, `send_friend_request`, `accept_friend_request`, `friend_activity` and `friends_presence` (one online, one idle), `auctions_snapshot` (the JSON of `SupabaseAuctionsTests.json`, extended with one live lot), `place_bid` and `run_once` (a bid raises the price; a bid of exactly 1,500 returns `{"message":"auction_low"}`; bids on a lot named for the test return `not_live` when `-ui-sim-close` is set), `market_browse`, `market_mine`, `request_status`, `claim_device` (`holder: other` when `-ui-sim-other-device`), `live_since` (returns one scripted `bid` event 4 s after the first call), `chat_since`, `send_chat`, `chat_read`, `chat_unread`, `server_now`. It keeps the idempotency rule itself: a key seen twice returns the first body with `replayed: true`, so the harness proves the client sends the same key on a retry. Unknown paths answer 404 with `{"message":"unknown_action"}`.
  3. `SimTokens.swift`: an `IdentityTokenProvider` that returns one fixed `SupabaseSession` (all other methods return it or do nothing). `OnlineSession.swift`/`OnlineBackend.make()`: when `TestHooks.shared.net != nil` (only reachable with `-showcase`), `make()` returns `SupabaseOnlineService(baseURL: URL(string: "https://sim.ledger.invalid")!, apiKey: "sim", tokens: SimTokens(), transport: ResilientTransport(base: NetSimTransport(FakeSupabase(), mode)))`; without `-ui-net` the stand-in is used as today.
  4. `TestHookRunner.open` routes: `friends` (exists), `auctions` (`app:auctions`), `chat:<n>` (opens the friend thread with the n-th friend), `lease` (shows `DeviceLeaseSheet` when the fake says `holder: other`). `TestEvent` additions (changesGame false): `link.slow`, `link.offline`, `link.reconnecting` (set `OnlineLink` quality through a test-only setter `OnlineLink.force(_:)` guarded by `TestHooks.shared.urlsAllowed`).
  5. `GalleryCatalog`: NEW section `id: "s11"`, title "Online feel", entries: `gallery-s11-link-slow`, `gallery-s11-link-offline`, `gallery-s11-link-reconnecting`, `gallery-s11-pending` (a sample card with `mbPending` toggling every 2 s), `gallery-s11-rollback` (a figure that rolls and rolls back with the toast), `gallery-s11-live-row` (a list where one row `mbLivePulse`s every 3 s), `gallery-s11-state-loading`, `-empty`, `-failed`, `-stale` (Friends), `gallery-s11-chat-pending` (an `MBChatThread` with a sending, a waiting, a not-sent and a delivered bubble), `gallery-s11-presence` (a `PlayerRow` with dot, idle and private), `gallery-s11-conflict` (one `MBToast` per row of the 11-K table, tapped through), `gallery-s11-lease`.
  6. `FilmTests+Online.swift` clips (all with `-showcase -ui-calm`, `-ui-slow 1`; window seconds in brackets): `testF110_LiveRow` [6] (`-ui-net slow -ui-signed-in`, open `app:auctions`, `hold(6)`: the scripted `bid` event shows the rung and the pulse), `testF111_BidPending` [6] (`-ui-net slow`, open the first lot, tap `auction-bid`: dimmed rung, rolling price, then confirmed), `testF112_BidRefused` [6] (`-ui-sim-close`, same taps: rung leaves, price rolls back, toast), `testF113_FriendLive` [6] (`-ui-open friends`, the scripted friend request arrives, accept it), `testF114_ChatSend` [8] (`-ui-net flaky`, `-ui-open chat:1`, type and send `chat-composer`/`chat-send`: pending, retry, delivered), `testF115_VoteLive` [5] (venture meeting vote), `testF116_LeaseSheet` [4] (`-ui-sim-other-device`), `testF117_OfflineMark` [8] (`-ui-net offline -ui-net-for 5`: mark enters, toast, back online), `testF118_LinkReduced` [6] (`-ui-reduce-motion YES`, as F117), `testF119_StaleStamp` [5] (`-ui-net offline`, open friends after a first load: stamp and retry). `film-list.txt`: one line each, `<name> <seconds> 1`.
  7. Shots in `ScreenShotsMore.swift`: `S11-friends-stale`, `S11-auctions-offline`, `S11-market-failed`, `S11-chat-pending`, `S11-lease`, `S11-save-conflict`, `S11-home-offline` (the header mark).
  8. `runs.txt`: one line per CI run (run id, job, date, result). `OnlineLiveTests` gains the fake-socket cases of 11-F step 5 if not yet there.
- Beats: none of its own.
- Reduce Motion: `testF118_LinkReduced` is the check.
- Do not: run more than one `which=proof` and one `which=screens` batch for the stage unless one fails; let any `-ui-net` path work without `-showcase`; ship `Sim/` behind anything but `#if DEBUG || ALLOW_SIM` (the folder compiles in every build because the CI simulator uses the release configuration: guard instead by `TestHooks.shared.urlsAllowed` and keep the types `internal`).
- Bugs to fix in passing: none.
- Proof: one `which=proof` run (the LedgerTests of 11-B, 11-E, 11-F, 11-L and the ten clips, filmed in two runs of five as stage 0's budget allows) and one `which=screens` run; strips by `native/tools/filmstrip.sh <run> native/design/polish/proof/stage-11`; the owner's TestFlight checklist for the stage: bid on a slow network (dim, dot, confirm), airplane mode (mark, toast, "Waiting to send" bubble), airplane mode off (bubble sends in order), outbid by a second phone, two phones on one account (lease sheet), friend online dot, typing line, stale stamp, pull to refresh.
- Size: L

---

## Order and parallel work (which packages can run at the same time, which files collide)

Mac budget (README section 6 table row): stage 11, builds 5, launch 1, proof 2, screens 1, other none, wall cap 160 minutes (5 x 7 + 10 + 2 x 30 + 50 = 155). Server files and Linux engine tests cost no Mac minutes.

1. W1: 11-A.1 (engine package) and 11-C.1 (SQL only). No shared files.
2. W2: 11-A.2, 11-B.1 (after 11-A.1), 11-C.2 (after 11-C.1).
3. W3: 11-B.2, 11-D.1 (after 11-C.2, uses `require_lease`), 11-L (after 11-B.1).
4. W4: 11-D.2, 11-E.1 (after 11-A.2, 11-B.1, 11-L), 11-M.1 (after 11-B.1, 11-L). One `which=build` run after the wave.
5. W5: 11-E.2, 11-F.1 (after 11-E.1).
6. W6: 11-F.2, 11-J.1 (after 11-F.1). `which=build`.
7. W7: 11-G.1, 11-G.2, 11-H, 11-I, 11-K, in parallel (after 11-F.2, 11-J.1; 11-H also after 11-D.2). `which=build`.
8. W8: 11-J.2 (after W7: it re-edits the screens W7 changed). `which=build`.
9. W9: 11-M.2, then one `which=proof` and one `which=screens` run, then one `which=launch`.

Files that collide, and the order that decides: `OnlineSession.swift` (11-B.1, 11-E.1, 11-F.2, 11-K, 11-M.1: in wave order); `SupabaseOnlineService.swift` (11-B.1, then 11-E.1); `AuctionsApp.swift` (11-F.2, 11-G.1, 11-K, 11-J.2); `MarketExchangeLive.swift` (11-F.2, 11-G.1, 11-J.2); `MarketplacePlayers.swift` (11-G.2, 11-J.2); `FriendsScreen.swift` (11-H, 11-J.2); `OnlineStates.swift` (11-B.2 only); `OnlineWorldScreens.swift` (11-I, 11-J.2); `StoreSession.swift` (11-E.2); `SupabaseWire.swift` (11-B.1, then 11-K); `TestHookRunner.swift`, `GalleryCatalog.swift`, `film-list.txt` (append-only, 11-M); `OnlineSession.swift` and `LedgerApp.swift` are touched once per wave at most.

Needed from the lead (YAML is not edited here): add to `.github/workflows/supabase-migrate.yml` in the `sql-tests` job, after the `supply_players` line, four lines in the existing style: `- run: psql -v ON_ERROR_STOP=1 -q -1 -d t -f supabase/tests/live_feed.sql`, the same for `device_lease.sql`, `write_once.sql` and `chat_presence.sql`. The owner applies the four migrations with `supabase-migrate` (`apply: yes`) only after reading them and after a green `apply: no` run. No edge function is needed: the feed, the lease and the chat run in the database; the existing `send-push` function can carry a chat push later (not in this stage).

## Surface coverage

Every online screen with its topics, states and package. `skeleton` is the `MBSkeletonCard` kind; `topics` are `OnlineLive` topics (`u` = the player's own).

| surface | file | topics | skeleton | empty text | package id |
|---|---|---|---|---|---|
| FriendsScreen (requests, search, friends) | Features/Online/FriendsScreen.swift | u (friends, gift, chat) | strip | "No friends yet. Search above to add one." | 11-H, 11-J.2 |
| FriendPlayGroups (race, shared goal) | Features/Online/FriendPlayViews.swift | u, world | half | "Add a friend to start a race." | 11-H, 11-J.2 |
| Friend chat | MBChatScreen over `friend:` thread | u (chat), typing | strip | "Say hello." | 11-H |
| PlayerProfileView / FriendCompaniesView | Features/Online/PlayerProfileView.swift | u (friends) | strip | "No companies to show." | 11-H, 11-J.2 |
| InviteAcceptCard | Features/Online/OnlineKit.swift | none | strip | none | 11-H |
| Auctions (Live, Mine, lot) | Features/Store/AuctionsApp.swift | auctions | wide | "No auctions are running right now. Check back soon." | 11-F, 11-G.1, 11-J.2 |
| Players' exchange page, order ticket, positions | Features/Market/MarketExchangeLive.swift and the order ticket file | exchange, exchange:<id> | strip | "No companies are listed yet." | 11-F, 11-G.1, 11-J.2 |
| Competing players | Features/Market/MarketCompetitors.swift | none (refetch on open) | strip | "No other players in your markets yet." | 11-J.2 |
| Marketplace players, Deals | Features/Phone/MarketplacePlayers.swift | market, u (deal) | half | "Nothing is for sale from other players." | 11-G.2, 11-J.2 |
| Deal chat | MBChatScreen over `deal:` thread | u (chat) | strip | "No messages yet." | 11-H |
| Company sale offers, buyer talk | Features/Companies/CompanySaleSection.swift | u (deal), market | strip | "No offers yet." | 11-G.2, 11-J.2 |
| Startups browse, startup page, your shares | Features/Phone/StartupMarketView.swift | startups | half | "No startups are raising money right now." | 11-I, 11-J.2 |
| Joint venture partners, meetings, votes, buybacks | Features/Companies/JointVenturePartners.swift, JointVentureMeetings.swift | u (vote, venture) | strip | "No partners yet." | 11-I, 11-J.2 |
| Venture chat | MBChatScreen over `venture:` thread | u (chat) | strip | "No messages yet." | 11-H |
| Supplier directory, supplier profile, orders | Features/Companies/SupplierKit.swift | u (supply) | strip | "No suppliers in this market yet." | 11-I, 11-J.2 |
| Player groups, associations | Features/Companies/PlayerGroupsScreen.swift | u (venture) | strip | "No groups yet." | 11-I, 11-J.2 |
| Franchise shelf, player company offers | Features/Companies/FranchiseBrandsView.swift | market, u (deal) | half | "No franchises are offered." | 11-G.2, 11-J.2 |
| World: election, president (online) | Features/World/OnlineWorldScreens.swift | world | strip | "No one has stood yet." | 11-I, 11-J.2 |
| World: countries, government news | Features/World/WorldCountries.swift | world, news | strip | "Nothing to report." | 11-J.2 |
| Player news, friend activity | Features/Phone/PlayerNewsSection.swift | news, u (friends) | strip | "No player news yet." | 11-F, 11-J.2 |
| Rankings (online boards) | Features/Phone/RankingsApp.swift | none (refetch on open) | strip | "You are offline, so other players could not be loaded." | 11-J.2 |
| Store (wallet, boxes, offers) | Features/Store/StoreApp.swift | u (settlement) | half | none | 11-E.2, 11-J.2 |
| Account (link, deletion) | Features/Online/AccountSettingsGroup.swift | none | strip | none | 11-K |
| Link mark, stale stamp | Design/Components/MBLinkMark.swift, MBStaleStamp.swift | none | none | none | 11-B.2, 11-J.1 |
| Admin screens | Features/Online/Admin*.swift | none | none | none | deliberately unchanged |

## Risks and how each is contained

- The Realtime framing is written from Supabase's documented Phoenix protocol and has never met the server. Contained: `OnlineLive` falls back to the cursor read after three failed joins, and `live_since` works with no Realtime at all; the first TestFlight check is "does a second phone's bid appear without refresh"; if framing is wrong only `RealtimeFrames.swift` changes.
- Postgres Changes on `live_feed` evaluates the read policy for every subscriber on every row. Contained: rows are tiny and de-duplicated per second; the topic list is short; if subscribers grow past a few hundred the owner switches `private.pulse` to `realtime.send` on private topics (one function, no client change except the join frame).
- Every trigger adds a row per change; a world with many bots writes often. Contained: the one-second duplicate rule, prune at every 500th row, a 2-day keep; the owner reads `select count(*) from live_feed` after a day.
- The lease can lock a player out after a crash. Contained: it lapses after 120 s of silence; "Use this phone" takes over at once; a build without `p_device` is never refused.
- `run_once` calls existing functions with positional arguments written from their signatures in migrations; a later signature change breaks one `when` branch. Contained: `write_once.sql` calls the branches that can be called with seed data; the owner's apply run is `apply: no` first.
- The chat components are defined by another agent. Contained: this stage names only the fields the chat spec lists (kinds, `state` sending, waiting, not sent, delivered, read); a missing name stops the package (README rule 1).
- The existing data export does not list `chat_messages`. Contained: stated in 11-D step 6 and in the open list below; the owner decides before apply.
- Money paths are never queued, so a player offline cannot bid or buy. Contained on purpose: the blocked reason says why; the rule keeps a stale price from being sent later.

## Deliberately not done

- Queuing a bid, purchase, offer, order or investment offline and replaying it later: a price that was true an hour ago must not spend cash now.
- A server-side authority for cash: cash stays in the save (the lease and `reserve_settlements` close the double-spend windows; a full server ledger of cash is a different project).
- The supabase-swift package: the app keeps raw REST, one more small file (`RealtimeSocket`) instead of a dependency.
- ETag and `If-None-Match` reads: the calls are RPC `POST`s; the cursor read is the conditional request.
- Push notifications for chat or bids: `send-push` exists; wiring new kinds is a follow-up.
- Voice, images, reactions or group chat: the chat system's own packages decide.
- Admin screens, the gold pill, the box opening and the season pass: unchanged.
- Rewriting existing migrations: all server work is new files 0067 to 0070.

## Needs from DESIGN.md

Concrete additions the lead should put in section 6 and the 16.12 register (this stage creates the files; DESIGN.md does not name them yet):

- `MBLinkMark` (`Design/Components/MBLinkMark.swift`, 11-B): an `MBStatusPill` that appears only when the link is not online; states `.slow` (`.tight`, "Slow"), `.offline` (`.closed`, "Offline"), `.reconnecting` (`.live`, "Reconnecting"); and `mbOnline(updated:refresh:)`, the modifier every online screen applies (mark, stale stamp, pull to refresh).
- `MBStaleStamp(updated:)` (11-J): `caption` `MB.inkFaint` line, "Updated 3 min ago".
- `mbPending(_:label:)` (`MBPendingMark.swift`, 11-E): the dimmed (0.62) own-write state with a 6 pt flat `MB.brassHi` dot pulsing on `liveDot`; add it to the 7.8 list of loops as "pending dot", paused by the same six rules.
- `mbLivePulse(_:)` (`MBLivePulse.swift`, 11-F): the live row pulse (the `edgeFlash` animation, 1 pt `MB.brassHi`, at most 3 rows per refresh, none while scrolling, Reduce Motion tint); add a row to 7.2.
- Event table 10.4 rows: `linkSlow` (toast, info, no haptic, `toast`), `linkLost` (toast, warn, no haptic, `toast`), `linkBack` (toast, good, no haptic, `toast`), `writeRolledBack` (toast, tone from the reason, haptic `refuse`, sound `refuse`), `queuedNotSent` (toast, warn, no haptic, `refuse` sound only), `clockOff` (toast, info). All use family `.decision` unless the register adds `.network` (tone `MB.info`).
- `MBPresenceDot` (8 pt `MB.gain`, `liveDot` loop when online, none when idle) as part of `MBPortrait`/`PlayerAvatar` rather than a new view; `MBChatHeader` status line wording "Online", "Active 5 min ago".
- Chat bubble states used here (for the chat spec to define in `MBChatBubble`/`MBChatMessage`): `sending`, `waiting`, `notSent`, `sent`, `delivered`, `read`.
- Word list entries: "Waiting to send", "Reconnecting", "Updated 3 min ago", "Not sent", "Open on another phone".

## Open decisions for the owner (could not be settled from the code)

- Chat export and retention: `0033_account_delete.sql` lists exported tables by hand; chat text is not in it yet.
- Free-text moderation: the denylist in `private.message_problem` is the same small list as names; whether chat needs a stronger filter or a report button inside `MBChatMessage` is not decided.
- Whether the `reset` of `live_since` should also refetch the whole world on a long background (this spec: yes, screens refetch when they next appear).
