# Home cards and Today, the weather number shared with News, Goals and Battle Pass with one name and one step word, light backdrop band, shared rows and segments (the owner chooses the pass name)

Faults seen on the pictures of batch 34 and confirmed in the newest code on 25 Dec 2026. Files: native/App/Ledger/Features/Home/HomeCards.swift, native/App/Ledger/Features/Home/HomeToday.swift, native/App/Ledger/Features/Home/HomeSummary.swift, native/App/Ledger/Features/Home/HomeFirstSteps.swift, native/App/LedgerTests/HomeInboxFaultTests.swift, native/App/Ledger/Features/News/NewsWeather.swift, native/Engine/Sources/Businesses/WeatherEvents.swift, native/App/Ledger/Design/Look/WorthCard.swift, native/App/Ledger/Design/Look/PlayerLook.swift, native/App/Ledger/Features/Goals/GoalsRows.swift, native/App/Ledger/Features/Goals/MissionsPage.swift, native/App/Ledger/Features/Goals/GoalsPassStrip.swift, native/App/Ledger/Features/Goals/GoalsApp.swift, native/App/Ledger/Features/Store/StorePassShelf.swift, native/App/Ledger/Features/Store/StoreSummary.swift, native/App/Ledger/Features/Store/StoreFreeGold.swift, native/App/Ledger/Features/Season/BattlePassPage.swift, native/App/Ledger/Features/Season/SeasonClaimSheet.swift, native/Engine/Sources/Simulation/AwayNotices.swift, native/App/Ledger/Core/PushAlerts.swift, native/App/Ledger/Resources/Content/art/advisor.advisor.patience.jpg, native/App/Ledger/Design/Components/MBSegmented.swift, native/App/Ledger/Design/Components/MBRow.swift, native/App/Ledger/Design/Gallery/MBGallery.swift

## 5. B01-home-two-companies (words, clear)
'Profit, last 7 days +£922' and just below it '11 weeks ago, best +£922'. The same figure is called both now and the best of 11 weeks ago, which reads as wrong.
- Where: native/App/Ledger/Features/Home/HomeCards.swift:247 (span at 208-212)
- Cause: The text joins the start of the chart and the best value with a comma: span + ", best " + amount. It reads as if the best was 11 weeks ago. When the best is the newest week, the same +922 appears above and below. The newest code changes the span for the 7-day view to days but keeps the same sentence.
- Fix: Two separate facts: 'Chart starts 11 weeks ago' under the chart, and 'Best week +922' (best day, month or year for the other ranges). Say 'Your best week yet' when the newest value is the best.
- Test: Move the words into a static function and test that no range gives text containing 'ago, best', and that newest = best gives the 'best yet' words. Fails today.

## 232. N02-home-ax / X01-home-ax1 (words, clear)
"Profit, last 7 days +£922" sits above "11 weeks ago, best +£922". The line reads as if this week's figure and a best from 11 weeks ago are the same thing, with no word for what "best" means.
- Where: native/App/Ledger/Features/Home/HomeCards.swift:247 (span on 209-212)
- Cause: The line glues two unrelated things together: the label of the chart's left end ('6 days ago' or '11 weeks ago') and the highest point of the chart ('best +£922'). It reads as if the best was that long ago.
- Fix: Say them apart: 'Best day +£922' (or 'Best week', 'Best month', 'Best year' to fit the points of the chosen range) as the text, and keep the start label on its own under the left end of the chart, for example 'From 6 days ago'.
- Test: HomeSummaryTests: a static words function for the week range returns 'Best day +£922' and never a text that contains both 'ago' and 'best'.

## 6. B02-home-down-1 (words, clear)
'On the way' reads '17 bread for Albionstone Partners, 1 cheese for Albionstone Partners, 10 flour for Albionstone Partners and 7 more'. There are no units (loaves, bags) and the company name repeats three times.
- Where: native/App/Ledger/Features/Home/HomeToday.swift:131 (units) and 123 (the count)
- Cause: The repeated company name is fixed: deliveryText now groups goods per company. The units are still missing: line 131 writes the number and the name only, although SupplierGoodRow.unitName exists (cheese and flour are in kg, bread in pieces). 'and 7 more' also follows the company name, so it does not say more of what.
- Fix: Write the unit from the row: '10 kg flour', '1 kg cheese', '17 bread' (no unit word for pieces). End with 'and 7 more goods'.
- Test: A café with flour on the way gives detail text with '10 kg flour', and a hidden count ends in 'more goods'. Fails today.

## 248. found in the code (more, clear)
'On the way' lists goods without any unit: '17 bread, 1 cheese and 10 flour'.
- Where: native/App/Ledger/Features/Home/HomeToday.swift:130-131
- Cause: The text is the number plus the lower-case name of the good; no unit is read.
- Fix: Add the good's unit where it has one, for example '10 kg flour', from the same source as the supplier pages. Small. Test: a delivery of a good measured in kilograms contains its unit in deliveryText.
- Test: 

## 15. found in the code (more, clear)
Home calls one day both 'today' and 'yesterday'. The company cards say '+119 today' and '-27 today', while the Today section of the newest code says 'Yesterday you made 92' for the same day.
- Where: native/App/Ledger/Features/Home/HomeToday.swift:103-105 against HomeCards.swift (HomeCompanyTile, 'today') and HomeSummary.swift about line 352
- Cause: GameEngine.nextDay (GameEngine.swift:221-268) first moves the date on and then trades that new day. The last entry of recentDayProfits is stored with the date in the header (DayReport.swift:115-117), and companyDayProfits(...).last is the same day. So it is today's result, not yesterday's. HomeInboxFaultTests.swift:82-84 currently locks in the wrong word.
- Fix: 'Today you made', 'Today you lost' and 'Today you broke even', and change the three test lines. The test that fails today: after one nextDay, the trading line and the cards use the same day word and the cards' figures add up to the line.
- Test: 

## 245. found in the code (more, clear)
The same day is called 'yesterday' in one place and 'today' in another. The Home card headed 'Today' says 'Yesterday you made £X', while the company tiles on the same page show the same day's profit as 'today' and the company page as 'Today, estimated'.
- Where: native/App/Ledger/Features/Home/HomeToday.swift:75-88 and 103-106; HomeCards.swift:344 with HomeSummary.swift:352; Company/CompanyDashboard.swift:417
- Cause: Both read the last entry of the same daily list: recentDayProfits.last and companyDayProfits(companyID:).last. The engine stores that entry under the current day (native/Engine/Sources/Simulation/DayReport.swift:106-124 and DayAccrual.swift close), so the group's 'yesterday' is the sum of the companies' 'today'.
- Fix: Choose one word for the last closed day everywhere. The smallest change is 'Today you made £X', 'Today you lost £X' and 'Today you broke even' in tradingTitle, with the assertion in HomeInboxFaultTests.swift:82-84 changed to match. Test: with two companies, the amount in the trading line equals the sum of the tiles' 'today' and both texts use the same day word.
- Test: 

## 132. F05-app-news-weather (words, clear)
Albionstone Partners reads 'Customers +8% from the weather · visitors -10%' beside a green '+8%'. A child cannot tell customers from visitors or whether the weather helps or hurts. Same on M14-news-weather.
- Where: native/App/Ledger/Features/News/NewsWeather.swift:96 (customers: line?.weather), 101-110 (effects) and the MBPill at about 173; native/Engine/Sources/Businesses/WeatherEvents.swift:61-68; native/Engine/Sources/Businesses/Demand.swift:140
- Cause: The engine multiplies both factors onto the same customers (r.customers *= wx * tf). 'Visitors -10%' therefore means 10% fewer customers because few tourists come, not a second group. The net is 1.08 x 0.90 = 0.97, about 3% fewer customers, yet the pill shows a green +8%.
- Fix: Show weather x tourists in the pill, and write the reasons plainly: 'Rain brings 8% more, but 10% fewer tourists come now.' Never use 'visitors' beside 'customers'.
- Test: WeatherSummary test: a company with weather 1.08 and tourists 0.90 shows a pill of -3%, and the text does not contain 'visitors'.

## 149. found in the code (more, clear)
Home's weather line has the same wrong net number as fault 5: 'customers +8% from the weather' while fewer tourists make the week lower than usual.
- Where: native/App/Ledger/Features/Home/HomeToday.swift:149-150
- Cause: It uses only line.weather and leaves out line.tourists, which the engine multiplies onto the same customers (Demand.swift:140). The line is also coloured as good news.
- Fix: Use weather x tourists for the number and the tone, from one shared helper with the News weather page.
- Test: 

## 230. Y02-lower-ax5 (layout, serious)
Company cards on Home break words in the middle: "+£119 toda / y" and "Albionst / e Partne". The second card also runs off the right edge ("tod", "in th", "last 7 da").
- Where: native/App/Ledger/Features/Home/HomeCards.swift:286 and 337-355 (HomeCompanyTile.width and words)
- Cause: At the largest text sizes the tile is fixed at 248 pt, which leaves 228 pt of room after the 10 pt padding on each side. In the game font 'Albionstone' measures about 237 pt and '+£119' beside 'today' about 215 to 235 pt, and mbText removes the outer lineLimit(1) and minimumScaleFactor at accessibility sizes, so words split in the middle. The second card running off the right edge is only the normal sideways scroller.
- Fix: At accessibility sizes make the tile as wide as the page (page width minus the two 16 pt margins) and put the figure above the word 'today' or 'last 7 days' in a VStack instead of the HStack on lines 341-345.
- Test: LargeTextLayoutTests: with accessibility5, the longest word of a long company name, and the figure and the word 'today', each fit the inner width returned by a static HomeCompanyTile.width(type:page:). It fails today: 237 pt against 228 pt.

## 235. Y01-home-ax5 (layout, small)
The net worth card text breaks into short pieces: "£6,102 less / than 30 / days ago". The card fills about 40% of the screen and pushes the profit chart under the bottom bar.
- Where: native/App/Ledger/Design/Look/WorthCard.swift:53-62
- Cause: The change line shares its row with the last four card digits, also at accessibility sizes. The digits take about 166 pt, which leaves about 198 pt, while 'Down £6,102' alone needs about 217 pt. The new wording 'Down £6,102 in 30 days' (HomeSummary.swift:362-365) therefore still breaks into about three short lines, and the file has not changed since batch 34. The look of the card itself waits for the new Home design.
- Fix: At accessibility sizes put the digits on their own line under the change line (VStack in place of the HStack), so the sentence gets the full 376 pt and takes two lines.
- Test: LargeTextLayoutTests: at accessibility5 the longest unbroken part 'Down £6,102' fits the width that WorthCard gives the change line, through a static width function. It fails today: 217 pt against 198 pt.

## 8. B03-home-down-2 (layout, clear)
'First steps' card (also B04, B05): a lone green tick floats in the middle of the left half and the reward text is pushed to the right half, so the row looks broken.
- Where: native/App/Ledger/Features/Home/HomeFirstSteps.swift:114
- Cause: In peek(_:) GoalLeadWell has no frame. It is a ZStack with a RoundedRectangle, which takes all the width it gets, so it fills half the row and centres the tick in it. GoalRowFrame gives the same view a 30 x 30 pt frame.
- Fix: Add .frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot) to GoalLeadWell at line 114.
- Test: Host the folded First steps card at 402 pt wide and check that the row's title starts within 80 pt of the card's left edge. Fails today.

## 9. B03-home-down-2 (words, small)
The 'First steps' reward shows '+30 XP' and '+1' with a tiny coin icon and no word for what the 1 is.
- Where: native/App/Ledger/Features/Home/HomeFirstSteps.swift:66, 119, 165 and native/App/Ledger/Features/Goals/GoalsRows.swift:185
- Cause: Small. The gold chip writes only '+1' beside a 22 pt coin, while the XP chip beside it writes '+30 XP'. Other places write 'gold' (LevelLadder.swift:126, MBMoment.swift:241).
- Fix: "+\(gold) gold" in these four places.
- Test: The reward words of a first step with gold contain 'gold'. Fails today.

## 10. B06-home-goals (art, small)
The 'Level 30 Magnate' card has a large empty grey ring with nothing inside it.
- Where: native/App/Ledger/Features/Goals/MissionsPage.swift:40
- Cause: Small. The ring is the progress to the next level (0 of 1,500 XP), so an empty ring is the right value. But no centre text is passed, so every player sees a large blank grey ring after each new level.
- Fix: Pass centre: "\(info.level)" to MBRingGauge; the component already draws a centre figure at 64 pt.
- Test: The level card at 0 XP shows the level number in the ring. Fails today.

## 12. K02-game-over-restarted (layout, small)
On the light backdrop a dark smoky band runs across the page just above the bottom bar and looks like a smudge.
- Where: native/App/Ledger/Features/Home/HomeView.swift:54 with native/App/Ledger/Design/Components/MBTabHost.swift:96-112 and MBTabBar.swift fade(_:)
- Cause: Behind the bottom bar Home redraws the dark page backdrop over its light panel, because it never says which colour the panel has (MBBarBackingKey). The bar's own fade then covers it with the light floor colour further down. A dark band is left between them: 138,123,94 on a 230,208,161 panel. The newest code only makes the fade start sharper, so the band is still there (read in the code, not rendered). The same happens on Group (GroupHome.swift:73) and LookPage.swift:33.
- Fix: Set .preference(key: MBBarBackingKey.self, value: look.ground) on Home, Group and LookPage when the panel is shown, as BankParts.swift:41 does.
- Test: Render Home with a light backdrop and a bar top, and compare the pixels 10 pt under the bar top at the page edge with the panel colour. They differ by about 90 levels today.

## 20. found in the code (more, clear)
The dark band behind the bottom bar (fault 27) also comes on Group and on every page built with LookPage when the player wears a light backdrop.
- Where: native/App/Ledger/Features/Group/GroupHome.swift:73 and native/App/Ledger/Design/Look/LookPage.swift:33
- Cause: Same code as Home: a LookPanel over LookBackdrop, without MBBarBackingKey. Shown by reading the code; I have no picture of these pages with a light backdrop.
- Fix: Put the preference with look.ground in LookPanel itself, so that all three pages get it at once.
- Test: 

## 7. B02-home-down-1 (words, clear)
One thing has different names. Home says 'Season 1, step 0 of 50' and 'Step 1: Pennant polo', while Goals (B06) says 'Battle Pass', 'Tier 0 of 50' and 'Next: Pennant polo'.
- Where: native/App/Ledger/Features/Home/HomeToday.swift:412 against native/App/Ledger/Features/Goals/GoalsPassStrip.swift:24, 56 and native/App/Ledger/Features/Store/StorePassShelf.swift:61, 144
- Cause: Each page writes its own words for one thing: 'Season 1, step 0 of 50' on Home, 'Battle Pass, Tier 0 of 50' in Goals, 'Step' again in the Store, 'Season Pass' in the terms and the plans. The newest code changed only the second Home line, to 'Next reward: ...'.
- Fix: One place for the pass name and the step word, used by Home, Goals, Store, plans and terms. The owner calls the page Battle Pass (D104), but the App Store product is named Season Pass, so he should choose the one name.
- Test: The words made for the same pass on Home, Goals and Store share one name and one step word. Fails today.

## 157. G12-store-5.jpg vs G13-app-goals.jpg, G14-app-season.jpg, G15-season-collection.jpg (words, clear)
One thing has two sets of words. The Store says "Season 1 Pass" with "Step 1" to "Step 50". Goals says "Battle Pass", "Tier 0 of 50" and "tier 1".
- Where: Store: StoreSummary.swift:72 and 78, StorePassShelf.swift:61, 74, 144, StoreFreeGold.swift:13, HomeToday.swift:412. Goals: GoalsApp.swift:19, GoalsPassStrip.swift:24 and 56, BattlePassPage.swift:84, 98, 104, 172, SeasonClaimSheet.swift:12-13. Engine: AwayNotices.swift:158, PushAlerts.swift:83
- Cause: The same pass is written as 'Season 1 Pass' with 'Step' in the Store and on Home, and as 'Battle Pass' with 'Tier' in Goals and notices. The paid product decided in D111 is 'Season Pass + 10 tiers'.
- Fix: Use one unit, 'tier', everywhere, and one name everywhere. The owner used 'Battle Pass' for the page (D104) and 'Season Pass' for the product (D111), so the coordinator should confirm which name wins.
- Test: Words test over the Store, Home, Goals and notice strings: no 'Step n' for the pass, and only the chosen pass name.

## 158. G12-store-5.jpg vs G14-app-season.jpg (words, clear)
The Store shows Step 1 as a green jumper outfit. Goals says the next reward, at Tier 1, is "Pennant polo", a blue polo. Neither page says whether this is a free or a paid track.
- Where: native/App/Ledger/Features/Store/StorePassShelf.swift:45, 122 and 144; native/App/Ledger/Features/Season/BattlePassPage.swift:131-138 and 172
- Cause: Tier 1 has two rewards in season_1.json: premium 'Moss knit' and free 'Pennant polo'. The Store picks the premium one first and labels it only 'Step 1'. Goals picks the free one for a player without premium and never says it is free.
- Fix: Label the track on both pages: 'Premium' or 'Free' on the Store tiles and the grand prize, and 'Free' on the next reward in Goals.
- Test: Unit test: for tier 1 without premium, the Store label must contain 'Premium' and the Goals label must contain 'Free'.

## 160. G12-store-5.jpg (also G16-store-9.jpg) (art, clear)
Season pass Step 3 is a photo of an old man on a white square, in a different style from the other rewards (the player's own figure and a crate). Nothing says what the reward is.
- Where: native/App/Ledger/Features/Store/StorePassShelf.swift:138-147 (stepTile); season_1.json reward advisor.patience (tier 3, premium); art/advisor.advisor.patience.jpg
- Cause: The premium reward at tier 3 is the advisor line 'Advisor: patience pays'. Its picture is a portrait photo on a pale wall, and the tile prints only 'Step 3' with no reward name, so nobody can tell what it is.
- Fix: Print the reward title under each tile, and show the portrait cut out like the other rewards. The reward itself also does nothing: see 'more'.
- Test: Unit test: every tile in the Store's next rewards must show the reward's title.

## 244. Y11-states-ax5 (layout, small)
Developer page, but a component is drawn wrongly: in the stacked choice "Seen / First time" the selected highlight is shorter than the text, and "Seen" spills out of it.
- Where: native/App/Ledger/Design/Components/MBSegmented.swift:31 and 96-97
- Cause: For the range style the highlight is always drawn 8 pt lower and 8 pt shorter at the bottom than the segment. That suits the 44 pt row of normal text, but in the stacked version the text fills the segment, so the highlight is 16 pt shorter than the segment and the word spills out. Players meet this component too: feedback, the order ticket, franchise terms, the open-a-store flow and item prices.
- Fix: Use an inset of 0 when the control is stacked at accessibility sizes, and give the stacked segment a few points of padding above and below its text.
- Test: LargeTextLayoutTests: a static thumb height for the range style at accessibility5 is at least the line height of the segment text. It fails today.

## 275. Q08-components-people (art, small)
The 'Team member · Hired' row has a blank near-black circle where the face should be, and the circle sticks out past the left margin of everything else.
- Where: native/App/Ledger/Design/Gallery/MBGallery.swift:271-273, native/App/Ledger/Design/Art/MBArt.swift:64-65, native/App/Ledger/Design/Components/MBRow.swift:64-66 and 116
- Cause: Two component faults. MBArt has no picture for .avatarHead (it returns nil), so the circle is empty. MBRow gives every leading picture a slot of 30 points, so a 44 or 48 point picture sticks out 7 to 9 points on both sides. The second is on a player page too: PlayerGroupPage.swift:142 uses a 48 point portrait.
- Fix: Let the leading slot grow: frame(minWidth: slot, minHeight: slot) so larger pictures keep the margin. Draw the avatar for .avatarHead, or show a real face in the gallery.
- Test: A row with a 48 point leading view has its picture's left edge at the row's left edge; MBArt.source(.avatarHead) is not nil or is never used in a view.

## 281. found in the code (more, clear)
Portraits in player group member rows (48 points) stick out of their 30 point slot by 9 points on both sides, over the page margin on the left and nearly touching the name on the right.
- Where: native/App/Ledger/Features/PlayerGroups/PlayerGroupPage.swift:142, native/App/Ledger/Design/Components/MBRow.swift:64-66
- Cause: MBRow forces a fixed 30 point frame round any leading picture. Found in code, not seen in a picture.
- Fix: The same change of MBRow as in fault 49.
- Test: 

