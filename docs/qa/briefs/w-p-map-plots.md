# Brief: map-plots

PACKAGE "map-plots": Plots and bases that fit their buildings, no overlaps, a true selection outline
Notes from the planner: SHARED FILES: map-calm edits CityMapScene.swift, CityMapPainter.swift and CityTerrain.swift at the same time, so stay inside your own functions.
Yours in the scene: the item build in init (spots, arts, fitted, heights, box), dressing, the faded and lifted flags, sites3, the streetscape block and the ground patches; plan, ordered, arts, frame, fitted, project, point, silhouette, turn, lotShapes, lotShape, lot, footprint, ring, outline, centre, hit, contains. Yours in the painter: drawItem, standing, plot, glow, stripes, flowers, windows, body, wall, shadow, flag, drawSites, drawProp. Yours in CityTerrain.swift: fields.
Not yours: CityMapDetail, CityMapPin, CityMapHeat, the labels, pins and heat in init, scene size, draw, lay, drawMarks, drawVerdicts, drawHeat, drawWords, drawPins, roads, people, tag. Two meeting points: in standing() leave the last three lines (flag, free dot, sign word) as they are, map-calm changes their conditions; in draw() you add one line only (point 4).
Keep the signatures of plan, ordered, arts, frame, lotShape, footprint, ring, centre and hit (CityMapView.swift, CityMapSurface.swift, PlacePictures.swift, PlotLook.swift, CityMapPins.swift and CityMapVans.swift call them) and keep lifted meaning 'matches the filter' (pins and marks read it). New CityMapItem fields go last, with defaults. New tests go in a new test file; testLotsAreNotSquares stays green.
Design files belong to design-kit: do not edit BuildingComposer.swift, BuildingArt.swift or CityMapTones.swift. Use the existing tones; do the fitting in fitted() and CityPictures.swift.
Nothing is removed: every place, tap, filter and picture stays.

1. Built places (98, 217, 223, 202, 229, 228): one CityMapScene.ground(item) = the picture's own base diamond, not turned, from the same front, spare, wide and deep values standing() computes (init's box uses another front today: make them one). Use it for lot() and footprint() of built items, for silhouette and hit, and for standing()'s ground, glow and anchor. Empty plots keep the irregular turned shape (owner decision D083). No extra paving or lawn under 'h|' homes; farms get the fitted base, not a see-through slab; 'f|' art is fitted in width and height. Tests that fail first: the footprint encloses the picture's ground corners for every built place; no built picture covers another place's base centre; every built place has art. Leave out the fade-on-selection idea in 228: the selection reaches the painter through map-calm.
2. Plots (108, 109, 176, 200, 207, 178, 177, 74): every landOnly item goes through plot(), also mine, taken and not lifted. Under zoom 0.55 a free plot is a quiet lawn patch with no rim or halo, unless the Free view is on; from 0.55 it has the white frame of docs/mockups/map-first-open.jpg, thin, without the soft halo. In the Free view free places get one thin calm outline in one colour, no blue pad and no thick orange ring (map-calm's legend names that outline). Buildings stay solid: no ghosting or flattening for filters or for plots behind them. A plot with a running build: plot ground first, the site picture fitted inside it (the page half is place-pages').
3. Far away (121, 201, 208): never a bare cream box for a built place, also under zoom 0.2 and in the overview sketch: a roofed block (CityMapTones.roofs, darker sides) or the sprite at small pixel size. The minimum zoom (120) and the dots in drawMarks (212) are map-calm's.
4. Filler (97, 110, 111, 129, 179, 231): CityStreetscape makes mostly grass and trees, parking and squares only beside buildings, nothing hard inside parks and forests, no fields under plots. Keep its patches in their own scene list, apart from the area patches, and lay them after the area patches and only from zoom 0.3: that is your one line in draw(), right after lay(scene.ground, context).
5. Pictures (230, with place-pages' 245): choose the home picture from floors as well as area and vary it by place id, inside CityPictures.swift. A 'house' that holds many households is a block of flats: check its picture.
6. Engine: 62 first, with a failing test (build on a city plot, finish, cityPlaceID unchanged), in BuildProjectsWeek.complete(). 126: move only the two outer corners of the drawn sea polygon; shoreline and salt() stay, proven by a test that every plan spot is the same before and after. 127: no ground slab for an unbuilt site that lies on water; the site and its tap stay. Never change which places exist, their ids, sizes or spots: the server lays out the same city.
Your files: native/App/Ledger/Features/Build/CityMapScene.swift, native/App/Ledger/Features/Build/CityMapPainter.swift, native/App/Ledger/Features/Build/CityTerrain.swift, native/App/Ledger/Features/Build/CityStreetscape.swift, native/App/Ledger/Features/Build/CityPictures.swift, native/App/Ledger/Features/Build/PlacePictures.swift, native/App/LedgerTests/CityMapSceneTests.swift, native/Engine/Sources/Simulation/BuildProjectsWeek.swift, native/Engine/Sources/Simulation/CityDeeds.swift, native/Engine/Sources/Property/City/CityGeography.swift, native/Engine/Sources/Property/City/CityStreets.swift, native/Engine/Sources/Property/City/CityPlanType.swift, native/Engine/Sources/Property/City/CityLayout.swift, native/Engine/Sources/Property/City/CityMaker.swift

Repository: the iPhone game "Magnate: Business Tycoon": a SwiftUI app (native/App/Ledger) over a pure-Swift rules engine (native/Engine), and a Supabase server. Read CLAUDE.md first; look your area up in native/plans/FILE_MAP.md and GAME_MAP.md.
THE OWNER tested the game on an iPhone and sent screenshots with these words: "There's a bit much happening everywhere. Something's are cheaply made like logos and colors when backdrops exist and properly made logos"; "There's too much happening especially considering there are no real players playing and the city is fully built already."; "The plots are wrong for buildings that are prebuilt, cheap residents screens. Game decides for you what needs to be built." Earlier: "Let some fresh air in", "proffesional and rich not like a cheap knock off". Readers traced every fault to the code (the screenshots themselves are private and not in this public repository; the words below describe them).
A FIRST FIXER STARTED and was stopped by a usage limit. Its work so far is on your branch. START by reading it: git fetch origin claude/w-p-map-plots && git checkout -B claude/w-p-map-plots FETCH_HEAD, then git log and git diff against origin/claude/next-build. Keep what is good, finish the rest. Merge the newest origin/claude/next-build into it before you go on.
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
HOW TO WORK: push ONLY to claude/w-p-map-plots (no force, no other branch, no pull request). Read code before changing it; reuse existing components. NOTHING IS REMOVED: no feature, rule, choice, look, test or accessibility identifier (python3 native/tools/ci/keep-guard.py must pass; native/plans/REMOVALS.md is not yours to edit). Every new control gets an accessibility identifier. The owner's rule: every reported bug gets a test that FAILS before the fix and passes after, wherever a test can express it: engine tests run on Linux (cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --filter <Suite>; install with native/tools/install-swift.sh if missing; only the suites you touch), app unit tests under native/App/LedgerTests and UI tests under native/App/LedgerUITests run later on a Mac. You cannot compile the app here: check every call against its real declaration and list what you are unsure of. If you change engine numbers or stored state, old saves must still load (add a test).
Before each push: native/tools/parse-check.sh, python3 native/tools/ci/design-guard.py, python3 native/tools/ci/keep-guard.py, python3 native/tools/ops/file_map.py (commit its result). One line per fault in native/plans/OWNER_REQUESTS.md under "25 Dec: the owner's newest screenshots, package map-plots". Commit in small steps, adding files by name (never "git add -A"), ending each commit message with the two lines "Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>" and "Claude-Session: https://claude.ai/code/session_01NCfzHWMfwnYRYTVRfQcaa4". Push after each solid step, so nothing is lost if you are stopped.
Nobody will answer questions: decide, and write the decision and the reason in docs/qa/RULE_CHOICES.md.
YOUR FINAL MESSAGE: per fault number: fixed (how, which test) or not and why; branches merged; files outside your list; compile doubts; pictures a Mac should take to confirm.

THE FAULTS (27):
1. [IMG_3924, map-plots] Found behind this screen, not visible in the shot: when a building on a city plot is finished, it loses its city address. The finished building can then be put on a different lot, often a ready-built one, while Brekkegata 20 shows as a free plot again.
   where: native/Engine/Sources/Simulation/BuildProjectsWeek.swift:61-74 (complete); native/Engine/Sources/Simulation/CityDeeds.swift:154-166 (settleCityPlaces)
   cause: complete() calls removePlot(plotRef), which deletes the holding record holding the city place id (BuildingDetail.cityPlace, 'cpl'). It carries over only look, homeClass and paid. The new building has no place id, so settleCityPlaces hands it the nearest free lot matching its kind (house, shopBuilding, office, warehouse).
   proposed fix (check it): In complete(), read s.holdings.record(plotRef)?.detail[BuildingDetail.cityPlace] before removePlot and set it on built.assetRef, next to the dressing line. Add an engine test that fails first: build on a city plot, finish, assert cityPlaceID is unchanged.
2. [IMG_3924, map-plots] The building site is a square fenced block that does not match the irregular plot, and in the shot it is mostly scrolled away, leaving only its tip.
   where: native/App/Ledger/Features/Build/CityPictures.swift:18-21; Design/Art/BuildingArt.swift:42-58
   cause: The site sprite (building.site.1-4) is scaled only by slot side, not fitted to the plot outline. The top cut itself is normal scrolling under the fixed header.
   proposed fix (check it): Draw the site inside the plot's PlotArt polygon (plot ground first, site sprite fitted within it), on the map and on this page.
3. [IMG_3926, art] The built city is filled with flat placeholder shapes: grey paving squares, grey octagons, pasted-on car park blocks, plain green diamonds with a line through them. It looks unfinished and cheap next to the drawn buildings.
   where: Middle of the map (around Nordvik and Furuhaugen) and the green fields lower left. CityStreetscape.swift:69-150
   cause: Empty blocks are filled with flat vector polygons (square, paving, asphalt, lawn patches) instead of the sprite art used for buildings and trees.
   proposed fix (check it): Fill leftover blocks with the existing ground texture and tree and park sprites, and drop the flat tiles that carry no sprite. The approved picture has only grass, trees and buildings between roads.
4. [IMG_3926, map-plots] Building pictures and plot outlines do not agree: buildings stand on no visible lot while odd bent outlines (L-shapes, skewed quads) lie empty beside them or half under them. The owner's 'plots are wrong for prebuilt buildings'.
   where: Whole map. CityMapScene.swift lotShapes (about line 609) and CityMapScene.fitted; CityMapPainter.swift plot()
   cause: Empty plots are drawn with six irregular lot shapes, while prebuilt buildings are square sprites scaled to the footprint, with no matching lot ground under them.
   proposed fix (check it): Use one regular lot shape fitted to the footprint for plots, and give each prebuilt building a matching lot under its sprite (the existing built flag of lotShape).
5. [IMG_3927, map-plots] Empty plots are bright white outlines scattered over the whole city and read as holes or selection boxes, in a city that otherwise looks built.
   where: CityMapPainter.swift:425-444 (plot)
   cause: Each free land plot gets a thick white stroke plus a soft halo. Its decoration is only drawn at zoom 0.9 and up, and its meadow fill looks the same as the grass around it, so only the outline is left.
   proposed fix (check it): Draw the white edge only for the selected plot and in the Free layer (the glow already exists). Otherwise use a thin, low-alpha edge with the existing mown or dressed fill, so it looks like a tidy lawn. Use the simpler lotShape set used for built lots.
6. [IMG_3927, map-plots] Solid orange and cream diamonds lie flat on the grass like missing pictures (by Sollia, Bergvik and next to the home).
   where: CityMapPainter.swift:364-386 (drawItem); CityPictures.swift:29
   cause: Taken land plots skip plot() and have no art (art returns nil for land with no floor space). They fall through to the flat box drawer at height 0.04, filled with a building wall colour.
   proposed fix (check it): Send every landOnly item through plot() (lawn or dressing), and keep the shade only as a flag or edge for mine and offered plots.
7. [IMG_3927, map-plots] Grey paved tiles, dark green octagons with a stripe and hedge diamonds fill the gaps between buildings and look like placeholder art or more empty plots.
   where: CityStreetscape.swift:80-150
   cause: Every free 2x2 cell in each district gets a filler patch (square, parking, lawn, path). At this zoom most of them have no tree or object on them to explain what they are.
   proposed fix (check it): Fill fewer cells: plain grass with trees for most themes, keeping parking and squares only beside buildings. Draw the hard-surface patches only at detailed zoom.
8. [IMG_3927, map-plots] A dirty dark veil with hard edges lies across part of the city, dimming parking lots and tiles (right of the Nordvik name).
   where: CityMapScene.swift:429-481
   cause: Park, forest and hill outlines are appended to the ground after the street filler patches, at 55% alpha, and the streetscape does not avoid those areas, so they are painted on top of paving and cars.
   proposed fix (check it): Put the area patches before street.patches in greens, and pass the park and forest outlines to CityStreetscape so it places no hard surfaces inside them.
9. [IMG_3928, map-plots] Buildings and lots show as blank white, cream and grey diamonds or tiny boxes, like placeholder art, with small blue dots beside them that no legend explains.
   where: CityMapPainter.swift drawItem ('if zoom >= 0.2, let art'), drawMarks (zoom < 0.55)
   cause: Below zoom 0.2 the real building pictures are replaced by flat coloured blocks. drawMarks adds a dot for each free building even while a layer is showing its own marks.
   proposed fix (check it): Stop the zoom-out before 0.2 (same floor as above), or keep drawing the sprite below 0.2. In drawMarks, while scene.layer != nil, keep only the player's own mark.
10. [IMG_3928, art] The mountain and forest strip at the top is cut off by a ruler-straight blue band. The sea looks like a painted rectangle with land behind it.
   where: Engine/Sources/Property/City/CityGeography.swift CityLand.waters (reach = CityPlan.span * ...); CityTerrain.swift countryside
   cause: The sea polygon ends a fixed 128 cells out (CityPlan.span). The scene is much taller than that, so countryside and mountains are drawn again beyond the straight far edge.
   proposed fix (check it): Push only the two outer corners of the drawn sea polygon far past the scene, for example out * reach * 8. The shoreline and salt(), which place the plots, stay the same. The zoom floor also hides most of it.
11. [IMG_3928, art] A small beige slab floats alone in the open sea.
   where: CityMapScene.swift sites3 ('Bridge site', 'Stadium site', 'Airport site' at fixed coordinates); CityMapPainter.swift drawSites
   cause: Landmark sites are placed at fixed offsets from the river line (bank = riverTop). This sea city has no main river, so riverTop is 0 and the Bridge site lands in the water at the plan's corner. This is inferred from position and code, not rendered.
   proposed fix (check it): Do not draw the ground quad of an unbuilt site that falls on water (ground3.water), or move it to the nearest dry ground. Keep the site and its tap.
12. [IMG_3928, art] Flat grey diamonds, grey bar patterns, dark green squares and striped rectangles sit across the middle and countryside and read as unfinished tiles.
   where: CityStreetscape.swift init (squares, car parks, lawns, countryside fields); CityTerrain.swift fields/field
   cause: Street-level ground decoration is drawn at every zoom. Far away, without its trees and cars in view, it is only flat geometric shapes.
   proposed fix (check it): Keep the streetscape patches in their own list and lay them only when zoom >= 0.3.
13. [IMG_3936, map-plots] Flat, blank cream diamonds sit in the grass and look like missing art.
   where: Lower and left parts of the map (for example near 'Lillelia' and by the shore)
   cause: A taken empty plot that the layer filters out (lifted == false) falls through to the block drawing with body() = flat 0xE9E6DD.
   proposed fix (check it): In drawItem, send any !lifted landOnly item to plot(), which already draws only a faint outline for !lifted.
14. [IMG_3936, map-plots] Many buildings are see-through ghosts, washed-out villas and houses that look unfinished or broken in a city that is already built.
   where: Across the map
   cause: Places that do not match the layer are drawn at 45% alpha. Buildings in front of a free plot are also faded.
   proposed fix (check it): Keep the buildings solid and mark only the matching places. Where a building hides a free plot, fix the plot or footprint placement instead of fading the building.
15. [IMG_3936, map-plots] Free buildings sit on bright blue diamonds and free plots have thick orange rings everywhere, so the city looks like a construction diagram rather than a rich town.
   where: Every free plot and building
   cause: Three-stroke glow on the lot polygon while scene.filtering is on. The stroke width grows as you zoom out (2.4/zoom, up to 3.6 times).
   proposed fix (check it): Use one thin, calm outline for free lots and no blue pad under buildings (a small dot tag() already marks a free building).
16. [IMG_3936, map-plots] Rows of identical grey paved squares and car parks in a strict grid read as placeholder tiles.
   where: Top right of the screen, and under 'Nordvik'
   cause: CityStreetscape fills gaps inside district squares with the same paving or parking cells on a regular grid. This is inferred from the picture and the code; I did not render it.
   proposed fix (check it): Reduce the paved and parking share and vary the filler with grass and trees. Change only the filler, not the plots.
17. [IMG_3938, map-plots] Empty plots show as dozens of thick white-framed blank shapes that dominate the map, although the city is meant to look built
   where: CityMapPainter.swift:425-444 (plot)
   cause: The edge width is max(3, 1.5/zoom) plus a halo 2.6 times wider, so the frames grow as you zoom out. Irregular lot shapes are drawn empty, and price signs are hidden below zoom 0.45.
   proposed fix (check it): Below zoom 0.55 draw a free plot as a quiet lawn patch with no halo, unless the Free layer is on. Keep the white frame and price sign when closer.
18. [IMG_3938, map-plots] Plain solid white diamonds sit among the houses like missing pictures (next to Nordsletta and on the right edge)
   where: CityMapPainter.swift:361-381 (drawItem fallback); CityMapTones.swift walls
   cause: Likely the fallback box used when a building has no picture, its image is not yet loaded, or zoom is below 0.2. Some wall colours are near white, so only a white roof shows. This was not confirmed for the specific diamonds.
   proposed fix (check it): Never paint a bare box for a built place. Keep a low-resolution picture at far zoom, or draw a muted roof and lawn footprint. Add a test that every built place has art.
19. [IMG_3938, map-plots] Farms sit on a pale see-through slab that does not match the shape of the picture
   where: CityMapPainter.swift:390-392 (standing, farm branch)
   cause: The irregular lot polygon is filled with the field texture, or with 55% gravel, under a square farm picture.
   proposed fix (check it): Use the built lot shape fitted to the art footprint, as the non-farm branch does, or an opaque field that blends with the countryside.
20. [IMG_3939, map-plots] White rash: every empty plot has a thick white rim and a soft halo, so from far away the plots read as hundreds of white rings and blobs.
   where: CityMapPainter.swift:425-445 plot(), width at line 439
   cause: The rim is max(3, 1.5/zoom) scene units with a 2.6x halo at any distance. At zoom about 0.08 that is about 19 and 49 units on a plot only 1-3 cells wide.
   proposed fix (check it): In .city zoom, fill the plot with its mown or meadow tone only, with no white rim or halo. Keep the rim from area zoom up, for the selected plot, and for offers. Tapping is unchanged.
21. [IMG_3939, map-plots] Prebuilt buildings look like empty plots: flat cream or white diamonds and stubby blocks instead of buildings.
   where: CityMapPainter.swift:369 (zoom >= 0.2 art gate), 354-359 body(), 370-381 box fallback; wall tones CityMapTones.swift:44-51
   cause: Below zoom 0.2 the building pictures are skipped and each building becomes a low prism in pale wall colours. Its roof is that colour x1.06 (house roofs excepted), almost the same white as the plot rim.
   proposed fix (check it): For far zoom, give every lifted building a roof from CityMapTones.roofs with darker sides, so it reads as a building. Or draw the existing sprite at small pixel size (SpriteShelf already sizes by pixels) if tile time allows.
22. [IMG_3940, map-plots] The yellow outline does not match the farm. It covers the fields and pen, while the farmhouse, both barns, silos and part of the greenhouse stand outside it, and it runs out over empty striped ground at the bottom. The outline is at a different angle from the fence.
   where: Map close, free farm Pettersengata 23 selected (applies to every built place on a turned street)
   cause: CityMapScene.lot() (CityMapScene.swift 646-653) rotates an irregular lotShapes quad by item.turn, the street angle from CityPlanSpot (CityStreets.swift 251). The picture cannot rotate: CityMapPainter.standing() (CityMapPainter.swift 384-404) draws it at an untransformed front corner (x+side-spare, y+side-spare) with diamond size wide x deep taken from the art. footprint() (CityMapScene.swift 655-666), used by the selection marker (CityMapSurface.swift 300-309), returns the turned lot. silhouette() (608-618), used for tap hit testing, is turned too. Ground fill and glow under the picture use the same turned lot.
   proposed fix (check it): Add one CityMapScene.ground(item) for items that have a picture and are not landOnly: the four corners of the art's own diamond (same front, spare, wide and deep maths as standing()), with no turn. Use it in lot()/footprint(), in the hit silhouette and in standing()'s ground, glow and tag. Bare plots (landOnly) keep the irregular turned shape. Add a test that for every built place the footprint encloses the picture's ground corners; it fails today on turned items.
23. [IMG_3941, map-plots] The yellow selection outline is a tilted, irregular four-sided shape that cuts through the villa and ignores its house, garden and base.
   where: CityMapScene.swift:636-672 (lotShape/lot/footprint); CityMapSurface.swift:296-308 (marker)
   cause: The outline is lot(): one of three random irregular polygons picked by a hash of the place id and turned by item.turn. The picture is an unrotated sprite anchored at the front corner (CityMapPainter.standing, 384-408), so the two share no geometry.
   proposed fix (check it): For items with art, make footprint() return the isometric diamond of the sprite's base (same front/wide/deep values standing() computes). Put those in one shared function used by both. Keep lotShape for empty plots. Keep CityMapSceneTests.testLotsAreNotSquares green (it checks the first 40 items) and add a test that a built item's outline matches its picture base.
24. [IMG_3941, map-plots] A farm with barns and silo stands on top of the villa's plot and covers part of the selected house and its outline.
   where: CityMapScene.swift:277 (draw order), 592-600 (fitted skips 'f|' art); BuildingComposer.swift:463-475
   cause: Firm art is excluded from fitting to the plot and is allowed up to 1.9 cells per side; its tall silo rises into the plot behind. Only empty plots cause front buildings to fade.
   proposed fix (check it): Fit farm and other firm art to its plot in height as well as width. Also fade any front item whose box covers the selected place, reusing the existing faded flag. Test: no built picture covers another place's base centre.
25. [IMG_3941, map-plots] Every prebuilt home sits on a doubled base: a pale grey slab sticks out beside the villa's own drawn garden base.
   where: CityMapPainter.swift:384-397 (standing)
   cause: Home art already includes its own plot (garden, fence, pool, paving), but standing() still draws a paving rectangle and lawn polygon under it.
   proposed fix (check it): Skip the paving quad and irregular lawn fill for art whose name starts with 'h|' (and other art with a baked-in base); draw only the shared base diamond in lawn colour if a ground is needed.
26. [IMG_3941, data] The picture contradicts the facts: the card says 338 m2 and 1 floor, the map shows a two or three storey luxury villa with pool and three-car garage, in Bergen, marked cheap.
   where: BuildingComposer.swift:463-467 (home); CityPictures.swift:26-30
   cause: The home picture is chosen only by country family and floor area (300 m2 and up is always level 5); floors and price are ignored.
   proposed fix (check it): Choose the level from floors as well as area (a one-floor house gets a one-storey picture) using the existing home sprites; vary by the place id so large homes are not all the same villa.
27. [IMG_3941, map-plots] Ploughed field stripes run under houses, so the villa sits in the middle of a field instead of on a plot.
   where: CityStreetscape.swift:61-64; CityTerrain.swift:299-316
   cause: In countryside districts fields() fills the whole district rectangle with crop patches without leaving out places, lots or parking.
   proposed fix (check it): Skip or clip field cells that overlap a plot rectangle (the plots list is already passed to CityStreetscape) and lay lawn there.

END OF BRIEF
