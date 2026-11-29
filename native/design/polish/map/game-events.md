# Game events: polish map

Slice: every moment the game tells the player that something happened. Engine sources read: all of `Engine/Sources/Events` (Swift and the four JSON resources), plus the message producers found by grep elsewhere in the engine (`GameCore/Notices.swift`, `GameCore/Celebrations.swift`, `Simulation/DecisionPopups.swift`, `Simulation/FailureWarnings.swift`, `Simulation/Failure.swift`, `Simulation/PlayerLevel.swift`, `Simulation/Milestones.swift`, `Simulation/Career.swift`, `Simulation/PlayerGoals.swift`, `Simulation/LevelGates.swift`, `Businesses/Ambitions.swift`, `Businesses/WeatherEvents.swift`, `Businesses/MarketEvents.swift`, and the `addMessage` call sites in Banking, Lawsuits, Rivals, RivalGroups, Cyber, Payday, FirstYear, GovernmentBridge, Markets, CreditorPressure, TaxSettlement, ManagerPeople). App presenters read: `Core/GameStore.swift`, `Core/GameStore+Popups.swift`, `Core/PhoneAlerts.swift`, `Core/PushAlerts.swift`, `Core/UpdateBadges.swift`, `Features/Root/GamePopups.swift`, `Features/Root/DecisionAnswerKit.swift`, `Features/Home/HomeDecisionButtons.swift`, `Design/Celebration.swift`, `Design/PopupSystem.swift`, `Design/PopupStyle.swift`, `Features/Reports/MorningBriefing.swift`, `Features/Inbox/InboxView.swift`, `Features/Phone/NewsView.swift`, and the helpers they call (`Design/GamePopup.swift`, `Design/CenterSheet.swift`, `Design/PopupHost.swift`, `Design/PopupQueue.swift`, `Design/UnlockKit.swift`, `Features/Reports/ReportPrompt.swift`, `Design/MotionFinance.swift`, `Features/Root/GameOverView.swift`, `Features/Reports/WeekReportShell.swift`). App paths are relative to `native/App/Ledger`, engine paths to `native/Engine/Sources`. Frequencies are read from weights, cooldowns and gates in code, not measured in play.

## Overview

The engine has one funnel for news, `GameState.addMessage` (`GameCore/Notices.swift:156`). Each message is classified once by `MessageRoutes.classify` (`Notices.swift:56-70`) into five routes, and the route alone decides how the player hears of it:

| Route | What decides it | What the player sees |
|---|---|---|
| `decision` | `status == "open"` with options, owner-addressed | Home decision popup, one at a time, oldest first; "Later" parks it in the Inbox |
| `alert` | Owner-addressed and sender is Your broker / Your lenders / Tax office (any tone), or tone bad and sev >= 3, or sender in `alertSenders` (Bank, Creditors, Your lenders, Tax office, Lawyer for the staff, Competition authority, Consumer authority, Authorities, Your broker), or title "Investigation at ...", "... has gone bankrupt", "... was sold by creditors", "... is about to be sold" | One-time compact popup on any tab (`HomeAlertPopup`), then an Inbox mail |
| `inbox` | Everything else | Inbox mail only, plus a badge on the Inbox (or Bank/Market/News, by sender words) |
| `report` | Sender "Deliveries" or "Market", or listed titles/prefixes (`reportTitles`, `reportPrefixes`, `reportSuffixes`) | One bullet in the weekly report and a feed line for the next morning briefing. No mail |
| `drop` | Sender "Trophy wall", "Payday: ..." from Payroll, "Milestone: ..." from Ambition, "Supplier lists changed" | Nothing as a message; trophies and milestones are shown by the celebration queue instead |

On top of that, three side channels carry news that is not a message: `s.note` (weekly report lines, `Notices.swift:96`), `s.feedLine` (today's briefing, `:124`) and `s.news` (the News app front page, `:107`). A fourth, `Celebrations.add` (`GameCore/Celebrations.swift:26`), feeds the celebration popups.

What is on screen today, in short:

- Every event, from a bankruptcy to a dog bite, is the same near-black rounded card (`CenterSheetFrame`) that fades in over 0.2 s from 94% scale (`Design/PopupHost.swift:111-119`, `Motion.hiddenScale = 0.94`). Only the tone colour of the top glow, the SF Symbol in the ring (compact cards only) and the words change.
- Decisions, which are the most frequent event in the game (the Daily Beat guarantees one at least every 2 days, `Events/DailyBeat.swift:24`), arrive as a medium card with no icon at all and identical grey buttons for every answer.
- The answer to every decision comes back as a compact green "Done" card with a checkmark (`Features/Root/GamePopups.swift:161`), even when the result is "You lost the case", "Staff went on strike" or "The official takes the money and the order never comes".
- Celebrations exist and are the only bespoke motion: confetti (46 rectangles, 1.9 s, `Design/Celebration.swift:42`), a gold ring that draws itself, a full-screen black takeover with 110 gold pieces for trophies and net-worth milestones only. All other milestones (rank, level, ambitions, records) get the same small confetti card.
- Rival moves, weather damage, the rich list, a company sale, a startup exit and many crises never get their own moment: they become a bullet in the weekly report or an Inbox mail.
- Three app-side event channels are built and never drawn: `homeEvents`, `paymentNotice` and `phoneAlerts` (see Dead and unfinished).

---

## A. Presentation channels (what exists, exactly)

| Channel | File | Look | Motion, sound, haptic |
|---|---|---|---|
| Home decision popup | `Features/Home/HomeDecisionButtons.swift:8-39`, hosted by `Core/GameStore+Popups.swift:52` | `GamePopup` medium (max 440 pt), title = message title, body as subtitle, company name as caption, answers via `DecisionChoices` (No left, Yes right, equal `SecondaryButtonStyle`), small grey "Later". No icon ring (medium cards have a header row, `Design/CenterSheet.swift:186`). Tone `.warning` amber glow if the message tone is bad, else `.info` blue. No close button | 0.2 s fade + scale. `Haptics.warning()` once when a fresh open message arrives after a day (`Core/GameStore.swift:595`). No sound |
| Decision popup (from Inbox links, briefing insight, suggestions) | `Features/Root/GamePopups.swift:179-213` | Same card but always `.warning`, with a close X, no "Later" | Same |
| Inbox decision (in list and detail) | `Features/Inbox/InboxView.swift:447-462` | Chat bubble with avatar, "Expires in N weeks" in amber or red with a clock glyph, same answer buttons | List insertion `.opacity` transition only |
| Confirm before a costly answer | `DecisionAnswering.choose`, `GamePopups.swift:222-242`, `MessageCard.answerConfirm` `InboxView.swift:327` | Confirm sheet; "sell / fire / dismiss / sack / let go / wind up / terminate" answers become `HoldToConfirmButton` (red fill grows over 1.1 s, `Design/PopupSystem.swift:198`) | Tap haptic on press, warning haptic on complete |
| Outcome popup | `GamePopups.swift:153-177`, fed by `announceDecision` `DecisionAnswerKit.swift:77` | Compact, title "Done", green checkmark ring, `.success` tone always; "You chose: X" then the result lines; one optional link button; "OK" | `Haptics.success()` always, whatever happened |
| Home alert popup | `Core/GameStore+Popups.swift:65-86` | Compact, title = message title, icon `exclamationmark.triangle`, tone `.danger` red if bad else `.warning` amber, body text, "Open the company", "OK" | Fade + scale. No haptic of its own |
| Red alert popup | `GamePopups.swift:252-275`, queued in `GameStore.report` `:594-598` | Compact, variant `.alert`, title hard-coded "About to be sold", icon `exclamationmark.octagon`, red; then a warning glyph and the message title again, body, "Open the company", "Continue". Backdrop does not close it | `Haptics.failure()`. Queue is in memory only (`redAlerts`), so a quit before it shows loses it |
| Notice popup, plain | `GamePopups.swift:143-150`, fed by `tell`/`show` `GameStore.swift:666-680` | Compact; tone "good" = green checkmark "Done", "bad" = red triangle "Problem", "warn" = amber `exclamationmark.circle` "Heads up", else blue `info.circle` "Notice". One "Done" button | Fade + scale |
| Notice popup, luxury | `GamePopups.swift:109-123` | Compact, variant `.reward`, title "Acquired", crown icon, purple prestige glow, `GoldReveal` card with a self-drawing `GoldRingMark`, item name, "Now in your vault", price | Confetti (variant `.reward` adds `ConfettiBurst`, `CenterSheet.swift:223`) |
| Notice popup, recap | `GamePopups.swift:98-107`, `GameStore.showReturnRecap` `:177` | Compact blue clock "While you were away" style lines, "Continue" | None |
| Notice popup, locked | `GamePopups.swift:87-96` | Compact blue lock, "X is locked", reason lines, "Got it" | Warning haptic at the call site |
| Celebration popup, small | `Features/Reports/ReportPrompt.swift:109-211` | Compact, variant `.reward`, tone `.investment` (accent), icon "trophy" in the ring, then a second badge inside: a `GoldRingMark` (64 pt milestone, 96 pt trophy) or the trophy thumbnail art, kicker "Milestone reached" / "Goal reached", title, detail, reward, "Claim" (`ClaimButton`, success haptic) | Confetti 46 pieces. Goals: green checkmark draws, card flies up and auto-dismisses after 1.5 s |
| Celebration, full screen | `Design/Celebration.swift:132-201` | Black at 82%, 110 gold-only confetti from 42% height, badge scales 0.6 to 1, kicker in gold caps, serif title, reward figure counts up over 0.9 s, "Claim" appears after about 2 s | `Haptics.success()` at 0.45 s. Used only for `kind == "trophy"` and the net-worth milestone (`ReportPrompt.swift:118`) |
| Unlock popup | `Design/UnlockKit.swift:110-165` | Card `.fit` with accent-wash disc and achievements glyph, "X unlocked" in reward figure style, line, purpose caption, "Take me there" / "Skip" or "Got it" | Confetti on the ring, `SoundCues.unlock` |
| Morning briefing | `Features/Reports/MorningBriefing.swift:21-194` | Medium, blue `.info`, title = date, "Morning briefing" label, net worth arrow figure, up to 3 dot lines (sales, busiest company, one handled item, one went-well line, one staff line, decisions waiting), one insight box | Lines reveal on a smoothstep schedule over 1.6 s, tap to skip, "Continue" fades in. `SoundCues.dayClose`, `Haptics.nextDay()` |
| Weekly report | `ReportPrompt.swift:7-107` + `WeekReportShell.swift` | Header, counted figures, "Major changes" and "Risks" bullet lists, decisions line; a record line with a trophy glyph and 12 gold dots | Stagger reveal; record plays `SoundCues.record` + `Haptics.goalDone()` |
| Inbox mail | `InboxView.swift:317-463` | Avatar + chat bubble; read, non-bad, closed mails collapse to a faded one-line row | None |
| News front page | `Features/Phone/NewsView.swift:146-275` | Newspaper: masthead, lead story in display type, two-column "This week" grid with kicker "Warning" (red), "Good news" (green), "Report" (grey), "Earlier" list | None; new items carry a dot marker |
| Phone badges | `Core/UpdateBadges.swift:67-90` | Number badge on Inbox (open owner decisions + unread sev >= 2), Market (new market events + mails), News (new headlines + changed weather warnings), Bank/AirStay/TechPro/Atlas (new mails by sender words), Goals (claimable) | None |
| Local reminders | `Core/PhoneAlerts.swift:38-78`, plans from `Simulation/SessionHooks.swift` | iOS notifications: expiring decision, goal, idle, JV urgent / planned vote | System |
| Remote push | `Core/PushAlerts.swift` | Server pushes in six categories (auction, supplier, gift, race, daily, board) | System |
| Game over | `Features/Root/GameOverView.swift`, switched in `RootView.swift:23` | Full page "The ledger is closed", counted net worth, gold rule grows, run stats | Hard cut from the game to this page, no transition. `Haptics.failure()` |
| Error popup | `GamePopups.swift:55-67` | Compact red triangle "Something went wrong" | None |

Global cues: one sound for any celebration batch (`SoundCues.goal`, `GameStore.swift:477`), one for cash turning tight (`SoundCues.warning` + `Haptics.cashWarning()`, `:478`), one for a confirmed spend (`SoundCues.paymentOut`, `:738`). The money chip (`MotionOverlay`, `Design/MotionFinance.swift:62`) flies only from two player actions (`BankLoanApply`, `CompanyProperties`); no game event ever triggers it.

Popup priority (`Design/PopupQueue.swift:3-17`): confirm 0, decision 1, alert 2, notice 3, report 4, celebration 5. So after a day closes, an open decision shows before the alert about your company being sold, and both show before the weekly report and the trophy. `homePopupsOn` holds decisions and alerts back while the briefing or report is open (`GameStore+Popups.swift:8`), and `unlockReady` waits for celebrations (`UnlockKit.swift:79`). The order the player actually lives through after a big week is: weekly report, then celebrations, then unlocks, then decisions and alerts.

---

## B. Event catalogue

Columns: weight is routine / notable / milestone / crisis. "Today" says exactly how the player learns of it. Frequencies are for a normal mid-game with a few companies.

### B1. Decisions (the event loop itself)

| Event | Source | Trigger | Frequency | Weight | Today |
|---|---|---|---|---|---|
| Company event with options (240 in `events.json`: 147 bad, 65 good, 23 neutral, e.g. "A vehicle at {n} breaks down", "Staff at {n} are asking for higher wages; the union is involved") | `Events/EventEngine.swift:57-89, 156-219` | Per company per week, weight x risk x condition; 3-8 week cooldown per company; at most `min(12, 4 + companies)` open | weekly | routine to notable | Home decision popup (amber if bad, blue otherwise), Inbox if "Later"; if a manager owns it, only a feed line "X chose: ..." |
| Pack event with options (81 of 207 in `events_pack.json`: weather, demand, world, macro, staff, regulatory, finance, supply) | `Events/EventPack.swift:184-226, 257-292` | One per company per 3 weeks at most; severity 3 needs 40 weeks of age | weekly | routine to notable | Same popup; the body text adds the insurance line and "Answer within N weeks" |
| Daily Beat filler | `Events/DailyBeat.swift:44-79` | No question for 2 days, or a quiet day | every-day | routine | Same popup, indistinguishable from a real event |
| Strategic decision (`StrategicDecisions.swift`, `StrategicDecisionsCorporate.swift`: big customer, burnout, supplier price, overcapacity, refinance, automation, wage talks, acquisitions offer, location, franchise inquiry, merger, PE approach, activist, auction) | `Events/StrategicDecisions.swift:97-420` | Stage-gated (start / grow / est), weighted draw | weekly | notable | Home decision popup |
| Misconduct temptation (tax off the books, cheaper inputs, flattering accounts, bribe, party donation, lobbying) | `Events/Misconduct.swift:233-387` | Profit thresholds, weight 1-2 | occasional | notable | Home decision popup; the body is one long paragraph of numbered options in running text |
| Aftermath follow-up (relapse, hire, headhunt, negotiate, shortage, secreview, reinspect, distressed rival, bulk deal, landlord offer, chain-* stories) | `Events/Aftermath.swift:11-23, 99-116` | Queued 2-12 weeks after a choice; announced as "A follow-up is due in about N weeks" report line | weekly | notable | Home decision popup; the earlier report line is the only foreshadowing |
| Decision answered | `DecisionAnswerKit.swift:77-84` | Player taps an answer | every-day | routine | Green "Done" outcome popup whatever the result |
| Decision expired unanswered | `EventEngine.swift:290-321` | Expiry week passes | weekly | notable | One red report line "No answer in time on ... Nothing was done: ...". No popup, no mail update beyond status |

### B2. Money arriving

| Event | Source | Trigger | Frequency | Weight | Today |
|---|---|---|---|---|---|
| A day's sales | `GameStore.advanceOneDay` `:501-528` | Every day | every-day | routine | Briefing headline figure and "N sales, X taken" line; Home day chip |
| Big payment from customers | `Core/MarketPayments.swift:12`, `GameStore.swift:511-517` | Large daily inflow | occasional | notable | Computed into `paymentNotice` and `homeEvents`, neither of which any view reads: nothing |
| Good automatic company event (client pays early, return load, preorder, yield beats plan, 126 auto pack events) | `EventEngine.swift:176-182`, `EventPack.swift:247-256` | Weighted per company | weekly | routine | Inbox mail from the company ("Good news. Nothing needs doing.") + report line |
| Dividend / profit share / fund distribution | `BigMeeting.swift:276-283`, `Shareholders.swift:110,213`, `JointVentureRemote.swift:264` | Month or quarter end | occasional | routine | Report line; JV dividend as an Inbox mail |
| Quarterly results of a listed company | `Events/PublicCompany.swift:100-130` | Every 63 exchange days | occasional | notable | Inbox mail from "Stock exchange", green or red text only |
| Company sold (by you) | `Events/CompanySale.swift:139-159` | Player accepts an offer or hammers an auction | rare | milestone | Report line "Sold X for Y to Z." plus whatever the sale screen shows. No celebration, no chip |
| Startup exit (your stake acquired) | `Events/Startups.swift:456-457` | Venture milestone roll | rare | milestone | Report line "Exit: X was acquired. Your stake pays Y (2.3x)." + a News headline. Trophy "An exit" only if you founded it |
| Private equity fund closes | `Events/PrivateEquity.swift:155` | Fund end | rare | notable | Inbox mail |
| Deferred sale money arrives | `CompanySale.swift:291-296` | Due week | rare | routine | Report line |
| Box prize / money pack / goal cash | `GameStore.swift:291-294, 625-640` | Player claims | occasional | notable | Green "Prize paid" / "Reward claimed" notice, or the shared reward reveal for outfits |

### B3. Money lost

| Event | Source | Trigger | Frequency | Weight | Today |
|---|---|---|---|---|---|
| Bad automatic event (fuel jump, material price spike, big payout at a casino, bad debt) | `EventEngine.swift:176-182`, `SpecialEvents.swift:83-92` | Weighted | weekly | routine | Inbox mail + report line; casino payout only a red report line |
| Tax audit result | `SpecialEvents.swift:24-45` | `g_audit` | occasional | notable | Inbox mail "Audit finished for X" from the tax authority (red with penalty, green "No issues"), report line |
| Inspection fine / food safety fine | `SpecialEvents.swift:46-79` | `g_inspect`, `v_health` | occasional | notable | Inbox mail + red report line; a re-inspection is queued |
| Delivery damaged, held at border, customs, spoiled, shelves short | `Events/Shipments.swift:326-412` | Per shipment rolls (15% hold, 8% inspect, 3% damage) | occasional | routine | Sender "Deliveries" is a report sender: report line only |
| Stock fire, water damage, theft | `Events/StockInsurance.swift:81-82` | Stock insurance rolls | rare | notable | Inbox mail "Fire in the stock room" from Your insurer |
| Supplier raised prices / ran out / ended deal | `Events/SupplyNews.swift:505-528` | 2% a week per company after week cap | occasional | routine | Inbox mail from the supplier + report line |
| Payroll short | `Simulation/Payday.swift` | Company cannot meet payroll on the 15th | occasional | crisis | Inbox mail from the company; red payroll strip at the top of the Inbox (`InboxView.swift:199-207`) |

### B4. Debt, creditors and the end

| Event | Source | Trigger | Frequency | Weight | Today |
|---|---|---|---|---|---|
| Missed loan payment / covenant breached / bank calls the loan | `Finance/Banking.swift` | Monthly loan run | occasional | crisis | Sender "Bank" + bad: Home alert popup (red triangle, compact), then Inbox |
| Loan back on track | `Finance/Banking.swift` | Arrears cleared | occasional | notable | Inbox mail only. Relief gets no moment |
| Lenders want cash back | `Simulation/CreditorPressure.swift` | Creditor pressure | occasional | crisis | Home alert popup (sender "Your lenders") |
| Overdraft limit exceeded / Final warning: forced sale in 3 weeks | `Simulation/Failure.swift:174-179` | Personal account below limit | rare | crisis | Home alert popup (Bank) |
| "X is about to be sold" | `Simulation/FailureWarnings.swift:24-28` | Loan called, 3 weeks or less, debts exceed worth | rare | crisis | The only `isAlert` message: Red alert popup "About to be sold" + `Haptics.failure()` |
| Company bankrupt / sold by creditors / chain bankrupt | `Simulation/Failure.swift:69-152` | Insolvency, forced sale | rare | crisis | Home alert popup (title match), News headline "X files for bankruptcy." Same card as a missed payment |
| Credit rating cut | `StrategicDecisions.swift:376-382` | Debt > 80% of net worth | rare | crisis | Automatic global strategic event sent from "News" (`StrategicDecisions.swift:696-701`): Inbox mail + report line; "News" is not an alert sender, so no popup |
| Year-end tax may exceed cash | `Simulation/TaxSettlement.swift` | Year end | rare | crisis | Home alert popup (Tax office) |
| Account frozen (first year) | `Businesses/FirstYear.swift` | Negative balance in the first year | rare | crisis | Decision popup from Your bank |
| Game over | `RootView.swift:23`, `GameOverView.swift` | Insolvent or long empty account | once | crisis | Hard cut to the game-over page; failure haptic. No final beat, no transition |

### B5. People join and leave

| Event | Source | Trigger | Frequency | Weight | Today |
|---|---|---|---|---|---|
| Worker quits after an event answer | `Events/Aftermath.swift:83-89`, `EventEffects.swift:85,192` | `quit` effect | occasional | notable | Red report line "X left Y", capacity line, hire and headhunt follow-ups queued |
| Rival tries to hire your best person / headhunt | `events_pack t_poached`, Aftermath `headhunt`, `ManagerPeople.swift` | Weighted | occasional | notable | Home decision popup |
| Manager resigns | `Businesses/ManagerPeople.swift` | Mood, offers | occasional | notable | Inbox mail |
| Manager or executive appointed | `Businesses/HierarchyHiring.swift`, `ManagerPromotions.swift` | Player choice or search done | occasional | notable | Decision popup "Appoint X as Y?" then Inbox mail "X appointed as Y". No welcome moment |
| Long service, retirement, promotion stories | `Businesses/Stories.swift` | Tenure years | rare | notable | Inbox mail ("X: 10 years at Y", "X is retiring") |
| Strike after refused wage talks | `StrategicDecisions.swift:354-358` | 40% on "Refuse" | rare | crisis | One red report line, and the green "Done" outcome popup that just showed the refusal |
| Partner joins / leaves a joint venture | `Events/JointVenture.swift:310-328, 600-645` | JV invitations and buyouts | occasional | notable | Inbox mail from "X partners" |

### B6. Deals signed, deals lost

| Event | Source | Trigger | Frequency | Weight | Today |
|---|---|---|---|---|---|
| Offer for your company or a stake | `CompanySale.swift:285`, `CompanySalePlayers.swift:51`, `RivalGroups.swift`, `GroupDeals.swift:41` | Listed for sale, or a group bids | occasional | notable | Inbox mail (good) or decision popup for group bids |
| Buyer walked away / outbid / could not pay | `CompanySale.swift:98,231`, `GroupDeals.swift:66-67`, `BigMeeting.swift:255` | Negotiation | occasional | notable | Report line only |
| Big meeting offer (buy 25-49% of a group) | `Events/BigMeeting.swift:262-274` | Quarterly, net worth >= 40m, 35% | rare | milestone | Inbox mail "Big meeting: 40% of Crown Group" with body "An offer is on the table for 3 weeks." Nothing else |
| Bought a stake / a rival | `BigMeeting.swift:241`, `RivalStories.swift` | Player accepts | rare | milestone | Report line, or mail "You bought a rival" |
| Volume contract offer / renewed / extended / penalty / cancelled / buyer went under | `Businesses/VolumeContracts.swift` | Contract cycle | occasional | routine to notable | Inbox mails |
| Tender won / not awarded | `Businesses/ProjectTenders.swift` | Tender result | occasional | notable | Prefixes "Award: " and "Not awarded: " are report prefixes: report line only |
| Listed on the stock exchange | `Events/PublicCompany.swift:80` | Player IPO | once | milestone | Inbox mail "X is now listed" + the trophy full-screen celebration (if the trophy check runs that week) |

### B7. Something breaks or attacks

| Event | Source | Trigger | Frequency | Weight | Today |
|---|---|---|---|---|---|
| Machine / vehicle breakdown | `events.json g_break, l_break, pr_machine` | Weighted | occasional | notable | Decision popup; warranty cover becomes a one-line "survived" note |
| Ransomware | `events_pack p_ransomware` (sev 3), `Businesses/Cyber.swift` | Rare roll, cyber level | rare | crisis | Decision popup, same amber card as a loyalty card request |
| Fire at the premises | `events_pack p_fire_small` (sev 3) | Rare roll | rare | crisis | Decision popup |
| Health scare sends customers home | `events_pack p_covid_style` (sev 3) | Rare roll | rare | crisis | Decision popup |
| Customer data leaked / hid a leak | `Businesses/Cyber.swift` | After an attack | rare | crisis | Inbox mail from "News" |
| Frozen pipes, roof leak, fridge fails | `events_pack w_cold_pipes, w_rain_leak, s_cold_chain` | Weather and season gates | occasional | notable | Decision popup |

### B8. Law, authorities, courts

| Event | Source | Trigger | Frequency | Weight | Today |
|---|---|---|---|---|---|
| Lawsuit begins ("A customer is suing X") | `Businesses/Lawsuits.swift`, `SpecialEvents.swift:93-94` | `g_lawsuit` | occasional | notable | Decision popup |
| Court ruling: won / lost / lost by default | `Businesses/Lawsuits.swift` | Weeks later | occasional | notable (lost: crisis) | Inbox mail from "District court" only. Not an alert sender, so a lost case never pops up |
| Sued by a former employee / supplier / competitor | `StrategicDecisions.swift:402-416` | Weight 2, crisis class | occasional | crisis | Decision popup |
| Misconduct investigation | `Events/Misconduct.swift:105-168` | Weekly tip-off roll, or audit / inspection finding | rare | crisis | Title "Investigation at X": Home alert popup, red triangle, long body |
| Political scandal | `Misconduct.swift:189-198` | 8 weeks after a donation or lobbying | rare | crisis | Inbox mail from "News" only |
| Rules shift in your favour | `Misconduct.swift:200-205` | Political bet pays | rare | notable | Inbox mail |
| Competition authority: collusion / dominant position | `Businesses/Rivals.swift` | Market share | rare | crisis | Home alert popup (alert sender) |
| Antitrust review | `StrategicDecisionsCorporate.swift:169` | Group size | rare | crisis | Decision popup |
| Licence review / warning | `events_pack r_licence_review`, `events.json chainlicwarn, chainlicreview` | Repeated findings | rare | crisis | Decision popup |
| Dirty trick traced / audit (politics) | `Simulation/GovernmentBridge.swift` | Government play | rare | crisis | Home alert popup (sender "Authorities") |
| Trade association warning / fine / removal | `Businesses/TradeAssociations.swift` | Member breaks rules | rare | notable | Inbox mail |

### B9. Rivals and the market

| Event | Source | Trigger | Frequency | Weight | Today |
|---|---|---|---|---|---|
| Rival opens next to your company | `Businesses/Rivals.swift`, `RivalGroups.swift` | Rival growth | occasional | notable | Sender "Market" is a report sender: weekly report line, plus a Market app event and badge. No popup, no mail |
| Rival cuts prices / price war | `RivalGroups.swift`, `events_pack d_price_war`, Aftermath `pwreply` | Rival AI, your price cut | occasional | notable | Report line, or decision popup for the pack/aftermath versions |
| Rival bankrupt / runs out of money | `Rivals.swift`, `RivalGroups.swift` | Rival cash | rare | notable | Report line ("Market"); a distressed-sale decision may follow 8-12 weeks later |
| Rival group wants to buy your company / your manager / bought your supplier | `RivalGroups.swift` | Group AI | occasional | notable | Decision popup or report line |
| Outvoted: company sold to a group | `Events/RivalBids.swift:30` | Minority owner vote | rare | crisis | Inbox mail from "Shareholders of X" |
| Market events (competitor launch, supplier price change, major contract, acquisition opportunity, competitor lost share, new country, recognition, price response) | `Businesses/MarketEvents.swift:5-60` | Logged up to 3 a week | weekly | routine | Market app list and badge only |
| Market crash warning | `Investments/Markets.swift` | Market model | rare | crisis | Home alert popup (sender "Your broker") |

### B10. Weather, economy and world

| Event | Source | Trigger | Frequency | Weight | Today |
|---|---|---|---|---|---|
| Storm coming next week | `Businesses/WeatherEvents.swift:103` | Storm in forecast | rare | notable | Decision popup (prepare or not) from Weather service |
| Storm damaged your company | `WeatherEvents.swift:90-92` | Storm week | rare | crisis | Red report line only |
| Weather next week / tourism change | `WeatherEvents.swift:123, 144` | Forecast | occasional | routine | Inbox mail; badge on News |
| Big weather warning | `WeatherEvents.swift:37-55` | Severe weather within reach | rare | notable | News weather section and News badge; `PhoneAlerts.all` builds a phone alert for it that nothing shows |
| Country event (e.g. "Strikes disrupt transport", "The real falls sharply") | `Events/CountryEvents.swift`, `country_events.json`, `StrategicDecisions.swift:473-494` | Weighted per country | occasional | notable | Decision popup or automatic mail from "Economy" |
| Inflation above normal | `StrategicDecisions.swift:384-389` | Inflation > 3% | rare | notable | Automatic mail |
| Macro pack events (recession, energy crisis, trade war, stock crash, housing slump) | `events_pack m_*` | Country-wide roll | rare | crisis | Decision popup or Inbox mail per company |

### B11. Progress, rank and reward

| Event | Source | Trigger | Frequency | Weight | Today |
|---|---|---|---|---|---|
| Trophy earned (around 110 trophies in ladders) | `Events/Trophies.swift:136-178`, `TrophiesMore.swift` | Weekly check after week 4 | occasional | milestone | Full-screen celebration (black, gold confetti, thumbnail art in a gold ring, "Claim"); `SoundCues.goal` |
| Net worth passed a threshold | `Simulation/Milestones.swift:33` | Daily | occasional | milestone | Full-screen celebration with `GoldRingMark` |
| Profitable weeks streak | `Milestones.swift:44` | Week close at streak steps | occasional | milestone | Small celebration card with confetti |
| Player level up | `Simulation/PlayerLevel.swift:54-57` | XP | occasional | milestone | Small celebration card "Level N", detail "You gained a level", no reward text |
| Feature unlocked by level | `Simulation/LevelGates.swift:77-106`, `UnlockKit.swift:30` | Level reached | occasional | milestone | Unlock popup with confetti and unlock sound, "Take me there" |
| Company feature unlocked (board, research) | `UnlockKit.swift:20-28` | Company age | occasional | notable | Unlock popup |
| New career rank | `Simulation/Career.swift:205-207` | Net worth and goals | rare | milestone | Small celebration card "New rank: X", reward "Title: X". Same card as a level |
| Career goal reached | `Career.swift:198-200` | Goal test | occasional | notable | Goal celebration: checkmark draws, auto-dismiss 1.5 s |
| Ladder goal reached | `Simulation/PlayerGoals.swift:259` | Goal test | weekly | routine | Goal celebration as above |
| Ambition milestone / ambition level complete | `Businesses/Ambitions.swift:217-235` | Path progress | occasional | milestone | Small celebration card; the level-complete one also writes an Inbox mail and a News headline |
| On the rich list (top 100) | `Events/RichList.swift:84-87` | Month end, first time | once | milestone | Title is in `reportTitles`: a weekly report line only |
| Top ten on the rich list | `RichList.swift:88-91` | Month end, first time | once | milestone | Inbox mail from "News", text only |
| Business awards of the year | `RichList.swift:118-170` | Year end | rare | milestone | Inbox mail "Business awards 2031" ("You took home 2 awards") + News headlines; trophy ladder "An award" may follow |
| The Top 50 of the year | `Businesses/Stories.swift` | Year end | rare | milestone | Inbox mail |
| Company finished its first year | `Businesses/FirstYear.swift` | Week 52 of a company | once per company | milestone | Inbox mail from "Your accountant" |
| Weekly record | `WeekReportShell.swift:275-296, 313-345` | Best week | occasional | notable | Trophy glyph line in the weekly report, 12 gold dots, record sound |
| Annual report ready | `Simulation/AnnualReport.swift` | Year end | rare | notable | Inbox document mail |
| Startup founded / launched | `Events/Startups.swift:159-171` | Player action | rare | milestone | Report line + News "X launches." |

### B12. Board and shareholders

| Event | Source | Trigger | Frequency | Weight | Today |
|---|---|---|---|---|---|
| Emergency board meeting called | `Events/JointVenture.swift:389-395` | Partner calls it, 24 hours to vote | rare | crisis | Inbox mail with sev 3 and tone bad: Home alert popup; local reminder "ledger.jv.urgent" |
| Item put to the weekly meeting | `JointVenture.swift:373-376` | Partner proposes | occasional | routine | Inbox mail (sev 2, counts on the Inbox badge) |
| Meeting result | `JointVenture.swift:511-525` | Meeting closes | weekly (in a JV) | routine | Inbox mail |
| Dividend vote / shareholder wants to sell / outvoted / blocked | `Events/Shareholders.swift:113-331` | Quarter, holder moves | occasional | notable | Decision popups ("ask" kind) and report lines |

---

## C. Families that could share one bespoke animation

| Family | Members (from B) | Today | What they have in common on screen |
|---|---|---|---|
| Money arriving | day's sales, big payment, good auto events, dividends, profit share, quarterly results (good), sale proceeds, exit, PE close, deferred money, prizes | Briefing figure, report lines, green "Done"/"Prize paid" notices | A figure that should land in the cash balance; today nothing ever moves to the balance |
| Money lost | fines, audits, inspections, payouts, bad debt, supplier price rises, shipment damage, insurance losses | Inbox mails and red report lines | A figure that should leave the balance |
| A person joins | appointments, partners joining, good hire, candidates found | Inbox mails | A face (Inbox already draws `inboxFace`) |
| A person leaves | quits, resignations, poaching, retirement, partner exit, strike | Red report lines, mails, decision popups | A face that goes |
| A deal signed | offer accepted, contract renewed, stake bought, rival bought, tender won, IPO, big meeting accepted | Report lines and mails | A signature or handshake moment |
| A deal lost | walked away, outbid, contract cancelled, not awarded, buyer went under, client loss | Report lines | The same object, torn or withdrawn |
| Something breaks | breakdowns, ransomware, fire, leaks, cold chain, data leak | Amber decision popups | The asset itself, with damage |
| Authority and law | audits, inspections, investigations, lawsuits, rulings, competition authority, licence reviews, scandal | Mix of red alert cards, decision popups and plain mails | An official letter or stamp |
| Debt and the end | missed payment, covenant, loan called, overdraft, about to be sold, bankrupt, forced sale, game over | Red compact cards, one octagon card, hard cut | An escalating series with one visual language |
| A rival moves | rival opens, price cut, price war, rival bankrupt, group bids, poach | Report lines and Market list | The rival's mark appearing next to yours |
| Weather and world | storm warning, storm damage, forecasts, country events, macro shocks, inflation | Decision popups, mails, News | The sky / the paper |
| Rank and reward | trophy, net-worth milestone, streak, level, rank, ambition, unlock, rich list, awards, record, first year | Two celebration sizes, unlock popup, report line, mails | Already partly bespoke; the rest should join one ladder of intensity |
| Board and vote | emergency meeting, items, results, dividend votes, outvoted | Mails, alert popup, decision popups | A ballot |
| Decision asked / answered / expired | every decision | Amber/blue medium card, green "Done", red report line | The loop the player sees most |

---

## D. Milestone and crisis events that arrive as plain text with no ceremony

1. On the rich list (top 100): weekly report bullet only (`RichList.swift:86` + `Notices.swift:51` `reportTitles` contains "You are on the rich list").
2. Top ten on the rich list: Inbox mail (`RichList.swift:90`).
3. Business awards of the year, including Business of the year: Inbox mail and News headlines (`RichList.swift:164-169`). The trophy may follow later.
4. Company sold by you: report line (`CompanySale.swift:157`).
5. Startup exit: report line and headline (`Startups.swift:456-457`).
6. Big meeting offer to buy up to 49% of a group: one-line mail "An offer is on the table for 3 weeks." (`BigMeeting.swift:273`).
7. Company finished its first year: mail (`FirstYear.swift`).
8. Tender won: report line, because "Award: " is a report prefix (`Notices.swift:47`).
9. New career rank and player level: celebration card identical to a streak, no art beyond the gold ring, level has no reward line (`PlayerLevel.swift:56`).
10. Storm damaged your company: report line (`WeatherEvents.swift:90`).
11. Court case lost: mail from "District court" (`Lawsuits.swift`).
12. Political scandal: mail from "News" (`Misconduct.swift:195`).
13. Customer data leaked: mail from "News" (`Cyber.swift`).
14. Strike: one report line after a green "Done" (`StrategicDecisions.swift:357`).
15. Outvoted, your company sold to a group: mail (`RivalBids.swift:30`).
16. Credit rating cut: mail from "News" and a report line (`StrategicDecisions.swift:376, 696-701`).
17. Ransomware, fire, health scare: the most severe pack events (sev 3), shown in the same amber decision card as "Regulars ask for a loyalty card".
18. Rival opens next to your company: report line and Market list, no mail at all.
19. Payroll short: mail and an Inbox strip.
20. Game over: hard cut, no last moment between the day that ended it and the summary page.
21. Bankruptcy of one of your companies: a compact red card identical to "Missed loan payment".
22. Decision expired with the worst passive answer applied: one report line.

---

## E. Every existing celebration and where it fires

| Celebration | Where it fires | Visual |
|---|---|---|
| Trophy | `Trophies.check` (`Events/Trophies.swift:170-174`) adds `kind: "trophy"`; taken in `advanceOneDay` (`GameStore.swift:476`) and `refreshPending` (`:534`); shown by `CelebrationPopup` | Full screen, 110 gold confetti, trophy thumbnail in a 5 pt gold ring, Claim |
| Net worth milestone | `Milestones.swift:33`, art `milestone.networth` | Full screen with `GoldRingMark` 150 pt |
| Profit streak | `Milestones.swift:44` | Small reward card, 64 pt gold ring, confetti 46 |
| Level up | `PlayerLevel.swift:56` | Small reward card |
| New rank | `Career.swift:207` | Small reward card |
| Ambition milestone and level | `Ambitions.swift:219, 232` | Small reward card |
| Ladder goal | `PlayerGoals.swift:259` | Goal card: green check draws, auto-dismiss after 1.5 s, flies off upward |
| Career goal | `Career.swift:200` | Goal card |
| Feature or company unlock | `UnlockKit.swift:20-35`, `UnlockPopup` | Accent disc, confetti, unlock sound |
| Luxury purchase | `GameStore.tellLuxury` `:709`, luxury notice | "Acquired" crown card, gold reveal, confetti |
| Weekly record | `WeekReportShell.swift:313-345` | Trophy glyph + 12 gold dots in the weekly report, record sound |
| Box reveal (store, not a game event) | `Features/Store/BoxView.swift:425` | Confetti scaled by rarity |
| Shared reward reveal | `Design/RewardThumb.swift:405-423` `showRewards` | Reward card for outfits, mission finds and server gifts |

Celebrations are capped at 12 pending (`Celebrations.limit`, `GameCore/Celebrations.swift:24`) and deduped by kind + title while pending. All celebrations from one day play the same single `SoundCues.goal` and `Haptics.goalDone()` once (`GameStore.swift:477`).

---

## F. Dead, broken or unfinished

- `homeEvents` (`GameStore.swift:205-209, 516-521`) is filled every day with payments, loans repaid, went-well lines and celebrations, and no view reads it. A Home event feed was built and never drawn.
- `paymentNotice` (`GameStore.swift:194, 510-515`) is set when a big customer payment lands and no view reads it.
- `phoneAlerts` (`GameStore.swift:969`) and `PhoneAlerts.all` (`Core/PhoneAlerts.swift:17-35`) build weather and severe-decision alerts for the Phone and nothing calls them.
- `RedAlertPopup` hard-codes the title "About to be sold" (`GamePopups.swift:257`). It is right today only because `FailureWarnings.warn` is the sole place that sets `isAlert`; the message title then repeats it underneath. Its queue lives in memory (`redAlerts`), so a quit before it shows loses it for good; the message is also never marked `alertShown`.
- `OutcomePopup` is always green "Done" with a checkmark (`GamePopups.swift:161`), and `announceDecision` always plays `Haptics.success()` (`DecisionAnswerKit.swift:82`). Bad results read as success.
- `HomeAlertPopup` uses a warning triangle in amber for non-bad alerts (`GameStore+Popups.swift:72`): a neutral note from the Tax office or Your broker arrives as an amber warning.
- `HomeDecisionPopup` and `DecisionPopup` pick different tones for the same message (`HomeDecisionButtons.swift:16` amber or blue by tone; `GamePopups.swift:196` always amber).
- The Daily Beat marks its filler messages with `filler` (`DailyBeat.swift:73`) and the app never reads it, so a filler loyalty-card question and a real union dispute look the same.
- Decision bodies for strategic and misconduct events put three numbered options in one paragraph ("1) ... 2) ... 3) ...", `Misconduct.swift:257-262`), while the buttons below carry only the short labels.
- `CelebrationPopup` draws two trophy badges on the small card: the ring icon "trophy" from the compact header (`ReportPrompt.swift:125`) and the gold ring or thumbnail in the body (`:151`).
- Game over is a plain `if/else` switch (`RootView.swift:23`): the GameShell disappears in one frame.
- `MessageRoutes.classify` drops "Milestone: ..." from Ambition but `Ambitions.swift:234` also writes "... complete" mails that are not dropped, so an ambition level gives a celebration and an Inbox mail and a News headline for the same fact.
