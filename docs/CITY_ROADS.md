# City roads by country

Data file: `docs/city_roads.json`. Researched 24 Dec 2026.

Reliability: junction counts are real OpenStreetMap counts turned into shares by an estimate. Driving side is established fact. Patterns, curviness, trams, cycle tracks, tree density and every `floorsMax` are estimates informed by the sources below, not legal limits. Line colours are sourced only where the source list says so.

## Vocabulary

| pattern | meaning | how to draw in the isometric tile map (plots stay easy to see) |
|---|---|---|
| organic | old, irregular streets, small squares | 1-tile lanes that jog one tile every 3-5 tiles with T junctions; keep every plot a clean rectangle of at least 2x2 touching a street |
| blockperimeter | dense closed blocks, streets roughly regular but turning | rectangular blocks 4x3 to 6x4, offset neighbouring block rows so few streets run straight across; green courtyard in the middle |
| radial | spokes from a centre plus ring roads | 2-3 wide spokes drawn as tile staircases to a central square, one ring; blocks between stay rectangular |
| grid | straight crossing streets | even blocks, all 4-way junctions, one wider avenue every 3-4 streets |
| contour | curving streets that follow hills or water | long roads with soft 1-tile bends parallel to the water edge, few cross links; plots in strips along one side |
| culdesac | looping collector with dead ends | one winding collector, short stubs ending in a round turning tile, a plot each side of the stub |
| superblock | wide arterials around towers in green space | 2-lane-each-way roads every 8-12 tiles, narrow inner loop, free-standing slabs with grass between; mark each plot with a paving pad |
| bigblock | industry: few roads, large lots | wide straight-ish road with 1-2 bends, lots 6x4 and up with fenced yards, cul-de-sac spurs |

Curviness: 0 is ruler straight, 1 is constantly bending. Junction shapes: draw a roundabout as a 2x2 ring with a grass centre; lights as stop lines plus poles; priority as plain (give-way teeth; US and CA stop bars).

## Table

R/L/P = roundabout / lights / priority, percent of main-road junctions.

| CC | centre / inner / suburb / industry | curv | R/L/P % | side | lines mid/edge | tram | cycle | trees | max floors C/I/S/Ind + tower |
|---|---|---|---|---|---|---|---|---|---|
| NO | organic / blockperimeter / contour / bigblock | 0.65 | 21/6/73 | right | yellow/white | y | y | 0.6 | 7/6/3/4 + 37 |
| SE | blockperimeter / blockperimeter / contour / bigblock | 0.55 | 26/11/63 | right | white/white | y | y | 0.65 | 7/7/8/4 + 73 |
| DK | organic / blockperimeter / culdesac / bigblock | 0.45 | 15/22/63 | right | white/white | y | y | 0.5 | 6/6/3/3 + 30 |
| FI | blockperimeter / blockperimeter / contour / bigblock | 0.55 | 20/22/58 | right | white/white | y | y | 0.75 | 8/7/8/4 + 35 |
| PL | organic / blockperimeter / superblock / bigblock | 0.35 | 18/12/70 | right | white/white | y | y | 0.55 | 6/8/11/4 + 53 |
| LT | organic / radial / superblock / bigblock | 0.6 | 10/25/65 | right | white/white | n | y | 0.7 | 5/6/16/4 + 33 |
| DE | organic / blockperimeter / contour / bigblock | 0.45 | 10/29/61 | right | white/white | y | y | 0.65 | 6/6/4/4 + 60 |
| UK | organic / contour / culdesac / bigblock | 0.65 | 30/21/49 | left | white/white | y | n | 0.45 | 8/5/3/3 + 72 |
| IE | organic / contour / culdesac / bigblock | 0.6 | 31/28/41 | left | white/yellow | y | n | 0.4 | 7/5/3/3 + 22 |
| FR | organic / radial / culdesac / bigblock | 0.45 | 54/22/24 | right | white/white | y | y | 0.5 | 8/8/5/3 + 50 |
| ES | organic / blockperimeter / blockperimeter / bigblock | 0.35 | 53/16/31 | right | white/white | y | y | 0.5 | 8/9/8/4 + 52 |
| IT | organic / radial / contour / bigblock | 0.55 | 32/9/59 | right | white/white | y | n | 0.4 | 6/7/6/3 + 50 |
| NL | organic / blockperimeter / culdesac / bigblock | 0.45 | 33/16/51 | right | white/white | y | y | 0.55 | 5/5/3/3 + 58 |
| CH | organic / blockperimeter / contour / bigblock | 0.6 | 14/17/69 | right | white/white | y | y | 0.55 | 6/6/4/4 + 50 |
| US | grid / grid / culdesac / bigblock | 0.2 | 4/27/69 | right | yellow/white | n | n | 0.5 | 40/6/2/2 + 104 |
| CA | grid / grid / culdesac / bigblock | 0.2 | 4/37/59 | right | yellow/white | n | n | 0.5 | 40/6/2/2 + 90 |
| AU | grid / grid / culdesac / bigblock | 0.3 | 47/32/21 | left | white/white | y | n | 0.55 | 30/4/2/2 + 100 |
| JP | organic / organic / organic / bigblock | 0.4 | 1/60/39 | left | white/white | n | n | 0.2 | 10/6/3/4 + 64 |
| KR | organic / grid / superblock / bigblock | 0.45 | 2/50/48 | right | yellow/white | n | y | 0.45 | 15/7/35/5 + 123 |
| SG | organic / radial / superblock / bigblock | 0.55 | 2/45/53 | left | white/white | n | y | 0.85 | 8/16/40/9 + 66 |
| AE | grid / superblock / culdesac / bigblock | 0.3 | 20/35/45 | right | white/yellow | n | n | 0.3 | 30/12/3/3 + 163 |
| BR | grid / organic / contour / bigblock | 0.45 | 5/15/80 | right | yellow/white | n | n | 0.4 | 25/8/4/3 + 80 |
| MX | grid / grid / organic / bigblock | 0.3 | 3/20/77 | right | yellow/white | n | n | 0.35 | 12/6/3/3 + 67 |

Area meaning: C centre, I inner neighbourhoods, S suburbs, Ind industrial edge, tower = special high-rise district.

## Street feel (all estimate)

| countries | width and pavement | trees |
|---|---|---|
| NO SE FI DK | medium streets, wide pavements, cobble in old centres, cycle lanes beside kerb | many outside the old core |
| NL | narrow, brick paving, separated red cycle tracks | canal and street rows |
| DE CH PL LT | medium centre, wide avenues; LT and PL estates have very wide roads and large verges | high |
| UK IE | narrow, tight kerbs, parked cars, front gardens in suburbs | patchy |
| FR ES IT | narrow old lanes, broad boulevards with deep pavements and cafes | boulevard rows |
| US CA AU | wide carriageways, parking lanes, grass verge in suburbs | suburban |
| JP KR | narrow side streets with painted rather than raised pavements (mostly JP); KR has very wide arterials | low to medium |
| SG AE | wide multi-lane arterials, medians; SG covered walkways and dense planting; AE palms | SG very high, AE low |
| BR MX | medium streets, uneven pavements, one-way grids | medium-low |

## Heights: well-known rules

- Washington DC: street width plus 20 ft, up to 90 ft residential, 130 ft commercial [https://en.wikipedia.org/wiki/Height_restriction_laws].
- Paris: 25 / 31 / 37 m ceilings; towers go to La Defense [https://realtimes.co/dives/Skyscraper-Day-2026-09/height-rules/].
- London: protected views of St Paul's and others; towers cluster in the City and Canary Wharf [https://realtimes.co/dives/Skyscraper-Day-2026-09/height-rules/].
- Rome: St Peter's dome, 136 m, inside the walls [https://en.wikipedia.org/wiki/Height_restriction_laws].
- Church or landmark view rules: common unwritten or written rule in Europe [https://en.wikipedia.org/wiki/Height_restriction_laws]; give old centres the low cap.
- Special districts with towers are allowed in every country here (estimate).

## Junction method

- Source: Geofabrik Taginfo per country extract (tags `junction=roundabout`, `highway=mini_roundabout`, `traffic_signals`, `stop`, `give_way`), read 24 Dec 2026.
- Roundabouts = ways / 2.5 + mini. Signalised junctions = signal nodes / 3. Main-road junctions = 2 per 1,000 people. All three constants are estimates. Priority = the rest.
- Check: Norway gives 2,213 ways-based roundabouts against 2,338 in https://www.discovercars.com/blog/roundabouts (2023). Other editions and countries differ by up to about 2x (https://www.discovercars.com/blog/roundabouts-2026).
- Hand-set shares: LT, NL, DK, JP, KR, SG, AE, BR, MX (reason in each JSON entry).
- Shares exaggerate roundabouts and lights compared with all street corners, on purpose: side-street corners should be drawn as priority and not counted.

| CC | roundabout ways | mini | signal nodes | stop | give way | people (M, estimate) |
|---|---|---|---|---|---|---|
| NO | 5532 | 102 | 2145 | 222 | 6280 | 5.6 |
| SE | 12965 | 298 | 7034 | 9388 | 29088 | 10.6 |
| DK | 3816 | 301 | 13095 | 460 | 76945 | 6.0 |
| FI | 5432 | 36 | 7336 | 1933 | 18429 | 5.6 |
| PL | 30335 | 794 | 25884 | 23541 | 63323 | 36.6 |
| LT | 1206 | 25 | 1545 | 1214 | 7369 | 2.9 |
| DE | 36982 | 2441 | 144376 | 27810 | 175286 | 83.5 |
| UK | 62802 | 15717 | 85957 | 7646 | 171520 | 69 |
| IE | 7725 | 1455 | 12291 | 30228 | 30435 | 7.3 |
| FR | 149275 | 14630 | 91744 | 449245 | 347459 | 68.5 |
| ES | 124257 | 1785 | 46722 | 66408 | 117661 | 49 |
| IT | 87026 | 2483 | 33304 | 184394 | 101663 | 59 |
| NL | 29145 | 109 | 43361 | 1143 | 55552 | 18 |
| CH | 5493 | 287 | 9408 | 9433 | 36878 | 9 |
| US | 57655 | 2492 | 552475 | 1084302 | 60447 | 340 |
| CA | 7152 | 307 | 91347 | 255293 | 11256 | 41.5 |
| AU | 64226 | 107 | 52568 | 25494 | 83933 | 27.5 |
| JP | 239 | 57 | 206683 | 93527 | 120 | 123.5 |
| KR | 3014 | 169 | 18790 | 422 | 415 | 51.7 |
| BR | 35704 | 3250 | 48601 | 74284 | 8171 | 213 |
| MX | 7892 | 418 | 20965 | 5777 | 138 | 131 |

Lithuania note: per person it does not have unusually many signals nationally (Germany has about three times as many in this data). The LT share is raised from the raw 9% to reflect Vilnius main junctions.

## Sources per country

General: [Boeing] https://arxiv.org/pdf/1808.00600 (street orientation order, 0 = no grid, 1 = perfect grid) ; [markings] https://en.wikipedia.org/wiki/Road_surface_marking ; [height laws] https://en.wikipedia.org/wiki/Height_restriction_laws ; [trams] https://en.wikipedia.org/wiki/List_of_tram_and_light_rail_transit_systems

- **NO**: counts https://taginfo.geofabrik.de/europe:norway . Oslo irregular (Boeing: order 0.008, dead ends 20%). Yellow centre line [markings]. Oslo old cap 42 m (about 12-13 floors), new plan up to 125 m at Oslo S, adoption status unconfirmed: https://www.thelocal.no/20230928/why-oslos-skyline-could-soon-be-home-to-taller-high-rises , https://www.kommunal-rapport.no/nyheter/oslo-vil-apne-for-hoyhus-pa-opp-til-125-meter/454950
- **SE**: counts https://taginfo.geofabrik.de/europe:sweden . Stockholm irregular, water-bound (Boeing: 0.006, circuity 1.09). Line colour and heights estimate.
- **DK**: counts https://taginfo.geofabrik.de/europe:denmark . Copenhagen (Boeing: 0.029). Line colour and heights estimate.
- **FI**: counts https://taginfo.geofabrik.de/europe:finland . Helsinki (Boeing: 0.006, dead ends 40%, short blocks). Wikipedia still describes yellow no-passing centre lines; white used here as the post-2020 rule (estimate). Heights estimate.
- **PL**: counts https://taginfo.geofabrik.de/europe:poland . Warsaw (Boeing: 0.036). Warsaw tower bands and draft plan: https://realtimes.co/dives/Skyscraper-Day-2026-09/height-rules/
- **LT**: counts https://taginfo.geofabrik.de/europe:lithuania . Vilnius microdistricts west of the centre linked by 4-8 lane roads: https://www.truelithuania.com/soviet-micro-districts-in-vilnius-168 . Standard 5, 9, 12 storey blocks, first 16 storey 1980: https://www.mmcentras.lt/cultural-history/cultural-history/architecture/19701979-the-lithuanian-architecture-schoolyears-of-triumph/urban-development-and-residential-architecture/78850 . Europa Tower 33 floors: https://en.wikipedia.org/wiki/Europa_Tower . About 280 signalised junctions in Vilnius is from a circa 2019 news report surfaced by web search, exact page not verified, treat as dated. No trams.
- **DE**: counts https://taginfo.geofabrik.de/europe:germany . Berlin and Munich (Boeing: 0.011, 0.078). Frankfurt high-rise sites, Munich 100 m cap faded: https://realtimes.co/dives/Skyscraper-Day-2026-09/height-rules/. 22 m Berlin eaves height is from general knowledge (estimate).
- **UK**: counts https://taginfo.geofabrik.de/europe:united-kingdom . London (Boeing: 0.015, 4-way only 7%, dead ends 25%). St Paul's sightlines and protected views, City tower cluster: https://realtimes.co/dives/Skyscraper-Day-2026-09/height-rules/
- **IE**: counts https://taginfo.geofabrik.de/europe:ireland-and-northern-ireland . Dublin (Boeing: 0.024, dead ends 28%). White centre, yellow edge: https://en.wikipedia.org/wiki/Road_surface_marking. Heights estimate. Extract includes Northern Ireland.
- **FR**: counts https://taginfo.geofabrik.de/europe:france . Paris (Boeing: 0.016, circuity 1.02). Paris 25 m centre, 31 m outer, 37 m top ceiling; La Defense outside it: https://realtimes.co/dives/Skyscraper-Day-2026-09/height-rules/
- **ES**: counts https://taginfo.geofabrik.de/europe:spain . Madrid, Barcelona (Boeing: 0.019, 0.108; Barcelona Eixample is a famous grid). Madrid regulates by masterplan: https://realtimes.co/dives/Skyscraper-Day-2026-09/height-rules/
- **IT**: counts https://taginfo.geofabrik.de/europe:italy . Rome (Boeing: 0.005). Nothing inside the Aurelian walls above St Peter's 136 m: https://en.wikipedia.org/wiki/Height_restriction_laws. Milan no citywide cap, UniCredit 231 m: https://realtimes.co/dives/Skyscraper-Day-2026-09/height-rules/
- **NL**: counts https://taginfo.geofabrik.de/europe:netherlands . Amsterdam (Boeing: 0.071). Above 30 m counts as high-rise, four height regimes: https://realtimes.co/dives/Skyscraper-Day-2026-09/height-rules/. All lines white: https://en.wikipedia.org/wiki/Road_surface_marking. About 5,300-5,500 signalised junctions: https://www.stevencanplan.com/2016/06/chicago-has-too-many-traffic-signals/
- **CH**: counts https://taginfo.geofabrik.de/europe:switzerland . Zurich irregular, hilly and lakeside (estimate). Heights estimate.
- **US**: counts https://taginfo.geofabrik.de/north-america:us . Grid order high (Boeing: Chicago 0.90, Manhattan 0.67, but Boston 0.03, Charlotte 0.002). Yellow centre: https://en.wikipedia.org/wiki/Road_surface_marking. Washington DC street width plus 20 ft, max 90/130/160 ft: https://en.wikipedia.org/wiki/Height_restriction_laws
- **CA**: counts https://taginfo.geofabrik.de/north-america:canada . Vancouver 0.75, Toronto 0.47, Montreal 0.20 (Boeing). Yellow centre: https://en.wikipedia.org/wiki/Road_surface_marking. Vancouver view corridors, Montreal below Mount Royal (200 m): https://en.wikipedia.org/wiki/Height_restriction_laws
- **AU**: counts https://taginfo.geofabrik.de/australia-oceania:australia . Melbourne 0.34, Sydney 0.09 (Boeing). White lines, yellow only in snow: https://en.wikipedia.org/wiki/Road_surface_marking. NSW 4,860 signal sites: https://en.wikipedia.org/wiki/Traffic_signal_operation_in_New_South_Wales
- **JP**: counts https://taginfo.geofabrik.de/asia:japan . Tokyo 0.05, short blocks 50 m (Boeing). Over 200,000 signals: https://easts.info/on-line/proceedings/vol.15/pdf/I_PP4037.pdf . Low-rise zones capped at 10 or 12 m: https://japanpropertyresearch.com/en/guides/japan-building-height-limits . Orange/yellow centre lines mean no overtaking: https://en.wikipedia.org/wiki/Road_surface_marking
- **KR**: counts https://taginfo.geofabrik.de/asia:south-korea . Seoul 0.009 (Boeing). Yellow centre: https://en.wikipedia.org/wiki/Road_surface_marking. 35 floor residential limit scrapped: https://www.koreaherald.com/article/3035144
- **SG**: counts https://taginfo.geofabrik.de/asia:malaysia-singapore-brunei . Singapore 0.005 (Boeing). White centre lines: https://lta.gov.sg/content/dam/ltagov/upcoming_projects/SDRE/Revised/SDRE14-8_RMS_1-14-MAY_2019.pdf . 280 m cap near Paya Lebar air base until 2030: https://en.wikipedia.org/wiki/Height_restriction_laws. Extract mostly Malaysia, so its counts are not used.
- **AE**: counts https://taginfo.geofabrik.de/asia:gcc-states . Dubai 0.031, few 4-way junctions 7% (Boeing). No marking or height source found: estimate. Counts cover all Gulf states.
- **BR**: counts https://taginfo.geofabrik.de/south-america:brazil . Sao Paulo 0.002 (Boeing), so larger cities are not one clean grid. Lines and heights estimate.
- **MX**: counts https://taginfo.geofabrik.de/north-america:mexico . Mexico City 0.15 (Boeing). Yellow centre commonly used (search summary of road-line guides, treat as estimate). Heights estimate.
