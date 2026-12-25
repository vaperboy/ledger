# Density: mockup sizes against app tokens

Owner, three times: screens feel zoomed in and bloated on iPhone. Fixed at the tokens, not page by page. Not compiled, not seen on a device.

## How it was measured
- Mockup values: CSS of `company-setup`, `hiring-stores-buying-homes`, `suppliers-equipment-manager`, `thirteen-screens`, `city-map`, `navbar-liquid` and pixel measurements of `round2-*-1.jpg`, `-4.jpg` and `phone-apps-eleven.jpg` on branch `claude/ecstatic-brahmagupta-454xy4` (phones 390 points wide, picture values are within about 2 points).
- App pictures: the `screen-shots-part-2` artifact of a `claude/next-build` run (440 point wide simulator).

## Finding
The app's text roles and control heights were already at or below the mockup values. Raising them to the mockup values would have made the game look bigger, so they were left alone. The bloat came from card padding, page margin, section gaps, corner radii on phone app pages, and free text sizes (`mbFace`) above the ramp.

## Values
| Element | Mockup (390 wide) | App before | App now |
|---|---|---|---|
| Page title | 22 to 30 | pageTitle 22 | 22 |
| Section or screen title | 16 to 19 | screenTitle 15, momentTitle 18 | same |
| Card title | 15 to 16 | cardTitle 14 | 14 |
| Body | 14 to 15 | body 13 | 13 |
| Caption | 12 to 14 | caption 11, micro 11 | 11 |
| Chip text | 13 to 15 | buttonS 12 | 12 |
| Big money figure | 40 to 48 | dashFigure 30, pageFigure 40 | same |
| Page side margin | 20 (16 approved 20 Dec) | `Space.page` 18 | 16 |
| Card padding | 12 to 16 (12 approved 20 Dec) | 18 on phone pages, 14 elsewhere | `Space.card` 12 |
| Gap between cards | 8 to 12 | `Space.gutter` 10 | 10 |
| Section gap | 16 to 24 | `Space.xl` 26, `Space.xxl` 34 | 20, 26 |
| Card corner, game pages | 14 | `Radius.card` 14 | 14 |
| Card corner, phone pages | 14 to 19 | 20 to 26 on most looks | at most 18 |
| Photo corner, phone pages | 12 to 16 | up to 26 | at most 16 |
| Row height | 48 to 56 | `Space.row` 44 plus padding | unchanged |
| Button height | 44 to 54 | large 40, compact 30, 44 touch | unchanged |
| Tab bar | 64 to 66 | 56, orb 52 | unchanged |
| Sub-tab bar | 52 outer, 44 inner | 48 outer, 44 inner | unchanged |
| Icons | 18 to 23 | 13, 16, 20, tab 22 | unchanged |

## Free text sizes
`mbFace` sizes are now fitted to the text roles in one place (`MBFaceRamp`), so no call site changed. 88 of 337 literal calls draw smaller.

| Asked | Drawn |
|---|---|
| below 16 | as asked, at most 15 |
| 16 to 18.5 | 15 |
| 19 to 21.5 | 18 |
| 22 to 25.5 | 20 |
| 26 to 31.5 | 24 |
| 32 to 43.5 | 30 |
| 44 and up | 40 |

Dynamic Type still scales every size. Touch targets stay at 44.

## Follow-up: 30 feature files with the most hard-coded sizes
Literal `mbFace` or `mbSmallText` sizes and literal frame widths or heights of two digits or more. Literal padding and spacing are already blocked by `design-guard.py`. Many frames are drawings and pictures, so check each before changing it.

| # | File | Font sizes | Fixed frame sizes | Total |
|---|---|---|---|---|
| 1 | `Features/Build/BuildDrawings.swift` | 4 | 27 | 31 |
| 2 | `Features/Build/CityContestPages.swift` | 17 | 10 | 27 |
| 3 | `Features/Build/VenturePages.swift` | 15 | 1 | 16 |
| 4 | `Features/Contracts/ContractPaperKit.swift` | 13 | 3 | 16 |
| 5 | `Features/Build/BuildKit.swift` | 11 | 4 | 15 |
| 6 | `Features/Build/CityMapView.swift` | 10 | 4 | 14 |
| 7 | `Features/Build/OwnBuildingModel.swift` | 11 | 3 | 14 |
| 8 | `Features/Company/EntityExpansion.swift` | 0 | 14 | 14 |
| 9 | `Features/Cosmetics/CosmeticTryOn.swift` | 0 | 14 | 14 |
| 10 | `Features/Account/ChooseGamePage.swift` | 10 | 3 | 13 |
| 11 | `Features/Contracts/ContractAgreement.swift` | 13 | 0 | 13 |
| 12 | `Features/Gallery/GalleryStage8c.swift` | 0 | 13 | 13 |
| 13 | `Features/Marketplace/ClosingSalePages.swift` | 11 | 2 | 13 |
| 14 | `Features/Build/CityAreaCards.swift` | 12 | 0 | 12 |
| 15 | `Features/Founding/FoundingMoment.swift` | 0 | 12 | 12 |
| 16 | `Features/Gallery/GalleryCatalog.swift` | 0 | 12 | 12 |
| 17 | `Features/World/ElectionScreen.swift` | 0 | 12 | 12 |
| 18 | `Features/Build/BuildTabView.swift` | 10 | 1 | 11 |
| 19 | `Features/Build/CityRareBidPage.swift` | 10 | 1 | 11 |
| 20 | `Features/Founding/FirstTradePage.swift` | 8 | 3 | 11 |
| 21 | `Features/Luxury/MuseumPages.swift` | 0 | 11 | 11 |
| 22 | `Features/Build/BuildingFloorsPage.swift` | 9 | 1 | 10 |
| 23 | `Features/Cosmetics/AvatarPickers.swift` | 0 | 10 | 10 |
| 24 | `Features/Build/BuildingStylePage.swift` | 6 | 3 | 9 |
| 25 | `Features/Build/CityUseChangePage.swift` | 9 | 0 | 9 |
| 26 | `Features/Build/RentPlotScreen.swift` | 8 | 1 | 9 |
| 27 | `Features/Company/ProjectTimelineViews.swift` | 0 | 9 | 9 |
| 28 | `Features/Build/BuildCityMap.swift` | 2 | 6 | 8 |
| 29 | `Features/Build/BuyLandScreen.swift` | 8 | 0 | 8 |
| 30 | `Features/Build/CityPlacePanel.swift` | 7 | 1 | 8 |
