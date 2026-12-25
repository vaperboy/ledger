# Brief: map-calm

PACKAGE "map-calm": Calm map: one view at a time, few tags and names, clear header and legend
Notes from the planner: SHARED FILES: map-plots edits CityMapScene.swift, CityMapPainter.swift and CityTerrain.swift at the same time.
Yours: CityMapView.swift, CityMapSurface.swift, CityMapData.swift, CityAreaCards.swift, CityGroundTexture.swift, CityMapVans.swift, RoadMap.swift; in the scene CityMapDetail, CityMapPin, CityMapHeat, the labels, pins and heat built in init, scene size; in the painter draw, lay, drawGrass, drawHeat, drawVerdicts, mark, drawMarks, drawWords, word, drawPins, pill, bubble, drawTag, tag, drawRoads, drawJunctions, drawCars, drawPerson; in CityTerrain.swift ripples and waterways.
Not yours: lot shapes, drawItem, standing, plot, glow, the faded and lifted flags, CityStreetscape.swift, CityPictures.swift. Two meeting points: in standing() you may change only the conditions of its last three lines (flag, free dot, sign word); in draw() map-plots adds one line after lay(scene.ground, context) for its streetscape list, so leave that line and its neighbours alone and put your patch rules inside lay().
Pass new inputs through new init parameters and your own stored properties, not through CityMapItem. Work that costs time belongs in the scene, not in each tile. New tests go in a new test file. No engine edits: the rating rules and CityInsight tests stay. Design files belong to design-kit (MBIcon.swift, CityMapTones.swift): existing icons and tones only.
Nothing is removed: every layer, filter, pin kind and identifier stays (city-layer-*, city-layer-vans, city-filter-*, city-legend, road-panel-close). build-overview-open, city-list and city-more are tapped by FeatureToursBuild.swift and ScreenShotsTests.swift: update those if a button moves.
Target: docs/mockups/map-first-open.jpg and map-first-open-taps.jpg. Owner: 'calm until you ask', the full city shown calmer.

1. One view at a time (164, 189, 237, 165, 166, 190, 238): Vans on clears layer, traffic and jobs; picking a layer or Jobs turns Vans off. With a layer or Vans on, draw only that view plus the player's own home and business bubbles: no price pins, names or job pins. The deliveries line shows only when vans are out; else 'No vans out now. Vans drive when a supplier delivers to you.'
2. Marks and wash (88, 89, 99, 117, 170, 191, 206, 214, 235): at city distance (CityMapDetail.city) the wash only; closer, ticks on the place's own centre, thinned with the CityMapPin.ranked grid; no crosses on Prices and Free, few elsewhere; wash once per cell, smaller, no yellow, fainter far out; nothing under the header band.
3. A selected place (219, 220, 222, 234, 236): no verdict marks, a fainter wash, and no pins or tags but its own. Either bring the selection to the painter, or move marks, pins and names into a layer that follows the zoom like jobPins and vanLayer (112). Decide once and use it for points 2 to 5.
4. Names (93, 105, 118, 171, 173, 192, 193, 194, 195, 209, 211, 215) and repeated names (94, 106, 119, 172, 196, 210): rank labels like pins, heart first; skip one that meets a pill or another name; 13 pt on screen; about 8 to 12 at city distance, more closer; none while a layer or Vans is on; none for a district without a built place. Each name once per city, the one nearest the heart, done in the label list only (no engine change, no fall-back to a repeated area name). Test: the shown names are unique.
5. Pins (92, 107, 174, 175): widest spacing far out, a cap per screen, places the player can afford first; 'Buy 2M kr' and 'Rent 12,2k a month'. Own places (100, 113, 114, 122): the bubble at every zoom, drawn after the marks, home glyph in CityMapTones.sign green inside the gold frame, the trade picture in business bubbles, the home pin only for the player's real home (today every owned place without a lease sign counts as home).
6. Distance (120, 128, 203, 213, 216, 212, 218, 241): minimum zoom from the built bounds, never under 0.2; main roads only at city distance; in lay() skip paving, square, asphalt, stripe, hedge and flower tones at city distance; water and grass textures far out after checking tile time; free dots only in the Free view and never on the selected place; people only close.
7. Header and legend (95, 104, 180, 181, 199, 204, 90, 91, 123, 124, 125, 167, 168, 169, 197, 198, 239, 96, 115, 116, 130, 182, 205, 240): glass solid past the title line; the More row closes after a choice; one list button. Legend in the glass style, sized to its words, three words per layer (Customers: Many pass by, Some, Few; Prices: Cheap, Usual, Dear for you; Free: say what the one thin outline that map-plots draws means). Keep city-legend and its spoken sentence. Customers headline as in the approved picture: 'Who walks past, today'. The X icon (.close) in the legend and in CityNoiseRows, CityLandRows and CityReputationRows. The Customers chip gets .team or .people; Traffic gets an existing icon that is not the truck (MBIcon has no road or car icon).
8. Traffic card (101, 102, 103) in RoadMap.swift: plain reasons, a retry, the same X in every state, the legend inside the card and only when there is a state. Whether migration 0386 is live is for the coordinator: fixers do not touch the live server.
9. Card height (227): only in CityBottomPanel, so that the title and the main button show in the peek.
10. List rows read CityMapText.state. Change its free sentences to the ones place-pages puts on the card: house with residents 'The city owns it. N people rent here.', house without 'Free, the city sells it', other building 'Empty. Rent it from the city'. Leave the rest of CityMapText.state and figure as they are.
Waiting for an owner picture, not built now: a new header layout (104).
Your files: native/App/Ledger/Features/Build/CityMapScene.swift, native/App/Ledger/Features/Build/CityMapPainter.swift, native/App/Ledger/Features/Build/CityTerrain.swift, native/App/Ledger/Features/Build/CityMapView.swift, native/App/Ledger/Features/Build/CityMapSurface.swift, native/App/Ledger/Features/Build/CityMapData.swift, native/App/Ledger/Features/Build/CityAreaCards.swift, native/App/Ledger/Features/Build/CityGroundTexture.swift, native/App/Ledger/Features/Build/CityMapVans.swift, native/App/Ledger/Features/Build/CityMapLife.swift, native/App/Ledger/Features/Build/CityMapCache.swift, native/App/Ledger/Features/Services/CityMapPins.swift, native/App/Ledger/Features/Roads/RoadMap.swift, native/App/Ledger/Core/Online/RoadService.swift, native/App/LedgerTests/CityMapSceneTests.swift, native/App/LedgerTests/CityMapDetailTests.swift, native/App/LedgerUITests/FeatureToursBuild.swift, native/App/LedgerUITests/ScreenShotsTests.swift

Repository: the iPhone game "Magnate: Business Tycoon": a SwiftUI app (native/App/Ledger) over a pure-Swift rules engine (native/Engine), and a Supabase server. Read CLAUDE.md first; look your area up in native/plans/FILE_MAP.md and GAME_MAP.md.
THE OWNER tested the game on an iPhone and sent screenshots with these words: "There's a bit much happening everywhere. Something's are cheaply made like logos and colors when backdrops exist and properly made logos"; "There's too much happening especially considering there are no real players playing and the city is fully built already."; "The plots are wrong for buildings that are prebuilt, cheap residents screens. Game decides for you what needs to be built." Earlier: "Let some fresh air in", "proffesional and rich not like a cheap knock off". Readers traced every fault to the code (the screenshots themselves are private and not in this public repository; the words below describe them).
A FIRST FIXER STARTED and was stopped by a usage limit. Its work so far is on your branch. START by reading it: git fetch origin claude/w-p-map-calm && git checkout -B claude/w-p-map-calm FETCH_HEAD, then git log and git diff against origin/claude/next-build. Keep what is good, finish the rest. Merge the newest origin/claude/next-build into it before you go on.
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
HOW TO WORK: push ONLY to claude/w-p-map-calm (no force, no other branch, no pull request). Read code before changing it; reuse existing components. NOTHING IS REMOVED: no feature, rule, choice, look, test or accessibility identifier (python3 native/tools/ci/keep-guard.py must pass; native/plans/REMOVALS.md is not yours to edit). Every new control gets an accessibility identifier. The owner's rule: every reported bug gets a test that FAILS before the fix and passes after, wherever a test can express it: engine tests run on Linux (cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --filter <Suite>; install with native/tools/install-swift.sh if missing; only the suites you touch), app unit tests under native/App/LedgerTests and UI tests under native/App/LedgerUITests run later on a Mac. You cannot compile the app here: check every call against its real declaration and list what you are unsure of. If you change engine numbers or stored state, old saves must still load (add a test).
Before each push: native/tools/parse-check.sh, python3 native/tools/ci/design-guard.py, python3 native/tools/ci/keep-guard.py, python3 native/tools/ops/file_map.py (commit its result). One line per fault in native/plans/OWNER_REQUESTS.md under "25 Dec: the owner's newest screenshots, package map-calm". Commit in small steps, adding files by name (never "git add -A"), ending each commit message with the two lines "Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>" and "Claude-Session: https://claude.ai/code/session_01NCfzHWMfwnYRYTVRfQcaa4". Push after each solid step, so nothing is lost if you are stopped.
Nobody will answer questions: decide, and write the decision and the reason in docs/qa/RULE_CHOICES.md.
YOUR FINAL MESSAGE: per fault number: fixed (how, which test) or not and why; branches merged; files outside your list; compile doubts; pictures a Mac should take to confirm.

THE FAULTS (84):
1. [IMG_3926, map-clutter] A red cross covers nearly every place and only a handful of green ticks show. The screen just says 'everything is bad', and the player cannot tell dear from 'you cannot afford it yet'.
   where: Whole map with Prices on. AreaMapLayers.swift (rating, case .prices); CityAreaView.swift:198-205; CityMapPainter.swift:519-526 (drawVerdicts)
   cause: For Prices, any place not held by the player whose price is above cash is rated .bad before its price per m2 is looked at. A new player can afford almost nothing, so nearly every cell is bad. drawVerdicts then stamps every bad and good cell at every zoom.
   proposed fix (check it): On the Prices layer, show no crosses. Keep the soft green/yellow/red wash and tick only places that are both cheap and affordable. The rating rule and CityInsight tests stay as they are; only drawVerdicts changes, by layer.
2. [IMG_3926, map-clutter] Ticks and crosses do not sit on the thing they judge. They float on grass and roads, several can sit on one plot (the 295k plot has two ticks), and a mark cannot be matched to a place.
   where: CityMapScene.swift:165-180 (CityMapHeat.cells) and CityMapPainter.swift:519-526
   cause: Ratings are averaged into 110 x 55 point screen cells, and the mark is drawn at the average position of the places in the cell, not at any one place. Mixed cells get no mark at all.
   proposed fix (check it): Draw the few remaining ticks at the place's own centre (scene spot of the item) and keep the cells only for the colour wash.
3. [IMG_3926, art] The legend uses a first-aid kit to mean 'Bad'.
   where: Legend pill. CityAreaCards.swift:320; MBIcon.swift:259
   cause: MBIcon.cross maps to the SF Symbol 'cross.case' (a pharmacy case), not an X.
   proposed fix (check it): Use the existing .close (xmark) or .xmarkCircle icon in the legend and in those loss rows. Leave .cross for the pharmacy trade.
4. [IMG_3926, words] 'Good for you / Bad' does not say what is being judged. Green is cheap, red is dear or more than you have, yellow is usual, and yellow is not explained. The words are the same for Customers, Noise and Free.
   where: CityAreaCards.swift:314-325 (CityLegendPill); CityMapData.swift:257-264 (legend)
   cause: The pill ignores its text for the visible labels and uses it only as the accessibility label. The correct sentence 'Green: cheap for this city. Yellow: usual. Red: dear or more than you have.' is never shown.
   proposed fix (check it): Give the pill short words per layer, e.g. Prices: 'Cheap', 'Usual', 'Dear for you' with green, yellow and red dots. Keep the city-legend identifier and the accessibility sentence.
5. [IMG_3926, map-clutter] Price tags, ticks, crosses, neighbourhood names and the home marker all show at once. Green price tags even sit on red-crossed places (124,6M kr, 102,4M kr), which contradicts the legend.
   where: CityMapPainter.swift:40-45 and 548-556 (drawVerdicts, drawWords, drawPins); CityMapScene.swift:106 (pinRank)
   cause: drawWords and drawPins run no matter which layer is on. Plot price pills are always green (CityMapTones.sign) whatever the rating.
   proposed fix (check it): While a layer is on, draw only that layer plus the player's own home and business bubbles. Hide neighbourhood names, and show price tags only on the Prices layer and only for the ticked places (or on tap). Nothing is removed; turning the layer off brings everything back.
6. [IMG_3926, map-clutter] Name tags and price tags cover each other and the marks: 'Bjør...' under 3,3M kr, 'Sol...' under 1,2M kr, '...rnlia' under 1,2M kr, '...len' under 2,3M kr.
   where: CityMapPainter.swift:496-500 (drawWords), 548-555; CityMapScene.swift:128-162 (ranked)
   cause: Pins are spaced only against other pins. Neighbourhood names have no collision check at all, and pins are drawn over them.
   proposed fix (check it): Include the label boxes in the spacing check and skip a name that would collide with a pin or another name.
7. [IMG_3926, data] The same neighbourhood names appear twice in one city (Berglia, Nordhaugen, Havnbakken, Grandalen, Storvik, Kirkevik and others).
   where: CityStreets.swift:143-159 (index); CityPlanType.swift:113-137; CityMapScene.swift:354
   cause: There are 72 Norwegian names and each is used once until they run out. A large city gets extra rounds of neighbourhoods, more than 72, and the loop then reuses names.
   proposed fix (check it): Once the list is used up, leave the further neighbourhoods unnamed and draw no label for them, instead of falling back to a repeat or to the area name. Add an engine test that the names in one city plan are unique.
8. [IMG_3926, layout] The city name and the date and weather line lie on top of map names and price tags ('Bjørkevik' runs through the date, a price tag sits behind 'Stavanger').
   where: Top header. CityMapView.swift:218-266 (background gradient at 261-265)
   cause: The header has only a gradient from 0.72 glass to fully clear over its whole height, so by the date line it is faint and the map tags show through at full contrast.
   proposed fix (check it): Hold the glass at full strength down past the title and date and fade only under the chips. In addition, do not draw names or pins under the header area.
9. [IMG_3926, art] Traffic and Vans carry the same truck icon, so they read as the same thing.
   where: CityMapView.swift:278-281 and 471-478
   cause: Both chips pass icon: .truck.
   proposed fix (check it): Give Traffic a different existing MBIcon (a road or car symbol) and keep the truck for Vans.
10. [IMG_3926, map-clutter] Red, yellow and green washes over grass turn the ground muddy olive, brown and dirty pink. The colours do not belong to the map and hide the streets.
   where: CityMapPainter.swift:502-517 (drawHeat)
   cause: Every cell paints a 130 pt blot at 0.3 alpha, and hundreds of them overlap over green grass.
   proposed fix (check it): Draw the wash once per cell with a smaller radius and no yellow (usual stays plain map), so only cheap and dear areas are tinted.
11. [IMG_3926, art] The player's home marker is red, the same red as the 'Bad' crosses around it, so it reads as a warning. The approved map shows a green house.
   where: Home bubble. CityMapTones.swift:26 (mine = 0xE4472F); CityMapPainter.swift:646-660 (bubble)
   cause: The 'mine' tone is red and close to the 'stop' tone 0xE5382B.
   proposed fix (check it): Draw the icon inside the home and business bubble in the green sign tone, keeping the gold frame as in map-first-open.jpg.
12. [IMG_3927, words] The Traffic layer shows nothing. The title says 'Traffic now', the card says 'Traffic appears when the city is online.', and the owner is online (Wi-Fi).
   where: RoadMap.swift:146-151; RoadService.swift:188-202; CityMapData.swift:248-255
   cause: RoadStore marks the city failed when there is no server service (not signed in) or when road_state throws for any reason. Both cases print the same 'online' sentence. The headline 'Traffic now' is set from the layer alone, whether or not data loaded.
   proposed fix (check it): Say why in plain words: 'Sign in to see traffic.' when there is no service, and 'Could not load traffic. Try again.' with a retry button that calls RoadStore.load. Show the 'Traffic now' headline only when RoadStore.state(key) exists. If signed-in players get this, also check that migration 0386 road_state is applied on the live server.
13. [IMG_3927, navigation] The traffic message card has no close button and no way to retry. It also hides the map's list button and the idle banner behind it.
   where: RoadMap.swift:145-160; CityMapView.swift:295-296
   cause: The close X lives in head(), which is only used when traffic data loaded. The failed and loading branches have no head.
   proposed fix (check it): Use head(title:line:) for the failed and loading states too, so the same X (road-panel-close) is always there.
14. [IMG_3927, layout] The Free / Slow / Jam legend floats over map names and price tags while there is no coloured street at all.
   where: CityMapView.swift:243-250
   cause: The legend is shown whenever layer == .traffic, without checking for data. It is a separate right-aligned capsule in the header overlay, on top of the map.
   proposed fix (check it): Show RoadLegend only when RoadStore.shared.state(key) != nil, and put it inside the RoadMapPanel card (same component) so it no longer lies on the map.
15. [IMG_3927, needs-design] With Traffic on, the top of the screen is stacked with the title, buttons, layer chips, a second chip row and the legend. They cover about a quarter of the map, and names and tags show through under 'Stavanger' and the chips.
   where: CityMapView.swift:218-266 (header), :237, :268-289 (moreRow)
   cause: The header is drawn over the full-bleed map with only a gradient that fades from 72% to 0. A traffic, vans or jobs selection forces the More row open permanently.
   proposed fix (check it): A new header layout needs an owner picture. Repair now without changing layout: move the legend into the traffic card, keep the gradient solid down to the bottom of the title row, and let the More row close once a choice is made, with the chosen layer shown as the selected chip.
16. [IMG_3927, map-clutter] Dozens of neighbourhood names cover the map, sit on buildings, and lie under or half under price tags ('Sol', 'Bjør', 'rnlia', 'len').
   where: CityMapPainter.swift:496-500 (drawWords), :548-556 (drawPins); CityMapScene.swift:351-355
   cause: Every neighbourhood label is drawn whenever zoom < 1, with no spacing rule and no check against pins. Price pills are then drawn over them.
   proposed fix (check it): Run labels through the same spacing test as CityMapPin.ranked: place pins first, skip a name that overlaps a pin or another name, and use a wider spacing the further out you are. No name is deleted; it appears on zooming in.
17. [IMG_3927, data] The same neighbourhood names appear twice on one screen (Sandsletta, Berglia, Nordvik, Grandalen, Havnbakken, Nordhaugen, Storhaugen, Elvelia).
   where: Engine/Sources/Property/City/CityStreets.swift:150-158; Property/Resources/city.json hoodNames.NO
   cause: Norway has 72 names. Once all are used, the loop accepts repeats, and the city has more neighbourhoods than that.
   proposed fix (check it): Show each name once: keep the label nearest the city heart for a repeated name and leave the others unlabelled. Alternatively, lengthen the name lists (keeping existing order, so place data does not change).
18. [IMG_3927, map-clutter] Price tags are everywhere, from 64k kr to 124,6M kr, although the player opened Traffic.
   where: CityMapScene.swift:529-535; CityMapPainter.swift:548-556
   cause: Every free plot gets a price pin no matter which layer is on. Only spacing thins them.
   proposed fix (check it): When a layer other than Prices or Free is on, draw only the player's own home and business pins plus that layer's marks. In the plain view, use the widest spacing until the player zooms in (the approved map shows three tags). Tags stay reachable through Prices, Free and zoom.
19. [IMG_3927, map-clutter] All map text, tags and buildings are tiny at this zoom, and labels do not grow or thin out as expected.
   where: CityMapSurface.swift:24-26; CityMapPainter.swift:12, :496-500, :552
   cause: The painter's zoom is the tile's level-of-detail scale, not the scale on screen. With levelsOfDetailBias = 2 the tiles are drawn at a coarser step and then shrunk, so sizes and the detail thresholds are off. This is an inference from the code and the measured sizes, not a run.
   proposed fix (check it): Draw names and pins in a layer that follows zoomScale (as jobPins and vanLayer already do with settle(zoom:)), or feed the scroll view's zoomScale into the size and threshold choices. Confirm with a screens run.
20. [IMG_3927, data] The home pin stands on a construction site, so a building still being built is shown as 'home'.
   where: CityMapScene.swift:529-532; CityMapPainter.swift:646-665
   cause: Any owned item without a tenant sign gets pin kind .home, including a plot under construction.
   proposed fix (check it): Give .home only to the player's actual home record. Use the existing place pin or a building-site mark for other owned places without a sign.
21. [IMG_3927, art] The player's pin is a thin line-drawn red icon, not the green house and company trade pictures of the approved map.
   where: CityMapPainter.swift:646-665 (bubble)
   cause: The bubble strokes a hand-made polygon in the 'mine' colour for both home and business, although trade pictures already exist in the app.
   proposed fix (check it): Draw the existing trade picture (the one composer and company marks already use) inside business bubbles, and the home glyph in the approved green.
22. [IMG_3927, art] Traffic and Vans use the same truck icon, so two different switches look like one.
   where: CityMapView.swift:278-281
   cause: Both chips pass icon .truck.
   proposed fix (check it): Give Traffic a different existing MBIcon (a road or signal style one) and keep the truck for Vans.
23. [IMG_3927, art] The Customers chip carries the same stacked-layers icon as the Group tab, not a picture of people.
   where: CityMapView.swift:471-478; MBIcon .group
   cause: CityLayerRow maps customers to .group, which renders as square.stack.3d.up.
   proposed fix (check it): Use the existing .person icon (or a two-people MBIcon) for Customers.
24. [IMG_3928, map-clutter] Hundreds of green ticks and red crosses cover the whole city. They hide plots and buildings and merge into noise.
   where: CityMapPainter.swift drawVerdicts and mark; CityMapScene.swift CityMapHeat.cells (wide = 110)
   cause: Every 110-point heat cell rated 0.67 or higher, or below 0.34, gets its own disc at every zoom. The radius is 11/max(zoom,0.45), so there is no far-away level. The coloured heat blots under the discs already say the same thing.
   proposed fix (check it): In drawVerdicts return when zoom < 0.55, so the existing blots carry the far view. Closer in, keep the discs but thin them with the spacing grid CityMapPin.ranked already uses.
25. [IMG_3928, map-clutter] About 140 district name tags are stacked on each other. Some are cut by their neighbour ('vnbakken'), and at this zoom the letters are about 4 to 5 pt high, so they cannot be read.
   where: CityMapPainter.swift drawWords
   cause: Every neighbourhood label is drawn whenever zoom < 1, with no collision test. The size is 13/max(zoom,0.35), so below 0.35 the text shrinks on screen (zoom here is about 0.12, estimated from the label height).
   proposed fix (check it): Divide by the real zoom (floor about 0.05) and skip any label whose box overlaps one already placed, ordered centre and old town first. While a layer is on and zoom < 0.55, show only those few.
26. [IMG_3928, data] The same district name appears several times in one city (Nordvik, Grandalen, Bergbakken, Storbakken, Sandbakken and others).
   where: Engine/Sources/Property/City/CityStreets.swift index(_:), lines about 151-158; city.json hoodNames.NO
   cause: There are 66 Norwegian names and Stavanger's plan has more neighbourhoods than that. Once every name is used, the loop 'while used.contains(choice) && used.count < names.count' stops and repeats are assigned.
   proposed fix (check it): Name only as many neighbourhoods as there are unique names, biggest and most central first, and leave the small hamlets unnamed. Alternatively add names to hoodNames. Plots and ids do not change.
27. [IMG_3928, layout] The whole city is a small patch. Flat sea fills the top and bare grass, forest and fields fill the bottom, about two thirds of the screen.
   where: CityMapScene.swift (tallness = max(wideness * CityMapMetrics.tall, down + 1400), tall = 2.2); CityMapSurface.swift layoutSubviews minimumZoomScale
   cause: The scene is padded to phone proportions, while the isometric city is about half as tall as it is wide. The minimum zoom is measured against the padded scene, so a pinch goes far past the city.
   proposed fix (check it): Raise the minimum zoom to a floor based on the built bounds (the plan diamond) instead of the padded scene, for example so that the diamond is never narrower than about 1.3 screen widths. Keep the floor at 0.2 or more so building pictures still draw. No layout change.
28. [IMG_3928, map-clutter] The player's own place is a tiny red dot and red roof lost among the red 'Bad' crosses. It cannot be found.
   where: CityMapPainter.swift drawMarks, drawVerdicts, drawPins; CityMapScene.swift pinRank
   cause: Home and business bubbles only appear from zoom 0.45. Below that, the player's own place is a small disc drawn in the same pass as the other dots, and it is red like the Bad verdict.
   proposed fix (check it): Always draw the existing home and business bubble(pin) for the player's own places, at any zoom, after the verdicts.
29. [IMG_3928, art] The 'Bad' sign in the legend is a red first-aid kit, not a cross. On the map the sign is a red disc with an X, so legend and map do not match.
   where: CityAreaCards.swift CityLegendPill (MBIconView(.cross)); Design/Icons/MBIcon.swift line 259
   cause: MBIcon.cross maps to the SF Symbol 'cross.case', which is a medical bag.
   proposed fix (check it): Use MBIcon.close (the X) in CityLegendPill, and in the other 'bad' rows that pass .cross (CityNoiseRows, CityLandRows, CityReputationRows).
30. [IMG_3928, words] The legend says only 'Good for you' and 'Bad', but the map also has yellow areas and many plots with no mark. It is also a full-width cream slab, out of keeping with the dark glass controls.
   where: CityAreaCards.swift CityLegendPill; CityMapData.swift CityMapText.legend; CityMapView.swift header
   cause: The pill ignores the text passed to it, which is used only for accessibility ('Green: many pass by. Yellow: some. Red: few.'). It is the same two words for Customers, Prices, Noise and Free.
   proposed fix (check it): Show per-layer words that include the yellow level (Many pass by / Some / Few for Customers) in the same pill, sized to its content and in the existing glass style.
31. [IMG_3928, words] 'Where your business would do well' and 'Good for you' are not true. The colours show only how many people pass by, so farm, factory and countryside plots are all marked Bad.
   where: CityMapData.swift CityMapText.headline; AreaMapLayers.swift rating case .customers; CityAreaView.swift rating (suits: true)
   cause: The Customers rating is footfall against the city typical (good at 120% or more, bad at 80% or less). Neither the player's trade nor their business is used.
   proposed fix (check it): Change the headline to 'Where many people pass by' and use the matching legend words. No rule changes.
32. [IMG_3928, map-clutter] Roads and short stubs run out into grass and end in nothing, drawn as thin dark scratches all over the map, plus a long tan line (the railway) crossing the whole screen.
   where: Engine CityStreets.swift finish(_:wanted:) edge filtering; CityMapPainter.swift drawRoads; CityMapScene.swift rail patches
   cause: Level 2 and 3 streets are kept up to the last 'busy' square, which reaches 6 to 12 cells beyond any plot. Highways, trunk roads and rail run to the plan's margin and stop. At far zoom only the asphalt line remains visible.
   proposed fix (check it): At zoom < 0.3 draw only main roads. Trim dead-end tails that have no plot nearby, and extend the through roads and rail past the visible edge. Painter-side changes leave the plot layout alone.
33. [IMG_3928, art] Traffic and Vans use the same truck icon, and the Customers chip uses the stacked-layers icon of the Group tab.
   where: CityMapView.swift moreRow (icon: .truck twice); CityLayerRow.icon (.customers returns .group)
   cause: Icons were reused. The approved mockup shows people for Customers.
   proposed fix (check it): Use the existing .people icon for Customers and a different existing icon for Traffic.
34. [IMG_3936, map-clutter] Two views are on at once. Vans is selected, but the legend, red crosses, green ticks, colour wash, free-plot glows and price and rent tags of another layer (almost certainly Free) are still drawn.
   where: Whole map and header
   cause: showsVans and layer are independent state. The Vans chip only toggles showsVans (CityMapView.swift:281). The layer chips only toggle layer (:466). The inference that Free was on comes from rent tags on buildings ('12,2k kr/mo'), which need filtering = filter != .all || need || layer == .free (CityMapData.swift:115, CityMapScene.swift:529). In the older build the Free chip sat off screen to the right of Vans.
   proposed fix (check it): Turning Vans on sets layer = nil (and roadPage and traffic off). Picking a layer sets showsVans = false. Nothing is removed; it becomes one view at a time.
35. [IMG_3936, map-clutter] '0 deliveries on the road', yet the map is full of price tags, rent tags, names and marks. None of them has anything to do with vans.
   where: Whole map in the Vans view
   cause: showsVans only adds the van layer. scene.pins, scene.labels and the verdicts are drawn the same whether it is on or not.
   proposed fix (check it): While Vans is on, pass a quiet flag to the surface or painter that skips price and rent pins and verdicts. Keep the player's own bubbles, the van ends and the routes.
36. [IMG_3936, words] With no deliveries, the Vans view gives no reason and no way forward. The count also follows the phone's real clock, which nothing on screen says.
   where: Line under 'Bergen'
   cause: titled() only prints the count. Trips exist only for supplier contracts that delivered this week or last week (DeliveryReads.swift:249-250), and only inside a window of minutes based on the device time (CityMapView.swift:195-201, ServicesStreets.swift vans(); start = 360 + id*97 % 720).
   proposed fix (check it): When the count is 0, say 'No vans out now. Vans drive when a supplier delivers to you.' using the same line under the title, or a small existing BuildNote.
37. [IMG_3936, words] The legend says only 'Good for you / Bad'. It never says what good or bad means on the layer that is on, and on a Vans screen it makes no sense.
   where: Cream pill under the chips
   cause: CityLegendPill takes a text argument but draws two fixed labels. The real per-layer sentence is used only as the accessibility label.
   proposed fix (check it): Show short per-layer words beside the two marks, for example Free: 'Free and you can pay' / 'Taken'. Customers: 'Many pass' / 'Few pass'. Add them to CityMapText next to legend(_:) at CityMapData.swift:257.
38. [IMG_3936, rule] The legend text and the map colours disagree. It promises green, yellow and red, but the free places are outlined orange (plots) and blue (buildings), and there is no key for blue or orange.
   where: Free layer glows
   cause: The painter glows free plots with plotLine orange and free buildings with freeBuilding blue (CityMapPainter.swift:398-400 and 436). The legend string is 'Green: free and you can afford it. Yellow: free or yours. Red: taken.'
   proposed fix (check it): Under the Free layer, use one legend that matches what is drawn: outlined means free, green tick means you can pay, red cross means taken. Or drop the glows while a layer heat is on.
39. [IMG_3936, art] 'Bad' has a first-aid bag icon, while the map draws a red circle with a cross.
   where: Legend pill
   cause: MBIcon.cross maps to the SF Symbol 'cross.case'.
   proposed fix (check it): Use the close or x icon in the legend (and check the other .cross uses in CityAreaCards, which mean 'no' as well).
40. [IMG_3936, map-clutter] Dozens of big red X circles cover buildings and roads. They read as errors, and most do not sit on any one place.
   where: Whole map
   cause: drawVerdicts puts a mark on every heat cell below 0.34 or above 0.67. Each cell is the average position of several places in a 110 pt square. Under Free every taken place counts as bad (AreaMapLayers.swift case .free), and the city is already built.
   proposed fix (check it): For the Free layer, draw no bad marks. Mark only the affordable free places, on the place itself. For other layers, keep the soft colour wash and drop or heavily thin the circles when zoomed out.
41. [IMG_3936, map-clutter] Neighbourhood names cover the whole map, one every few millimetres, on top of buildings, marks and each other.
   where: Whole map
   cause: drawWords draws every neighbourhood name at a constant screen size whenever zoom < 1, with no spacing or overlap check.
   proposed fix (check it): Thin the labels with a screen-space spacing test (the same idea as CityMapPin.ranked), skip any that collide with a pill, and show none while a layer or Vans is on.
42. [IMG_3936, data] The same district names repeat within one view: Elvehaugen, Kirkehaugen, Lillelia, Havnlia, Lillehaugen and Solsletta each appear more than once.
   where: District labels
   cause: Norway has 72 names, but the plan copies neighbourhood sites by scale squared. Once all names are used, the picker hands out repeats.
   proposed fix (check it): Label only one neighbourhood per name (skip repeats in CityMapScene.swift:352-355). This is display only, so plot ids and positions do not change.
43. [IMG_3936, map-clutter] Price tags lie over district names and cut them ('Havnbakken', 'Lillebakken', 'Bergbakken', '...gen' are half hidden).
   where: Whole map
   cause: drawWords runs first and drawPins paints over it. Neither knows where the other is.
   proposed fix (check it): Skip a name whose box meets a visible pill (compute the pill boxes first), as part of the label thinning above.
44. [IMG_3936, map-clutter] Too many price tags: about 30 on one screen, mostly prices far beyond a new player (up to 134,1M kr).
   where: Whole map
   cause: Every free plot gets a pin. Spacing is measured in map points (300x180 at rank 0), so tags crowd as the player zooms out, down to zoom 0.45.
   proposed fix (check it): Space pins in screen points (pass zoom into the visibility test) and cap how many show at once, preferring places the player can afford. All stay available on zooming in and in the List.
45. [IMG_3936, words] Tags mix sale prices and monthly rents ('2M kr', '12,2k kr/mo', '42,6k ...') with the same icon and no word saying buy or rent.
   where: Tags
   cause: CityMapText.tag returns the bare price for land and houses and '.../mo' for buildings. pill() draws the same sign-post icon for both, only in another ink colour. Sale and rent offers both print without '/mo' (offer.price).
   proposed fix (check it): Say it in the tag: 'Buy 2M kr' and 'Rent 12,2k a month'. Append ' a month' for rent offers, as figure() already does.
46. [IMG_3936, layout] 'Bergen' and the delivery line lie directly over tags, crosses and a district name, and are hard to read.
   where: Top left
   cause: The map draws under the header, and the scrim is a gradient from 0.72 to 0 alpha over the whole header, so it is already thin behind the title and chips. (The chat and bag buttons seen here have since moved into More.)
   proposed fix (check it): Hold the scrim solid down to below the title line, then fade. Do not draw district names in the header band.
47. [IMG_3936, layout] The header stacks chips, a second row with Traffic and Vans, and a legend pill over the map, taking a large part of the screen. In this build the active layer chip was scrolled out of sight.
   where: Header
   cause: When Vans is on, moreRow is forced open under the layer row, and the legend is added below if a layer is also on.
   proposed fix (check it): The one-view-at-a-time fix removes the legend under Vans, leaving at most two rows. No layout change is needed.
48. [IMG_3936, art] Traffic and Vans use the same truck icon.
   where: Chips
   cause: Both chips pass .truck.
   proposed fix (check it): Give Traffic a different existing MBIcon (a road or warning icon).
49. [IMG_3938, map-clutter] Customers and Vans are lit at the same time, so two layers are on at once
   where: CityMapView.swift:65, 214, 237, 281
   cause: showsVans is a separate Bool from layer, and tapping one never clears the other. Jobs (jobsOnly) is independent in the same way.
   proposed fix (check it): Make Vans part of the one-at-a-time choice: turning Vans on sets layer = nil and jobsOnly = false, and picking a layer or Jobs sets showsVans = false. Keep the identifier city-layer-vans.
50. [IMG_3938, words] The line under Bergen says '0 deliveries on the road' while Customers is on. It does not explain the ticks and crosses.
   where: CityMapView.swift:213-214
   cause: The Vans text overwrites the layer headline 'Where your business would do well'.
   proposed fix (check it): The one-layer fix removes the clash. When Vans is on and the count is zero, say 'No vans out right now'.
51. [IMG_3938, map-clutter] Hundreds of red crosses and green ticks cover the map, on buildings, plots and names
   where: CityMapPainter.swift:519-546 (drawVerdicts, mark), 502-517 (drawHeat); CityMapScene.swift CityMapHeat.cells (wide 110)
   cause: Every 110x55 heat cell rated good or bad gets its own disc at every zoom. Its size is 11/max(zoom,0.45), so at this zoom the discs nearly touch.
   proposed fix (check it): Show the soft colour wash only when zoomed out (below CityMapDetail.street). Draw ticks and crosses only when close, or at most one per neighbourhood. Keep the legend and the heat data.
52. [IMG_3938, map-clutter] Every neighbourhood name is drawn at once, well over 100 white boxes
   where: CityMapPainter.swift:496-500 (drawWords); CityMapScene.swift:352-355
   cause: All labels are drawn whenever zoom < 1, with no spacing rule. Pins have one (CityMapPin.ranked), names do not.
   proposed fix (check it): Rank the labels in the scene with the same spatial spacing used by CityMapPin.ranked. Show about 6 to 10 per screen at this distance and more as the player zooms in.
53. [IMG_3938, map-clutter] Names overlap and hide each other ('Granbal' under 'Bjørkesletta', 'Elveslet' under 'Sandsletta', 'Havnl' under 'Elvebakken')
   where: CityMapPainter.swift:496-500, 666-678 (word)
   cause: There is no collision test. Each name box is painted over whatever was drawn before it.
   proposed fix (check it): Precompute which names fit at each zoom band and skip any whose box would touch an already kept one.
54. [IMG_3938, map-clutter] Some names are cut off mid-letter where nothing covers them ('Nordbakker' for Nordbakken)
   where: CityMapPainter.swift:11 (reach, -90) and 498
   cause: The map is painted in tiles. A tile draws a label only if its anchor is within 90 units of the tile. At this zoom the font is about 37 units, so long names are wider than that margin and the neighbouring tile never draws its half.
   proposed fix (check it): Test the label's own measured rectangle against the clip, or use a margin of at least 260 for names.
55. [IMG_3938, map-clutter] Names are very small, hard to read at this distance
   where: CityMapPainter.swift:498
   cause: The size is 13 / max(zoom, 0.35), so below zoom 0.35 the text shrinks on screen (about 7-8 pt in the screenshot).
   proposed fix (check it): Once names are thinned, use 13 / zoom so the few that remain stay 13 pt.
56. [IMG_3938, data] The same name appears many times (Havnbakken, Nordsletta, Elvevik, Kirkehaugen and others), so a name does not say where you are
   where: CityStreets.swift:143-158 (index names); city.json hoodNames.NO
   cause: Norway has only 72 neighbourhood names. A big city has more neighbourhoods than that, and once all are used the picker reuses them.
   proposed fix (check it): Label only the first (largest or most central) neighbourhood of each name, or extend the name lists. Add an engine test that the shown names are unique.
57. [IMG_3938, art] The legend's 'Bad' icon is a red first-aid case
   where: CityAreaCards.swift:314-326 (CityLegendPill); MBIcon.swift:259
   cause: MBIcon.cross maps to the SF Symbol 'cross.case' (medical kit), not an X. The map marks are X shapes.
   proposed fix (check it): Use MBIconView(.close) in CityLegendPill, and check the other .cross uses in CityAreaCards (noise, land and reputation rows).
58. [IMG_3938, words] 'Good for you / Bad' does not say what is good. The yellow areas are not explained.
   where: CityAreaCards.swift:314-326; CityMapData.swift:257-265
   cause: The pill ignores its layer text except as a VoiceOver label. The real explanation, 'Green: many pass by. Yellow: some. Red: few.', is never shown.
   proposed fix (check it): Show three short items per layer (for Customers: 'Many people', 'Some', 'Few'), built from the existing legend strings.
59. [IMG_3938, layout] The legend is a wide cream bar across the map. It does not match the dark glass header and takes a whole extra row.
   where: CityMapView.swift:251-256
   cause: It is a full-width capsule filled with CityMapGlass.card, unlike the small glass RoadLegend just above it.
   proposed fix (check it): Style it like RoadLegend: compact, CityMapGlass.fill, glass ink, sized to its content.
60. [IMG_3938, map-clutter] Large blocks of pale checkerboard tiles and tiny car-park squares look like unfinished placeholder ground
   where: CityStreetscape.swift:95-135
   cause: Unused district cells are filled with a repeated 2x2 pattern of paving, square and asphalt patches, which reads as a grid at this zoom.
   proposed fix (check it): Skip these cell patches below zoom 0.55, or fill empty cells with lawn and trees only. This is drawing only and removes no feature.
61. [IMG_3938, layout] Two buttons both mean 'list': the top magnifier opens the place list, and a separate round list button floats bottom right over names and marks
   where: CityMapView.swift:224 and 303
   cause: 'Your property and the city' is a floating overlay above the map, while search and list sit in the header. The approved mockup has no floating button.
   proposed fix (check it): Move the same button (same identifier) into the header buttons or the More row. UI tests that tap build-overview-open need the More row opened first if it goes there.
62. [IMG_3938, art] Traffic and Vans use the same truck icon
   where: CityMapView.swift:278 and 281
   cause: Both chips pass icon: .truck.
   proposed fix (check it): Give Traffic a road or traffic icon from the existing MBIcon set.
63. [IMG_3939, map-clutter] Hundreds of red crosses and green ticks cover the whole city, taken places too. A red cross reads as 'broken' or 'forbidden'. The yellow (middle) result gets no mark.
   where: CityMapPainter.swift:42 (call), 519-549 drawVerdicts/mark
   cause: When a layer is on (most likely Customers, though the header is cropped off the screenshot), one disc is drawn per 110-unit heat cell at every zoom. The radius 11/max(zoom,0.45) stops growing below 0.45 and the cells are not gathered into bigger ones.
   proposed fix (check it): Keep the layer and its colour wash. Draw ticks and crosses only when CityMapDetail.of(zoom) != .city (the enum exists and is tested, but the painter never uses it). Alternatively, at .city zoom regroup into very large cells and show a few marks.
64. [IMG_3939, map-clutter] A wall of neighbourhood name tags overlaps and cuts each other off ('Havnl Elvebakken', 'nbakken', 'Storslett Granhaugen'). The centre is unreadable.
   where: CityMapPainter.swift:496-500 drawWords; CityMapScene.swift:352-355 labels
   cause: Every neighbourhood name is drawn whenever zoom < 1, with no collision or ranking test. Price tags have CityMapPin.ranked, but names have nothing.
   proposed fix (check it): Thin the names with the same spacing-grid method as CityMapPin.ranked, per zoom level and nearest the heart first, keeping a minimum on-screen gap. At .city zoom show only about 8-12 names, with more appearing as the player zooms in.
65. [IMG_3939, data] The same district names repeat many times (Bjørkehaugen, Lillelia, Kirkehaugen, Sandbakken and others), so a name does not say where you are.
   where: CityStreets.swift:151-158 index(names); CityPlanType.swift:113-137 neighbourhoods(scale)
   cause: Large cities copy each district scale² times. There are only 72 names for the country, and once all are used the chooser starts repeating them.
   proposed fix (check it): In the label list, keep one tag per name (the one nearest the heart). This changes no saved data or layoutVersion.
66. [IMG_3939, words] Names and marks are far too small to read at this distance (letters a few pixels high), so they are only noise.
   where: CityMapPainter.swift:498 (13/max(zoom,0.35)), 528 (11/max(zoom,0.45))
   cause: The size compensation stops at zoom 0.35 and 0.45, while the whole-city view sits near 0.1. Everything shrinks with the map.
   proposed fix (check it): At .city zoom, size the few remaining names as 13/zoom so they stay 13 pt on screen, after the thinning above.
67. [IMG_3939, map-clutter] Small blue dots (and a lone orange one) are sprinkled between the ticks with no explanation.
   where: CityMapPainter.swift:48-66 drawMarks
   cause: Below zoom 0.55 every free building gets a blue disc and every offer an orange one, also while a layer's ticks and crosses are on.
   proposed fix (check it): While a layer is on, draw only the player's own marks. At .city zoom, show free-building dots only under the Free buildings filter or the Free layer.
68. [IMG_3939, map-clutter] Grey chequered patches all over the built area look like missing textures.
   where: CityStreetscape.swift:67-70 and 96-130 (paving, square, asphalt and stripe patches); CityMapPainter.swift:104-135 lay(); CityGroundTexture.swift:8
   cause: Dense districts get a paving square under each plot plus 2x2-cell squares and car parks. Below zoom 0.35 textures are off, so they become flat grey diamonds in a checkerboard. Their trees, kiosks and cars are hidden below 0.2.
   proposed fix (check it): In lay(), skip paving, square, asphalt, stripe, hedge and flower tones at .city zoom, or blend them toward the ground colour.
69. [IMG_3939, map-clutter] Dark green blotches and brown-red stains on the ground make it look dirty and unfinished.
   where: CityMapScene.swift:476-482 forest and park patches; CityMapPainter.swift:38 (props need zoom >= 0.2), 502-517 drawHeat
   cause: Forest and park areas are filled at 0.55 alpha, but their trees are not drawn below 0.2, leaving bare dark shapes. The layer wash (radius 130, alpha 0.3) turns red over green into muddy brown.
   proposed fix (check it): At far zoom, draw forest areas with the existing large forest sprites or with much lower alpha. Lower the heat wash alpha at .city zoom.
70. [IMG_3939, data] A tangle of thin dark lines: loose road sticks and whole street grids cross empty grass, some with a district name and no houses. This contradicts a city that is already fully built.
   where: CityStreets.swift:234-275 (neighbourhoods and street edges); CityMapPainter.swift:207-231 drawRoads
   cause: Streets of every level are drawn at all zooms. Streets are kept within 6-unit 'busy' squares and districts within radius+2 of any plot, so stubs and near-empty grids remain.
   proposed fix (check it): At .city zoom draw main roads only, with minor streets appearing from area zoom. Do not tag a district whose circle holds no built place.
71. [IMG_3939, art] Far out, the sea, grass and islands are flat single colours with hard outlines. It looks like a placeholder next to the good mountains and forest, and far from the approved map.
   where: CityGroundTexture.swift:8 and 27-28 (closest = 0.35); CityTerrain.swift:226-260 waterways and ripples
   cause: Ground textures are switched off below zoom 0.35 and ripples below 0.4, so the whole-city view gets flat fills.
   proposed fix (check it): Allow the water and grass textures at far zoom with a larger tile scale (same files), after checking tile draw time. Mountains and forest edge stay as they are.
72. [IMG_3940, map-clutter] An unexplained blue dot with a white ring sits inside the plot near its lower-left edge. It looks like a GPS 'you are here' dot.
   where: Lower left of the selected farm
   cause: CityMapPainter.standing() line 403 draws tag() (418-423) in CityMapTones.freeBuilding on every free building when zoomed in, at scene.point(x + side*0.5, y + side). That point ignores the turn, so it floats away from the outline and the picture. No legend anywhere names it.
   proposed fix (check it): Draw the close-up dot only when the free-places view is on (scene.filtering, or layer == .free), and not on the selected place, whose outline and title already say it is free. Anchor it at the front corner of the shared ground() shape. The mark, the filter and the far-zoom dots all stay.
73. [IMG_3940, map-clutter] A big red cross sits in the middle of the selected farm, and a green tick on the building next door. On the place you are looking at, it reads as 'blocked', 'wrong' or 'press to close'.
   where: Centre of the selected farm; top right building
   cause: An information layer (chips at the top of the map) is still on. CityMapPainter.drawVerdicts/mark (519-546) stamps a tick or cross on every heat cell rated good or bad. The cells are averages of the positions of places in a 110x55 grid (CityMapHeat.cells, CityMapScene.swift 168-186), so a mark can land on any picture, including the selected one. Its meaning is only in the legend pill at the top of the screen (CityMapView.swift 251). The layer stays on when a place panel opens (only traffic has its own panel branch).
   proposed fix (check it): While a place is selected, do not draw verdict marks (and fade the colour wash), since the place panel already gives the reasons with ticks and crosses (CityReasonList). Pass a 'selected' flag to the painter, or hide the verdict layer. Closing the panel brings the layer back, so the layer itself stays.
74. [IMG_3940, map-clutter] The layer's colour wash and marks tint pavements and buildings with a muddy pale green and grey-green that does not belong to the drawn city, and add noise around the selected place.
   where: Pavement under the top-right building and below the farm
   cause: CityMapPainter.drawHeat (502-517) paints a 130-point radius red, yellow or green blot at alpha 0.3 for every cell while a layer is selected, including under the selected place.
   proposed fix (check it): Lower the blot alpha, or skip the wash while a place is selected (same flag as the verdict marks).
75. [IMG_3940, map-clutter] A white label peeks out from behind the top edge of the bottom panel, half hidden.
   where: Just above the panel, centre
   cause: Probably a map pill or label (CityMapPainter.drawPins/pill, 548-644) that falls under the panel. The camera aims the selected place at 42 percent of the screen height (CityMapSurface layoutSubviews) with no regard for map labels under the panel.
   proposed fix (check it): Low priority: while a place is selected, draw no pills or tags other than the selected place's, which also calms the view. Nothing is removed once the panel closes.
76. [IMG_3941, layout] In the newest code the card opens only 220 pt high, so the two buttons on this card sit below the fold.
   where: CityMapView.swift:595-607 (CityBottomPanel peek)
   cause: Height is min(content, 220) until the grabber is pulled. Title, three reason rows and two buttons need about 320 pt.
   proposed fix (check it): Keep the primary button pinned under the scroll area, or show the reasons as one compact block so the title and main button fit in the peek. Nothing removed.
77. [IMG_3941, map-clutter] Big red X and green tick discs float over buildings, one right on the selected house, without saying which building or what is judged.
   where: CityMapPainter.swift:42 and 519-545 (drawVerdicts, drawHeat); CityMapScene.swift:536-541
   cause: Customers heat averages places into 110 x 55 cells and stamps a verdict at each cell's average point, drawn above the buildings, including the selected one.
   proposed fix (check it): Hide verdict discs while a place is selected (the card already says why) and draw them only at area zoom; keep the soft heat colour and the legend.
78. [IMG_3941, map-clutter] A red X disc shows through the Traffic chip.
   where: CityMapView.swift CityGlassChip and header background (about 262-268); CityMapTones glass at 0.72 opacity
   cause: Map marks scroll under the header and unselected chips are only 72% opaque with a fading gradient behind them.
   proposed fix (check it): Give the header chips an opaque fill, or do not draw verdict discs in the top header band.
79. [IMG_3941, map-clutter] A price tag and a half-hidden tick poke out between the card and the tab bar.
   where: CityMapPainter.swift:548-560 (drawPins); CityMapView.swift bottom() about 340
   cause: Price pins and verdicts are drawn over the whole map, including the strip left under the floating card.
   proposed fix (check it): While a place is selected, do not draw price pins or verdict discs (pass the selection to the renderer, or cover the bottom inset).
80. [IMG_3941, map-clutter] Customers and Vans are both lit at once, and the 'deliveries on the road' line replaces the Customers explanation.
   where: CityMapView.swift:214, 237, 281
   cause: showsVans is a toggle independent of the single layer choice and it overrides the headline.
   proposed fix (check it): Turning Vans on clears the layer and picking a layer turns Vans off. Both features stay.
81. [IMG_3941, words] '0 deliveries on the road' as the page subtitle reads as an empty status line that has nothing to do with the free house.
   where: CityMapView.swift:214
   cause: Shown whenever Vans is on, even with zero vans.
   proposed fix (check it): Say it only when vans > 0; otherwise keep the layer headline or city day.
82. [IMG_3941, words] The legend 'Good for you / Bad' does not say what is good (passers-by) and leaves the yellow patches unexplained.
   where: CityAreaCards.swift:314-326 (CityLegendPill); CityMapData.swift:257-265
   cause: The pill ignores its text except as the accessibility label; the written legend with Green/Yellow/Red is never shown.
   proposed fix (check it): Use layer words in the same pill, e.g. 'Many pass by', 'Some', 'Few' with the three colours.
83. [IMG_3941, art] Traffic and Vans chips use the same truck icon.
   where: CityMapView.swift:278, 281 and 475
   cause: Both pass .truck.
   proposed fix (check it): Give Traffic another existing icon; keep identifiers.
84. [IMG_3941, art] A stray blue-and-white dot sits half under the silo, and a red peg figure stands in the field; both look like placeholder marks.
   where: CityMapPainter.swift:406 and 418-423 (free-building dot); 335-341 (drawPerson)
   cause: Free buildings get a 6 pt dot at the plot edge that front buildings cover. People are drawn as a flat rectangle and circle among painted sprites. The identification of the two marks comes from their code shapes and colours (freeBuilding is 0x2F7FD1).
   proposed fix (check it): Draw the free dot only when the Free filter is on. Draw people only at close zoom, or with an existing sprite if one exists.

END OF BRIEF
