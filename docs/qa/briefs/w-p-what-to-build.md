# Brief: what-to-build

PACKAGE "what-to-build": What will you build: only what the town allows, with the price in view
Notes from the planner: A package of its own so the town rules get full care. All of it is FundingStartScreen and the funding row in FundingPlaceSection.swift, plus FundingWords in FundingModel.swift.
Not yours: LookPage.swift and the bottom bar (design-kit repairs the white bar, the cut 'Who can lend' and the hard edge under the header, faults 84, 85, 86): only pass a new title and detail. CityPlacePanel.swift is place-pages'.
Nothing is removed: all 13 kinds, both floor buttons, both lender choices and every funding-* identifier stay.

The town rules already exist as engine reads, no engine change needed: CityZones.category(BuildingKind), CityZones.refusal(category, at: place, ...), CityZones.maxFloors, CityZones.flatsRefusal and zone.flatsFrom; the place comes from store.cityMapSummary(key)?.read?.place(placeID). The server stays the judge (CITY_ZONES.md): the quote can still refuse.
- 77, 82: allowed kinds first and tappable; the others below, dimmed and compact, with the engine's own sentence as the row detail; preselect an allowed kind instead of the fixed 'apartments'.
- 79: floors stop at the town's limit and homes start at flatsFrom; 'At most N floors here'; buttons disabled at the limit.
- 78: show FundingWords.refusal(error) in place of the waiting note; funding-start is disabled while there is no quote.
- 81: one BuildingPicture of the chosen kind and floors above the price (store.buildingPicture, as the use-change page does).
- 80, 83, 76, 87: title 'What will you build?' with the address and town; 'Shops', and 'Shopping centre' only from 1200 m2 (land_m2 * 6 / 10 * floors); 'Borrow from friends or anyone to pay for the building'; the town's real name (the lookup HostedEventPages.swift has), not the capitalised id.
Tests: a kind the zone forbids is listed as blocked with its reason and cannot be started; floors stop at the town limit; no quote, no start.
Waiting for an owner picture, not built now: a picture-card picker with cost and earnings per kind, and one screen with picker, picture, price and button (81, 82). The lenders' share as a figure only if the server gives one.
Your files: native/App/Ledger/Features/Build/FundingPlaceSection.swift, native/App/Ledger/Features/Build/FundingModel.swift, native/App/Ledger/Features/Build/FundingKit.swift

Repository: the iPhone game "Magnate: Business Tycoon": a SwiftUI app (native/App/Ledger) over a pure-Swift rules engine (native/Engine), and a Supabase server. Read CLAUDE.md first; look your area up in native/plans/FILE_MAP.md and GAME_MAP.md.
THE OWNER tested the game on an iPhone and sent screenshots with these words: "There's a bit much happening everywhere. Something's are cheaply made like logos and colors when backdrops exist and properly made logos"; "There's too much happening especially considering there are no real players playing and the city is fully built already."; "The plots are wrong for buildings that are prebuilt, cheap residents screens. Game decides for you what needs to be built." Earlier: "Let some fresh air in", "proffesional and rich not like a cheap knock off". Readers traced every fault to the code (the screenshots themselves are private and not in this public repository; the words below describe them).
A FIRST FIXER STARTED and was stopped by a usage limit. Its work so far is on your branch. START by reading it: git fetch origin claude/w-p-what-to-build && git checkout -B claude/w-p-what-to-build FETCH_HEAD, then git log and git diff against origin/claude/next-build. Keep what is good, finish the rest. Merge the newest origin/claude/next-build into it before you go on.
OTHER TEAMS work at the same time on branches claude/w-o-<name> and claude/w-p-<name> (git ls-remote --heads origin 'refs/heads/claude/w-[op]-*'). Before your last push see what each changes compared with origin/claude/next-build (git diff --stat origin/claude/next-build...<branch>); if one changes a file you also changed, merge it into yours and settle conflicts keeping both changes. Say which you merged.
THE COORDINATOR'S RULINGS (some are for other packages; follow those that touch yours):
THE COORDINATOR'S RULINGS (they come from the owner's words and decisions; follow them):
MAP, PLOTS (map-plots):
- The plot comes from the building, never the other way round. A prebuilt place's lot is the building picture's ground shape plus a yard; the picture never reaches outside its lot; lots never overlap each other, a road, water or a neighbour's picture; field stripes and ground patterns stop at lot edges and roads.
- One drawing scale for buildings across the map, so sizes differ by kind as in life (a house small, flats bigger, a factory or farm much bigger). A farm's lot holds the whole farm (house, barns, fields). No building picture is shrunk to squeeze into a square that is too small: give it the room it needs in the city plan instead. Lots are not perfect squares (owner: plots and buildings are never perfect squares), but they must contain their building.
- The selection outline follows the lot on the ground and is drawn BEHIND the building picture; the status badge is not drawn on the selected place; nothing unexplained (a stray dot) is drawn on a plot.
- Put the geometry rule in pure code that tests can check for EVERY place of every bundled city: picture ground inside lot; no two lots overlap; no lot crosses a road; one scale. Prefer engine code (tests run on Linux); app unit tests under native/App/LedgerTests otherwise.
MAP, CALM (map-calm): the owner finds the map far too busy and has now DECIDED (25 Dec): the city keeps its full size, and the map is "calm until you ask". Build it so, with every threshold in one settings struct:
- Far away: districts and the player's own places only: district names (each name once, at most about twelve on screen) and the layer's soft tint; no mark per plot, no price tags, no white plot outlines.
- Middle distance: streets and the player's own places; free places are small quiet marks (a dot or a faint outline), with no tags and no tick or cross.
- Close: single places, with their price tag.
- Price tags and tick or cross marks otherwise appear ONLY when the player taps a place (that place) or searches or filters for something (then the matches get tags, the best first, never overlapping). The game does not suggest places by itself: the owner did not choose suggestions.
- A layer colours the ground softly (green good, red bad) with its own small legend; it puts no mark on every plot. One layer at a time (decided): choosing a layer switches the other off; nothing from another layer's legend shows. A layer with nothing to show says so in one calm line and is not offered as if it worked.
- "Bad" is never a first-aid kit: use a plain mark in the loss colour (a cross in a circle or a minus); good stays a tick. Everywhere, cards and rows included.
- The header (city name, the line under it, round buttons, chips, legend) has its own soft backing; no name, tag or mark is drawn under it; chips never run off the right edge (they scroll inside a clipped row with the chosen chip in view).
- Names are unique within a city; a name is never cut by another name (drop the less important).
PLACES AND PEOPLE:
- A free place has no residents; the card and the residents page always agree. Residents fit the home (one household in a house; flats by size). No cut-off face; two people in the same home never share a face picture.
- The PLAYER decides what to build: who is looking for a home is advice. Every row can be chosen, the most wanted is marked as such, and "Something else" leads to everything the zone allows. A page that lists kinds of building offers only what the zone allows (or shows the rest greyed with the reason), with a picture, the cost and what it would earn.
- No dead ends: a tile whose page would be empty shows the state on the tile and leads to the next useful step (a business that rents shows its rented place).
- A plot page: one main action first ("Build here"), figures that mean something for bare land only, the picture whole.
PEOPLE AT WORK: every fact has ONE source. Pay compared with the city's going wage decides both the "above or below" line and the mood reason; hours are written the same way everywhere; "No raise yet" when there has been none; a course is not offered to someone at the top skill; a chip and the sentence beside it never disagree.
LOOKS: a look sold or offered must show its own real picture in its preview (the game has painted backdrops, real logo pictures and real card pictures: use them). Do NOT remove any look, colour or logo in this job; where a look has no real picture, list it in docs/qa/ART_NEEDED.md with its id and the picture needed, and leave its redesign to the approved mockup.
CITIES: a country starts with its capital open; the next town opens by the rule in docs/CITY_ZONES.md; a player who already owns or rents in another city keeps access to it.
EVERYWHERE: nothing wider than the phone; the last row never hidden under the bottom bar; a page and the bottom bar share one colour mood (pages follow the player's backdrop palette); no decimals for money of 10 or more; plain words.
HOW TO WORK: push ONLY to claude/w-p-what-to-build (no force, no other branch, no pull request). Read code before changing it; reuse existing components. NOTHING IS REMOVED: no feature, rule, choice, look, test or accessibility identifier (python3 native/tools/ci/keep-guard.py must pass; native/plans/REMOVALS.md is not yours to edit). Every new control gets an accessibility identifier. The owner's rule: every reported bug gets a test that FAILS before the fix and passes after, wherever a test can express it: engine tests run on Linux (cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --filter <Suite>; install with native/tools/install-swift.sh if missing; only the suites you touch), app unit tests under native/App/LedgerTests and UI tests under native/App/LedgerUITests run later on a Mac. You cannot compile the app here: check every call against its real declaration and list what you are unsure of. If you change engine numbers or stored state, old saves must still load (add a test).
Before each push: native/tools/parse-check.sh, python3 native/tools/ci/design-guard.py, python3 native/tools/ci/keep-guard.py, python3 native/tools/ops/file_map.py (commit its result). One line per fault in native/plans/OWNER_REQUESTS.md under "25 Dec: the owner's newest screenshots, package what-to-build". Commit in small steps, adding files by name (never "git add -A"), ending each commit message with the two lines "Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>" and "Claude-Session: https://claude.ai/code/session_01NCfzHWMfwnYRYTVRfQcaa4". Push after each solid step, so nothing is lost if you are stopped.
Nobody will answer questions: decide, and write the decision and the reason in docs/qa/RULE_CHOICES.md.
YOUR FINAL MESSAGE: per fault number: fixed (how, which test) or not and why; branches merged; files outside your list; compile doubts; pictures a Mac should take to confirm.

THE FAULTS (9):
1. [IMG_3924, words] 'Friends or anyone lend, you build' is broken English for a child.
   where: native/App/Ledger/Features/Build/FundingPlaceSection.swift:37
   cause: Clipped wording.
   proposed fix (check it): Change to 'Borrow from friends or anyone to pay for the building'.
2. [IMG_3925, rule] The list offers all 13 building kinds (Casino, Hotel, Factory, Farm, Data centre...) even where the town rules forbid them, although the plot's own page says what is 'Allowed here'. The game does not decide or narrow what can be built.
   where: FundingPlaceSection.swift:133-137 (fixed 'kinds' array) and :162 (ForEach over all of it). Compare CityPlacePanel.swift:308 'Allowed here:', filled from CityZones.allowed (CityMapReads.swift:227).
   cause: The screen never asks the zone rules. The server does (city_build in 0207_city_zones_rules.sql raises zone_refused), so a forbidden pick can only fail.
   proposed fix (check it): Read the CityPlace through store.cityMapSummary(key)?.read?.place(placeID). For each kind use CityZones.category(BuildingKind) and CityZones.refusal(category, at: place, ...), plus zone.flatsFrom for house and flats. Keep all 13 rows and identifiers. Allowed rows go first and stay tappable. The others sit below, dimmed, with the engine's own reason as the row detail. Preselect an allowed kind instead of the fixed "apartments".
3. [IMG_3925, rule] For a forbidden or impossible choice the price never arrives: 'Asking the city for its price.' stays for ever, and 'Start collecting' is still enabled.
   where: FundingPlaceSection.swift:187-203; supabase 0350_together_app_reads.sql:30-50 (venture_quote probes city_build_as).
   cause: 'quote = try? ...' throws the server's reason away, and a failed request looks the same as a loading one. The button is disabled only while 'sending'. PlotScreen.swift:118 also offers the screen on any plot with no build project, while the server rejects a built or used plot as unsuitable_place.
   proposed fix (check it): Catch the error and show FundingWords.refusal(error) in place of the waiting note; the zone_refused hint is already a plain sentence (SupabaseWire.swift:135). Disable 'funding-start' while quote is nil.
4. [IMG_3925, rule] The floor buttons go from 1 to 40 with no hint of the town's limit (4 in Suburbs, 5 in Old town, 8 Riverside) or of the rule that homes in the Commercial zone start at floor 2.
   where: FundingPlaceSection.swift:177-181
   cause: Hard-coded max(1, ...) and min(40, ...).
   proposed fix (check it): Clamp with CityZones.maxFloors(area, block, lot, ...) and zone.flatsFrom, and say 'At most N floors here' beside the count. Keep both buttons and identifiers, disabled at the limit.
5. [IMG_3925, words] The title 'Collect money' sits over a bare list of building kinds, so it is unclear what is being chosen.
   where: FundingPlaceSection.swift:142 (title), :159-160 (heading 'What will you build?' that scrolls away)
   cause: The page is named after the money, the first thing to choose is the building, and the question is only an in-scroll heading that disappears under the fixed header.
   proposed fix (check it): Title the header 'What will you build?' or 'Raise money to build', with the plot's address and town as detail. Keep the 'funding-start-page' identifier.
6. [IMG_3925, art] Twelve rows share the same building icon, with no picture, size or price to tell them apart. It reads as cheap and bloated.
   where: FundingPlaceSection.swift:162-175
   cause: Each row is FundingRow with detail "" and MBIconView(.building). Real building art exists (GameStore.buildingPicture in BuildingPicture.swift, used by CityUseChangePage.swift:60-68) but is not used here.
   proposed fix (check it): Repair now: show one BuildingPicture of the selected kind and floors above the price, using store.buildingPicture(ref, kind:, floors:) as the use-change page does, and use smaller rows with the reason text for blocked kinds. A picture-card picker with cost and earnings per kind is a new layout the owner should see first.
7. [IMG_3925, needs-design] No cost in view and no earnings at all. The price, 'To be raised' and 'Start collecting' are below 13 rows, floors and lenders. 'A share of the profit' is never given as a figure.
   where: FundingPlaceSection.swift:158-203
   cause: One long form stacks every choice before the result.
   proposed fix (check it): A mockup first (compact kind picker, then picture, price and button on one screen). Without a new layout: allowed kinds first and blocked rows compact, so the price is nearer; state the lenders' share as a number if the server rule provides it.
8. [IMG_3925, words] 'Shopping centre' is offered on a small 2-floor plot, while the plot and town pages call the same thing 'Small shops'. 'Parking' is called 'Parking houses' there.
   where: FundingPlaceSection.swift:134-136; city.json categories; 0307_together_owner_rounds.sql:15-16
   cause: The private kinds list labels kind 'shop' as Shopping centre. The server makes a centre only when the floor area reaches centreMinM2 (1200).
   proposed fix (check it): Label it 'Shops' (VentureWords.kind), and say 'Shopping centre' only when land_m2 * 6/10 * floors is 1200 or more.
9. [IMG_3925, data] The town name under the title is the internal id with a capital letter. Stavanger happens to read right, but Stockholm and Copenhagen would show 'Sthlm' and 'Cph'.
   where: FundingModel.swift:53 (static func city { capitalized }), used at FundingPlaceSection.swift:142
   cause: FundingWords.city never looks up the city's real name.
   proposed fix (check it): Use the existing lookup in HostedEventPages.swift:34 (cityName(key, store:)).

END OF BRIEF
