# Mac test runs

## A new player CAN reach the first Home (the tour was wrong, not the game)

- Stopped at: founding, step 5 of 5 "Sign". The button stayed "Sign above first".
- Why: the test helper `signFounding()` drew on the signature box without scrolling to it. The box is below the first screen on a 6.3 inch phone; XCUI reported it "hittable" anyway, so the stroke landed outside the visible page.
- Proof: with the helper scrolling until the box is clear of the bottom bar, the same walk on an erased simulator founds the cafe and reaches Home (pictures A12, A13). Tree `9f51607cf` + the `import Countries` line (already on newer heads) with `OnlineConfig.useServer = false` (stand-in server, nothing touches the live one).
- Fixed in `LedgerUITests/LoopTourKit.swift`, committed here. A person has to scroll to sign; the yellow "Scroll down." coach line says so.
- Still skipped after Home in the same walk (under study with the pictures): tutorial price, hire, equipment, suppliers.
- Also seen: founding, face step, hair tab is 3 pt wider than the phone on each side (Back, STYLE, the swatches and Next run from -3 to 405 on a 402 wide screen).

## Build 76 candidate 9f51607cf

- Compile: **9f51607cf does not compile as it is.** `native/App/Ledger/Features/Build/SupplyContractPage.swift:80` `cannot find 'Figures' in scope`. One line added: `import Countries` at the top of that file. With it the app and both test targets build. Everything below is 9f51607cf plus that line (commit "Candidate 9f51607cf: import for SupplyContractPage").
- Start, five tabs, Next day x3 (upgraded game): **pass**. Home date turned after every day (8, 9, 10 Oct). Group is locked below level 7. No crash.
- Upgrade from a build 74 save (main b19506a26): **pass**. Same player, company and money (net worth £7,596, bank £2,238), then three days.
- Upgrade from a build 75 save (1269ab0b0): **pass**. Same player, company and money (net worth £7,103, bank £6,213). Build 75 itself still showed 5 Oct after two days (the old fault); the candidate opens on 7 Oct and turns to 8, 9, 10.
- Fresh install as a guest, founding a first company: **pass**. Bakery, loan £40,216, grant £1,883, £3,714 from savings, £3,286 left; three days, date 6, 7, 8 Oct.
  - Smaller flaw: the first-company page says the bakery costs £94,250, the signing page totals £45,813 for the default choices.
- Map, debug build on this Mac, measured on video (release is much faster):
  - Small game: ground and plots first, buildings about 5 s later. No blank or black seen.
  - Large game (test setup, `-showcase-rich`): a complete drawn map appears within a second of the skeleton, **but about 8 s later the whole map turns into a blur for about 9 s**, then redraws as ground and plots, buildings about 6 s after that (about 24 s from the tap). Nothing turns black on the Map. The first picture is a different state from the second (no home or business on it), so the scene is replaced, and replacing a scene throws away every drawn tile. **This is a fault against "the map never goes blank once shown"; I have not changed the candidate for it.**
  - The black screen of about 20 s is at app launch of the large test game, before the splash, not on the Map.
  - A release build of an earlier commit (f7232ba74) showed a new player's map fully drawn by the first picture after the tap. Release ignores the test setups, so the large game is not measured in release.

## Engine suite on `1269ab0b0` (group b): 3,975 tests ran, 42 skipped, 7 red, 6 classes cut off at 15 minutes

| Class | Test | Reason from the log | Group |
|---|---|---|---|
| DayLoopTests | testTheBestMoveByExpectationEarnsMoreThanTheWorstOverManyDays | top -63 is not greater than bottom 511 | balance |
| FailureAndGrowthTests | testCarelessPlayEndsInBankruptcyWhenTheAccountGoesRed | LT taxIgnored: no bankruptcy within 5 weeks of the account going red | balance |
| ScenarioTests | testFranchisorGetsUnitsAndRoyalties | no applicant signed within three years | balance |
| StoreForecastTests | testTheForecastStaysWithinTheBandOfTheRealYear | kiosk 7 oslo/4: -583,179 against -1,386,985, band 379,601 | setup |
| MoneyLiteralLintTests | testNoUnscaledMoneyLiteralsInTheEngine | `BoardQuestions.swift:15` 1_000, `:16` 2_000 (money, to scale); `GroupYearGoals.swift:86` "2009" is the thin space `\u{2009}`, not money | lint |
| GoldenSaveGeneratorTests | testTheCurrentFormatGoldenSaveIsWhatTheGeneratorWrites | saved golden file differs from the generator | golden save, last |
| LateGameBalanceTests | testNewPlayerRulesNeverCostAndStopAfterSixtyDays | 60,300 < 62,847: the old test, already corrected in `17db01ebb` | done |

The five classes cut off at 900 s were rerun one at a time and are all green: BalanceGuardCityTradesTests (1 test), BalanceGuardTests (5), CityInsightTests (3), PlaytestTests (3), StartChoicesTests (13). PriceCeilingTests was not rerun (CI leaves it out) and BalanceProbe not run. Red on `1269ab0b0` is therefore the 7 in the table.

## App unit tests: 1,049 run, 6 tests red (87 failed assertions), no crash, 24 min

Tree: `next-build` 885e6c8f4 + `mac-map` + `mac-films` + the two app fixes. Simulator iPhone 18 Pro, iOS 27. UI tests compiled, not run.

| Class | Test | Failed checks | First message | At |
|---|---|---|---|---|
| CompactPageTests | testAManageTileStaysCompact | 1 | XCTAssertLessThanOrEqual failed: ("96.0") is greater than ("92.0") | LookTests.swift:195 |
| CompanySettingsPagesTests | testSetupSummaryCountsWhatIsStillNeeded | 1 | XCTUnwrap failed: expected non-nil value of type "Company" | CompanySettingsPagesTests.swift:46 |
| ListingPictureTests | testAPlayersVehicleShowsAVehicleOfItsKind | 12 | XCTAssertTrue failed - boat | ListingPictureTests.swift:68 |
| ListingPictureTests | testEveryTradeGoodAndMaterialHasAPicture | 15 | XCTAssertTrue failed - good potatoes | ListingPictureTests.swift:96 |
| MBEventFamilyTests | testEveryLibraryEventHasAFamilyIcon | 57 | XCTAssertNotNil failed - vet_outbreak | MBEventFamilyTests.swift:15 |
| PageWidthTests | testHomeFits | 1 | XCTAssertLessThanOrEqual failed: ("365.0") is greater than ("320.5") - home header at 320.0 | PageWidthTests.swift:119 |

## App compile fixes (both were broken on `next-build` itself)

- `MB.Space.card` used by nine Group cards but never defined: added as 14.
- `NavRoute.cityStreet` missing from `homeTab`: added with the other city pages under Build.

## Decisions

- Only the two fix commits are on `claude/mac-fixes`, on top of `next-build`; the `mac-map` and `mac-films` merges stay in my local work branch.
- This session cannot send messages to the coordinator; this file is the report.

## Screens at `9a1ac1e0a`: what looks wrong (sheets on `claude/mac-shots`, `screens/9a1ac1e0a/`)

iPhone 18 Pro, stand-in server. Added area by area.

### firstrun
- 02 terms: the terms text runs behind the "Accept and continue" button and the age line; both overlap the text.
- 04 face, hair tab: page wider than the phone (header, tabs, tiles and Next cut at both edges).
- 03 to 07: the founder card shows three empty dashed boxes, still there once the name is filled in.
- 09 trade choice: the coach line lies over the "Open a convenience store" button.
- 11, 12 founding: the coach line covers a premises card, and on the sign step the page header.
- 12 sign: the drawn signature is a very pale line on white, hard to see.
- 25 and 23: Manage says "2 missing" licences and "1 missing" equipment while Today says "Nothing waits for you."
- 26 café sales: "Accounting hours runs out today" on a café that sells coffee, pastry and lunch.
- 29 locked Store tab: the Group page stays up (Group highlighted). Not yet checked by hand.
- 13, 14, 20: the tour stayed on "Company founded" (test timing), so 15 to 19 and 21 are missing; to be rerun.

### home
- Group, People: "£9.2k a month" for 3 people; the gym's Team page says "£11.2k a month" for the same 3.
- Group, the gym: "Sales £0 this month" and "£0" on its tile, while Home shows +£119 today and the company shows £5,517 sales in 7 days (game date 2 Feb, so it may be month to date).
- Group, People: the heading reads "work for you, £9.2k a month" above the number 3.
- Home, level 30 with £16m: still shows the "First steps 4 of 5: Open your first business" card.
- Found a company, every trade: several trades share a picture of an empty room or lot.

### company
- Cafe Sales: "Accounting hours runs out today", and Supplies lists accounting, legal, marketing and temp staff hours as under a day left. The gym says "Legal hours runs out today".
- Sales item page (13): only grey placeholder bars and no title; nothing loaded when the picture was taken.
- Customers rating: "3,1 of 5" on Today, "3.1" on the look page (UK game).
- Logo choices (21): the label "Bakery and pas.." is cut off.
- Worker page (26): the photo is black and white, the same person in the team list is in colour.

## Backdrop fix `a8258de7b` (`claude/w-a-backdrops`)

- `PictureLoadTests`: 4 of 4 pass. With the old `EmptyView()` line, `testABackdropStartsLoadingWithNothingCached` fails 3 times (gold.backdrop.brickloft, screen.brickloft, screen.skylinewindows).
- Sheets: `claude/mac-shots`, `backdrops/after/`. Nothing looks stretched.

| Picture | Painted picture shows | Text easy to read | Sharp |
|---|---|---|---|
| Home, default | yes, very faint | yes | yes |
| Setup, face step | yes (city skyline) | yes | yes |
| Group, default | yes, very faint | yes | yes |
| Store row "Your Home could be here" | yes, all three | yes | yes |
| Preview Skyline windows | yes, dark; grey mock bars over it | yes | yes |
| Preview Brick loft | yes | yes | yes |
| Home with Skyline windows | only the strip behind the header; the sheet covers the rest | yes | yes |
| Home with a second bought background (city street) | only behind the header | yes | yes |
| Group with that background | yes, behind the total | yes | yes |
| Banner tab | "None" and Brick loft yes; "Blue rotunda" is a flat dark rectangle | yes | yes |
| Profile | no: plain navy although a background for "every screen" is equipped | yes | - |

- Brick loft could not be equipped: its preview says "Reach level 8" to a level 30 player and has no button, while the Banner tab lists Brick loft as "Yours". So there are two bought backgrounds plus the default, not three bought.

## The two questions

- (a) Locked Store tab: the test did tap it. In the code (`RootView.tap`, `GameStore.selectTab`) a locked tab other than Group stays on the current page and posts "Store is locked"; only Group opens a page while locked. So firstrun-29 is expected. The notice itself was not captured.
- (b) Results: the tab works (checked: from Manage > Sales it opens Results). company-15 and 16 were the test: after Marketing the page is scrolled and the Today / Manage / Results strip has scrolled off the top, so there is nothing to tap. The strip does not stay pinned.

## Screens at `a8258de7b` (backdrop fix in), `screens/a8258de7b/`

### home, money, apps
- Home, Group and People: same findings as at `9a1ac1e0a`; painted backdrops now show, faint but readable.
- Bank, statements and list: several rows of "£0" ("Sales at the till", "Marketplace purchase").
- Invest, Luxury, Marketplace, AirStay, Auctions (empty state), Reviews: nothing wrong seen.

### manager (a company run by a manager)
- Team: "1 person · £7.1k a month" above a list of two people (manager £3.2k, barista £2,621).
- The barista has initials "TB" instead of a photo.
- "How free George is": new hires and purchases reads 30,881 a week, but the line under it says "£2,280 left". Profit target 880 a week there, £65 on "What George did".
- Pay talk: "Pay now £43,342" while his pay is £3,200 a month; the line "Every change is agreed here" is cut in half by the offer panel.
- Manager quote: "Covers is below where it should be."
- The tour did not reach the manager talk, worker, hire, suppliers, equipment, sales, price or campaign pages of this company (C44, C48 to C60); they are listed in the sheets' README.
