# Store shelves and plans, gold balance, Profile and its shelf, look editor (for the double trophies row, give the row that stays the test name profile-trophies-all and change FeatureToursWardrobe, not ScreenShotsApps)

Faults seen on the pictures of batch 34 and confirmed in the newest code on 25 Dec 2026. Files: native/App/Ledger/Features/Paywall/PaywallView.swift, native/App/Ledger/Features/Wardrobe/CompanyLookStudio.swift, native/App/Ledger/Features/Wardrobe/WardrobeEditor.swift, native/App/Ledger/Features/Wardrobe/WardrobeBusinessPart.swift, native/App/Ledger/Design/Components/MBTabHost.swift, native/App/Ledger/Features/Store/StorePreviews.swift, native/App/Ledger/Features/Store/StoreLookShelf.swift, native/App/Ledger/Features/Store/StoreShelves.swift, native/App/Ledger/Features/Store/StoreSets.swift, native/App/Ledger/Features/Store/StoreParts.swift, native/App/Ledger/Features/Store/StoreHero.swift, native/App/Ledger/Features/Store/ProPlans.swift, native/Engine/Sources/Simulation/Resources/Content/cosmetics/gold_cosmetics.json, native/Engine/Sources/Simulation/Resources/Content/season/season_1.json, native/Engine/Sources/Simulation/Resources/Content/season/season_2.json, native/App/Ledger/Resources/Content/art/offer.pro.jpg, native/App/Ledger/Resources/Content/art/moneypack.free.webp, native/App/Ledger/LedgerApp.swift, native/App/Ledger/Core/Online/StoreSession.swift, native/App/Ledger/Design/Components/MBGoldPill.swift, native/App/Ledger/Features/Trophies/ProfileShelf.swift, native/App/Ledger/Features/Trophies/ShelfSummary.swift, native/App/Ledger/Design/RewardThumb.swift, native/Engine/Sources/Simulation/Artifacts.swift, native/App/Ledger/Features/Profile/ProfileBento.swift, native/App/Ledger/Features/Profile/ProfileSummary.swift, native/App/Ledger/Features/Profile/ProfileHeader.swift, native/App/Ledger/Design/Components/ProfileFront.swift, native/App/Ledger/Features/Friends/PeopleHeader.swift, native/App/Ledger/Features/Cosmetics/CardViews.swift, native/App/Ledger/Features/Profile/NicheCell.swift, native/App/LedgerUITests/FeatureToursWardrobe.swift

## 14. P61-paywall (words, clear)
'Comfort and looks, never game progress.' next to '+250 gold, once'. The terms (A02) say 'Gold buys boxes, cosmetics and in-game money', so the pack does buy progress.
- Where: native/App/Ledger/Features/Paywall/PaywallView.swift:39
- Cause: The sentence is not true. The plans give gold, and gold buys in-game money (native/Engine/Sources/Simulation/MoneyPacks.swift; TermsView.swift:13). The plans also double the weekly money grant and unlock pass steps (ProPlans.swift:176-185). The newest code still shows it, now under all three plans.
- Fix: Replace the sentence with a true one: 'Every business and place can be reached without paying.' if the owner confirms that, or 'Gold can also be swapped for game money.'
- Test: Words test: while MoneyPacks.packs is not empty, the plans page does not say 'never game progress'. Fails today.

## 53. C21-company-customise-icon.jpg (art, serious)
Logo choices are flat symbols (cup, %, plane, cake). 'Original · In use' shows a cup symbol, but the logo actually in use above is the drawn coffee-and-croissant picture.
- Where: native/App/Ledger/Features/Wardrobe/CompanyLookStudio.swift:151-157; native/App/Ledger/Design/Components/LogoTile.swift:26
- Cause: iconItems draws Original as .emblem(own), a symbol, while the company wears LogoTile, which shows the picture trade.<tradeID> when no mark or colour is set. The tile therefore never matches what is worn. KNOWN 391 is a different fault (the real logos come after 87 tiles).
- Fix: Add a WardrobeItemArt case that draws LogoTile(logoID, tradeID, hue, mark) and use it for Original and for the marks.
- Test: App test: for a café with no mark, the Original item's art is the trade picture (trade.cafe), the same key LogoTile resolves.

## 54. C21-company-customise-icon.jpg (words, small)
A café is offered logos named 'Accounting firm' and 'Regional airline'. The third name is cut: 'Bakery and pas...'.
- Where: native/App/Ledger/Features/Wardrobe/CompanyLookStudio.swift:151-161; native/App/Ledger/Features/Wardrobe/WardrobeEditor.swift:205
- Cause: Each mark is titled with the trade it was drawn for (e.data.catalog[id].name), so a café is offered a logo called 'Accounting firm'. The title allows two lines but has no vertical fixedSize, and the picture shows it cut to one line. Small.
- Fix: Name the marks by what is drawn (cup, percent sign, plane, cake) and add .fixedSize(horizontal: false, vertical: true) to the tile title.
- Test: App test: no mark title in iconItems equals a trade name from the catalog.

## 55. C23-company-customise-name.jpg (words, small)
Rename warning 'Costs £554; about a third of customers lose track of you. Then you wait 26 weeks.' does not say what you wait for.
- Where: native/App/Ledger/Features/Wardrobe/CompanyLookStudio.swift:106-107
- Cause: The sentence ends in 'Then you wait 26 weeks.' and never says that the wait is for the next rename. The rule is GameEngine.renameCooldownWeeks. Small.
- Fix: End it with 'You can change it again after 26 weeks.'
- Test: App test on the rename text: it contains 'change it again' and the cooldown number.

## 153. G17-store-10.jpg (also G22-store-15.jpg) (numbers, clear)
Night set says "4 items you do not have" but its picture shows five things: the red card, two backdrops, the name badge and a sand-coloured home theme. The sand theme looks like the Sand background that H02 shows as "In use".
- Where: native/App/Ledger/Features/Store/StorePreviews.swift:78-91 (StoreSetStage); count text StoreSets.swift:286-287. Real pictures: G13-store-6 and G14-store-7 (not G17/G22).
- Cause: The stage falls back to the player's own worn home (line 78) and worn card (line 79) when the set holds none, or when the player already owns that piece, and line 91 always draws the home panel. The Night set (gold_cosmetics.json:347) has 5 pieces. The player owns screen.citynight, so 4 are sold, but the player's own Sand home is drawn as a fifth. The Copper set uses the same stage. The money is right: 560 less 25% is 420.
- Fix: Draw the home panel and ground only when the sold items hold a screenBackground, and the card only when they hold a bankCard. Otherwise use the plain navy ground.
- Test: App unit test: put the drawn pieces in a pure list. For a player who owns screen.citynight, the drawn ids of the Night set must equal the ids of the sold items (4), with no worn item among them.

## 154. H02-customise-app.jpg, H05-customise-you.jpg (layout, small)
The tile grid ends in a half-cut row above the bottom bar: in H02 the prices "60 gold" and "260 gold" are sliced through, and in H05 the third row shows pictures with no names.
- Where: native/App/Ledger/Features/Wardrobe/WardrobeEditor.swift:52-60 (GeometryReader with .clipped()) and :82-93 (MBScroll of choices); bar padding in Design/Components/MBTabHost.swift:75-100
- Cause: The editor is measured inside the safe area that mbClearsTabBar has already padded above the bar, and .clipped() then cuts the scroll there. Rows are sliced at about 830 pt with empty space down to the bar at about 858 pt. Other pages (H03) scroll under the bar and fade.
- Fix: Let the choices scroll run to the bottom edge under the bar with the shared fade, and keep the bottom content margin so the last row can be scrolled clear of the bar.
- Test: UI test on Change your look, parts You and App: the scroll area must reach the top of the tab bar with no gap, and after scrolling to the end the last tile's name and state line must be fully above the bar.

## 155. G19-store-12.jpg (words, clear)
Old town roof says "A roof for buildings in old European and Canadian countries. Only looks." "Canadian countries" makes no sense.
- Where: native/Engine/Sources/Simulation/Resources/Content/cosmetics/gold_cosmetics.json:277 (style.oldtown), shown by StoreSets.swift:319. Seen in G18-store-11.
- Cause: The detail text itself reads 'A roof for buildings in old European and Canadian countries. Only looks.'
- Fix: Change the text to 'A roof for old town streets in Europe and Canada. Only looks.'
- Test: Catalogue text test: no buildingStyle detail may contain 'Canadian countries'.

## 156. G24-store-17.jpg (words, small)
Footnote a child will not follow: "Artifacts are traded for cash in auctions, which take a 10% fee out of the economy."
- Where: native/App/Ledger/Features/Store/StoreParts.swift:19 (StoreText.goldRule), shown at StoreGoldShelf.swift:140 and PurchasePage.swift:222, 226
- Cause: The sentence explains the auction fee in economy language: 'which take a 10% fee out of the economy'.
- Fix: Write 'You can sell artifacts for cash at auction. The auction keeps 10% of the price.'
- Test: Wording test on StoreText.goldRule: it must not contain 'out of the economy' and must still name the 10%.

## 159. G14-app-season.jpg, G15-season-collection.jpg, S04-S9-season.jpg (words, small)
The pass card says "Founder Edition" under "Founder's regalia" at Tier 0, while the Store sells "Founder's Edition" for $199.99. The spelling differs, and it reads as if the player already owns it.
- Where: native/Engine/Sources/Simulation/Resources/Content/season/season_1.json:3, shown through SeasonSummary.swift:74 at BattlePassPage.swift:95; plan title at ProPlans.swift:126
- Cause: Season 1 itself is named 'Founder Edition', almost the same as the paid plan 'Founder's Edition' (199.99). On the pass card it reads as if the player owns the plan.
- Fix: Give the season a name that is not the plan's, for example 'Season 1'.
- Test: Test over all seasons: no season name may equal a StorePlan title once apostrophes and a final s are ignored.

## 161. G13-store-6.jpg, G07-store-shelf-season.jpg, G24-store-17.jpg (missing, clear)
Founder's Edition, $199.99, says only "Season 1 only" and nothing about what you get.
- Where: native/App/Ledger/Features/Store/ProPlans.swift:62
- Cause: The founder tile's fact is only 'Season 1 only', while Plus (line 60) and Pro (line 61) say what they give. The full list (lines 181-189) is only on the page behind the tap.
- Fix: Use 'Plus for life and 2,500 gold. Season 1 only', with the figure taken from GoldPrices.founderBundleGold.
- Test: Unit test: the founder fact must contain the founder gold amount and 'Plus for life' while it is on sale.

## 162. G08-store-shelf-plans.jpg, G25 store pictures (art, small)
The card sold as "Magnate Pro" has a picture with "PREMIUM" printed on it.
- Where: native/App/Ledger/Resources/Content/art/offer.pro.jpg (unchanged in the newest code); title at ProPlans.swift:125
- Cause: 'PREMIUM' is painted into the picture. The product is now titled 'Plus for life', and 'premium' is also the paid track of the pass, so the picture names something else.
- Fix: Repaint the card without any word on it.
- Test: Picture check: offer.pro holds no lettering that differs from the plan title.

## 163. S04-S9-season.jpg vs S01-S9, S02-S9, S03-S9 (numbers, clear)
The gold balance reads "0" on the Battle Pass page, while the other pages of the same run show 2,075.
- Where: native/App/Ledger/Features/Goals/GoalsApp.swift:14 (gold pill); Design/Components/MBGoldPill.swift:23, 46; Core/Online/StoreSession.swift:58-75 and 88-109; Ledger/LedgerApp.swift start tasks
- Cause: The pill shows StoreSession.gold, which is 0 until StoreSession.load() has run. Nothing loads it at app start, and Goals does not load it. The Store, Profile and look pages each do, which is why S01 to S03 show 2,075. From the code, a player with a saved server copy sees that copy, but on a new phone or fresh install Goals shows 0 until one of those pages is opened. Why the session was empty in that test run is not proven: there is no relaunch note, so the test link probably starts the app fresh.
- Fix: Load the session once at app start, after online.start(), and let the pill show no figure until the session is loaded or has a saved copy.
- Test: UI test: start the app with gold in the vault, open Goals first, and compare the pill with the Store's figure. Today it reads 0. Unit test: the pill has no figure while the session is not loaded.

## 164. S01-S9-store-top.jpg (words, small)
The bank card is named "You", while the profile and look editor of the same run show the name "Alex".
- Where: native/App/Ledger/Features/Store/StorePreviews.swift:38 (StorePlayer.name); used at StoreLookShelf.swift:133 and 250, StorePreviews.swift:57 and 89, StoreShelves.swift:126
- Cause: The Store falls back to 'You' when no online name is saved. Profile and the look editor fall back to the game's player name (ProfileView.swift:159, WardrobeYouPart.swift:72).
- Fix: Fall back to store.engine?.state.player.name in the Store too, and to 'You' only when that is empty.
- Test: Unit test: with no saved name and engine player 'Alex', the Store card holder must be 'Alex'.

## 165. F09-app-profile-lower.jpg, G22-profile-shelf.jpg (words, clear)
"Trophy shelf, 6 pieces" shows bank cards (Teal wave card, Forest card) with counts such as "912 of 1500" and "3394 of 5000", not the six trophies in F10. The counts are not explained.
- Where: native/App/Ledger/Features/Trophies/ProfileShelf.swift:53-60 and 140; ShelfSummary.swift:44; native/Engine/Sources/Simulation/Artifacts.swift:131-133 (label)
- Cause: 'Trophy shelf' lists the cabinet, which holds cards and artifacts from boxes, while real trophies are another list. The plate is the copy number, 'serial of edition', printed without a word, so '912 of 1500' looks like progress.
- Fix: Name the shelf for what it holds, for example 'Cards and collectibles', also in RewardThumb.swift:97, 128, 467, 475-476, StoreSession.swift:935-937 and the gift texts. Write the label as 'No. 912 of 1,500'.
- Test: Unit tests: ArtifactCatalog.label for serial 912 of 1500 must start with 'No.', and the shelf title must not contain 'Trophy' when it holds cards.

## 166. F09-app-profile-lower.jpg (layout, small)
Trophies are listed twice on one screen: "6 trophies of 112" and, further down, "Trophies 6 of 112".
- Where: native/App/Ledger/Features/Profile/ProfileBento.swift:91-101 and native/App/Ledger/Features/Trophies/ProfileShelf.swift:85-95
- Cause: Two rows on the same page show the same count and open the same .trophies page.
- Fix: Keep the first row (the feature tour uses profile-trophies-tile) and leave only Collections under the shelf. Point ScreenShotsApps.swift:52 at the row that stays. The trophies page stays reachable.
- Test: UI test on Profile: exactly one element opens the trophies page.

## 167. F09-app-profile-lower.jpg, G22-profile-shelf.jpg (art, small)
The shelf pictures are very small card thumbnails with white symbols (waves, leaf, briefcase) stamped over them.
- Where: native/App/Ledger/Features/Cosmetics/CardViews.swift:98-106 (CardThumb); native/App/Ledger/Features/Profile/NicheCell.swift:111-130
- Cause: CardThumb always stamps the card's logo symbol over the painted card, so waves sit on waves. NicheCell gives the wide card only 62% of a tall niche, so the picture is about 80 px of a 128 px cell in the 640 px picture.
- Fix: Draw the logo symbol only when the card has no picture, and let a card fill the width of its niche.
- Test: Unit test: a card with an art source draws no symbol, and the card's width in a niche is at least 85% of the cell.

## 168. G22-profile-shelf.jpg (layout, clear)
After scrolling, the top of Profile is a washed-out grey band with a big white circle lying behind and partly over the share button. It looks like a broken header.
- Where: native/App/Ledger/Features/Friends/PeopleHeader.swift:28-43 (PeoplePage); native/App/Ledger/Design/Components/ProfileFront.swift:13-36
- Cause: The white circle is the stand-in backdrop already in KNOWN 455 and 467. The band is separate: the header has no ground of its own and PeoplePage ignores MBScrolledKey, so scrolled content is cut hard under a see-through header with the backdrop behind it. F09 shows the buttons sliced there too.
- Fix: Read MBScrolledKey in PeoplePage and fade in the page ground behind the header once the page is scrolled, as MBScreen does with its header.
- Test: UI or picture test: scroll Profile, then the header must have an opaque ground and no backdrop detail behind the share button.

## 170. found in the code (more, clear)
Serious: the 'Advisor line' rewards on the paid pass do nothing. The game says 'Your advisor uses it from now on.', but no code ever uses the line.
- Where: native/App/Ledger/Design/RewardThumb.swift:119 and 470; season_1.json tiers 3 and 18 (premium); three more in season_2.json
- Cause: A search of all Swift files in the app and engine finds advisorLine only in labels, art lookup and reward texts. No advisor view or rule reads owned advisor lines or their ids.
- Fix: Let the advisor show the owned lines where he speaks, or change these tiers to a reward that works. Test: owning advisor.patience must make the line available to the advisor.
- Test: 

## 172. found in the code (more, clear)
The free money pack picture is in the old style: grey engraved notes that do not match the five redrawn packs.
- Where: native/App/Ledger/Resources/Content/art/moneypack.free.webp
- Cause: The other five files were replaced on 25 Dec at 13:27. This one still has the older file time, 10:43.
- Fix: Redraw it in the style of the new five.
- Test: 

## 174. found in the code (more, clear)
Other players' cards and artifacts also stand under 'Trophy shelf', with a count of trophies beside them that is not the number of things shown.
- Where: native/App/Ledger/Features/Trophies/ProfileShelf.swift:140-142
- Cause: The heading and the trophy count sit over a grid of cabinet pieces (defIDs), not trophies.
- Fix: Use the same new shelf name as in fault 22 and count the pieces shown. Put the trophy count on its own line.
- Test: 

## 175. found in the code (more, clear)
Large numbers on Profile have no thousands mark ('1500 XP to level 31', '0 / 1500'), while other pages write '1,500'.
- Where: native/App/Ledger/Features/Profile/ProfileBento.swift:13; ProfileSummary.swift:28; also the copy number in native/Engine/Sources/Simulation/Artifacts.swift:132
- Cause: The numbers are put into the text directly instead of through the shared number format.
- Fix: Use the shared number format. Test: 1500 must read '1,500' in these lines.
- Test: 

## 176. found in the code (more, clear)
The tile says 'Logo', but the text on the page behind it says 'icon'.
- Where: native/App/Ledger/Features/Wardrobe/WardrobeBusinessPart.swift:35 and 199
- Cause: Two words for the same thing.
- Fix: Write 'logo' in both places.
- Test: 

## 246. found in the code (more, clear)
On Profile at the largest text the gold figure '2,075' fills its pill to the edges and the comma reaches past the bottom, and the 'Profile' and 'Records' pills are as tight as the Inbox chips.
- Where: native/App/Ledger/Design/Components/MBGoldPill.swift:48 (fixed height 40) and native/App/Ledger/Features/Profile/ProfileHeader.swift:58-72 (ProfilePill); picture Y07-profile-ax5
- Cause: The gold pill has a fixed height of 40 pt while its number grows with the text size. ProfilePill has only a minimum height of 30 pt and no padding above and below its text, the same cause as fault 17.
- Fix: Use minHeight 40 with a few points of vertical padding in MBGoldPill, and add vertical padding to the text of ProfilePill. Test: both, hosted at accessibility5, are taller than the line height of their text by at least 8 pt.
- Test: 

## 259. INSTEAD-G17-loot-box (to G21) (layout, small)
A darker band runs across the very top of the Store, above the hero picture behind the clock, with a hard edge.
- Where: native/App/Ledger/Features/Store/StoreHero.swift:22 and 72-90
- Cause: The hero picture is lifted by a fixed 140 points. The status bar plus the Store header are taller on this phone (about 158 points), so the top 18 points show the plain navy page with a hard line. Unchanged since the pictures.
- Fix: Lift the scenery by the real distance: measure the header height plus the top safe area, or raise bleed to 200, since the picture is clipped at the screen edge anyway.
- Test: StoreHero.bleed is at least the largest top safe area plus the header height (62 + 100), or a picture test that the first row of pixels is not flat navy while the row at 20 points is art.

