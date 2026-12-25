# Invest and exchange, small line charts everywhere, luxury vault, auctions and rental listings

Faults seen on the pictures of batch 34 and confirmed in the newest code on 25 Dec 2026. Files: native/App/Ledger/Design/Charts/MBSparkline.swift, native/Engine/Sources/Simulation/GameEngine.swift, native/Engine/Sources/Investments/Markets.swift, native/Engine/Sources/Businesses/PublicExchange.swift, native/Engine/Sources/Businesses/WealthStatement.swift, native/App/Ledger/Features/Market/MarketTicker.swift, native/App/Ledger/Features/Market/MarketInvest.swift, native/App/Ledger/Features/Market/InvestFunds.swift, native/Engine/Sources/Events/PrivateEquity.swift, native/App/Ledger/Features/Market/MarketParts.swift, native/App/Ledger/Features/Market/MarketExchange.swift, native/App/Ledger/Features/Market/MarketOrderTicket.swift, native/App/Ledger/Features/Luxury/LuxuryVault.swift, native/App/Ledger/Design/Icons/MBGlyph.swift, native/App/Ledger/Core/Online/StoreService.swift, native/App/Ledger/Core/Online/SupabaseAuctions.swift, native/App/Ledger/Features/Auctions/AuctionsApp.swift, native/Engine/Sources/Simulation/BoxMoney.swift, native/App/Ledger/Features/AirStay/AirStayApp.swift, native/App/Ledger/Design/Art/ArtLibrary.swift

## 99. D06-app-stats-tab (layout, small)
In the company rows the small line chart runs into the money column. Its end dot is half cut off right beside '−£1' and '+£923'.
- Where: native/App/Ledger/Features/Stats/StatsPanel.swift:169-170; native/App/Ledger/Design/Charts/MBSparkline.swift:126-133
- Cause: The row gives the line chart 44 points, but MBSparkline has .frame(minWidth: 64), so it spills about 10 points on each side into the money column. The end ring is also drawn flush with the Canvas edge (x: width - 2.6, 5.2 wide, stroke 1.4), so about 0.7 point of it is cut off.
- Fix: Use width 64 in StatsPanel, or let MBSparkline take the width it is given. In MBSparkline, inset the ring by half its stroke (x: width - 5.9), and end the line at the same point.
- Test: App layout test: host MBSparkline in a 44-point frame and expect its measured width to be at most 44. Second check: the ring's stroked bounding box lies inside the Canvas size. Both fail today.

## 109. D09-app-market / D10 (numbers, clear)
The ticker says 'World Index £7.88 +2%' while the chart right below says 'Index fund £7.69 −1.5% this week'. Two index prices moving opposite ways, with nothing saying they are different things.
- Where: native/Engine/Sources/Simulation/GameEngine.swift:342 (Markets.weekly, day 0) and 360 (Markets.fundsWeekly, day 2); native/Engine/Sources/Investments/Markets.swift:136 and 158-161; native/Engine/Sources/Businesses/PublicExchange.swift:71 and 196-219; shown at MarketTicker.swift:22 and MarketInvest.swift:189-193
- Cause: Both follow the same index, but the World Index gets the new week's move on Monday while the Index fund gets the same idxRet only on Wednesday. On Tuesday 2 Feb the World Index had already moved +2% and the fund still showed last week's price and its -1.5%. This is also a money hole: a player who sees the World Index rise can buy the Index fund at the old price for a known gain on Wednesday, for a 0.1% fee.
- Fix: Apply the index move to fundPx.idx in the same step as Markets.weekly on day 0, best by running fundsWeekly right after it, so both prices move together. Pinned-seed tests may need new numbers because the bond fund also draws a random number. In the ticker say 'today' beside the World Index change, since the fund shows a week.
- Test: Engine test: play day by day for several weeks and after every day compare the change of fundPx.idx with the change of rest['idx'] since the start; the ratio must stay within the fund's 0.02% weekly cost. Today it breaks every Monday and Tuesday.

## 237. X05-market-ax1 (words, small)
The ticker says "World Index £7.88 +2%" while the chart directly below says "Index fund £7.69 −1.5% this week". A child cannot tell whether these are the same fund.
- Where: native/App/Ledger/Features/Market/MarketTicker.swift:22-28
- Cause: The World Index badge is a change over one trading day (ExchangeState.swift:25, close against previousClose), but its label has no period. Every other fixed item in the ticker says 'week' and the fund below says 'this week', so +2% and -1.5% look like a contradiction. They are two things: the exchange index and a fund that follows it weekly minus a small fee.
- Fix: Label the two exchange items with their period, 'World Index, today' and the company name with ', today', to match the ', week' labels on lines 31 and 36.
- Test: InvestStyleTests: with the exchange open, every label from MarketTickerSummary.make that carries a change ends with ', today' or ', week'.

## 110. D09-app-market / D10 (words, clear)
Two buy buttons on one screen ('Buy your first investment' and a big 'Buy' that does not say what it buys). 'Commit', 'Buyout · Below median' and 'Growth · Top quartile' are not words a ten-year-old knows.
- Where: native/App/Ledger/Features/Market/MarketInvest.swift:94, 145, 202 and 215-237; native/App/Ledger/Features/Market/InvestFunds.swift:31; native/Engine/Sources/Events/PrivateEquity.swift:10-13 and 37
- Cause: With no holdings the page shows both 'Buy your first investment' and the fixed 'Buy' bar, which does not say what it buys. Fund rows use trade words ('Buyout · Below median', 'Commit') although each style already has a plain sentence (blurb) that is not used here.
- Fix: While the player owns nothing, show only 'Buy your first investment' as the main button and leave out the bar. The bar returns with Buy and Sell once something is held. Use the blurb as the fund's subtitle, name the button 'Invest', and put the track record in plain words ('Past results: better than most').
- Test: App test: InvestSummary for an empty portfolio gives one buy action, and FundOfferLine.subtitle contains no 'quartile' or 'median'. Both fail today.

## 111. D11-app-market-exchange (words, clear)
Two different listings carry the same code: 'WRLD World Bank' and 'WRLD World Index'. 'World Bank' is also the name of a real organisation.
- Where: native/App/Ledger/Features/Market/MarketParts.swift:6-14 (MarketCode.of); native/Engine/Sources/Businesses/PublicExchange.swift:80; native/Engine/Sources/Businesses/WealthStatement.swift:50
- Cause: The code is the first letter plus the next consonants, cut at four letters, so every name that starts with 'World' becomes WRLD. 'World Bank' is also the name of a real organisation.
- Fix: For names of several words take letters from each word (World Index: WIDX), and make codes unique within the list. Rename 'World Bank' to a made-up bank in both engine places; books already saved keep the old name, so rename the instrument with id srv:wb when a game is loaded.
- Test: App test: MarketCode.of gives a different code for every name in e.exchangeMarket. Today two rows give WRLD.

## 112. D11-app-market-exchange (art, small)
The falling Crude oil (−1.87%) and Salmon (−1.15%) lines are drawn green beside red badges, and each line's end ring is clipped.
- Where: native/App/Ledger/Features/Market/MarketExchange.swift:465; native/App/Ledger/Design/Charts/MBSparkline.swift:110 and 126
- Cause: MBSparkline colours only the end ring by the tone; the line keeps the app's accent, green in Invest, unless tinted: true is passed, and this row does not pass it. The ring is drawn flush with the Canvas edge and its outline is cut. Small.
- Fix: Pass tinted: true in the exchange row, and inset the ring in MBSparkline as in fault 3.
- Test: App picture test: the exchange row for a falling share draws its line in the loss colour. It is the accent colour today.

## 113. D11-app-market-exchange (words, small)
Under the 'Shares' tab the list is headed '7 listed' and includes Crude oil and Salmon, which are goods and not shares.
- Where: native/App/Ledger/Features/Market/MarketExchange.swift:175-180 and 197; native/App/Ledger/Features/Market/MarketParts.swift:60
- Cause: The exchange list holds the bank, the index and every CommodityMarket.listed good (kind 'com'), but the tab is called 'Shares' and the rest of the list 'Other shares'. Crude oil and Salmon are goods. Small.
- Fix: Keep all rows but group them by the kind the engine already gives: a 'Shares' section and a 'Raw materials' section. Head the page 'N listed' under a tab named 'Exchange list', or count the two groups separately.
- Test: App test: no row with kind 'com' appears in a section titled with the word 'shares'. It fails today.

## 125. found in the code (more, clear)
The first price chart in Invest (owning nothing) cannot be read by finger, while the portfolio chart can. No price in it can be found at all except the latest.
- Where: native/App/Ledger/Features/Market/MarketInvest.swift:196-198 against 181-184 (PriceChart)
- Cause: firstStep uses MarketCandles directly, without a selection or point texts.
- Fix: Use the shared PriceChart with a range and selection, and show the picked day's price in the headline, as the portfolio does.
- Test: 

## 126. found in the code (more, clear)
The Exchange and Phone line charts have the same clipped end ring, and three market lists give the chart less room than its 64-point minimum (52 points), so it spills over its neighbours.
- Where: native/App/Ledger/Design/Charts/MBSparkline.swift:126 and 133; native/App/Ledger/Features/Phone/PhoneHome.swift:297-299 (ring only); native/App/Ledger/Features/Market/MarketExchange.swift:465, native/App/Ledger/Features/Market/MarketParts.swift:34 and 446-447, native/App/Ledger/Features/Market/MarketOrderTicket.swift:443
- Cause: The ring is drawn at the Canvas edge, and the view's minWidth of 64 overrides narrower frames.
- Fix: Fix it once in MBSparkline: inset the ring and drop the fixed minimum width.
- Test: 

## 200. INSTEAD-Z209-empty-exchange (missing, clear)
'Funds open this year' is followed by no funds at all, only a sentence that new ones open every year and a Fund manager row.
- Where: native/App/Ledger/Features/Market/InvestFunds.swift:17-24
- Cause: Small. The heading 'Funds open this year' stays when summary.offers is empty, so it stands above nothing.
- Fix: When there are no offers change the heading to 'No funds open right now' and say when the next ones open.
- Test: With no offers the section title is not 'Funds open this year'.

## 273. INSTEAD-Z209-empty-exchange / Z208-empty-portfolio (missing, clear)
The heading 'Funds open this year' and 'A new set of private equity funds opens every calendar year.' are followed by no funds and no line saying there are none.
- Where: native/App/Ledger/Features/Market/InvestFunds.swift:17-24
- Cause: When there are no offers the section is headed 'Funds open this year' and says only that new funds open every year. It never says that none are open now.
- Fix: Begin the line with 'No funds are open right now.' and keep the rest.
- Test: With an empty offers list the section's text contains 'No funds are open right now'.

## 201. INSTEAD-Z209-empty-exchange (words, small)
A large 'Index fund £7.38' sits directly above 'You own nothing yet', so it reads as money the player holds rather than a price.
- Where: native/App/Ledger/Features/Market/MarketInvest.swift:189-206 (firstStep)
- Cause: Small. The first suggestion prints the fund's name and price in the large style used for money the player holds, with no word that it is a price.
- Fix: Label it 'Index fund, one share costs' above the figure and put 'You own nothing yet' first.
- Test: The first-step card's label contains 'costs' or 'price'.

## 236. Y05-market-ax5 (layout, clear)
The chart dates "Oct 2026" and "Feb 2027" are sliced in half by the pinned area of the green "Buy" button.
- Where: native/App/Ledger/Features/Market/MarketInvest.swift:236 (bar pinned at line 145)
- Cause: The Buy bar has a flat opaque background with a hard top edge, so letters are sliced where the page meets it. The page scrolls, so the dates can be reached; this is a small fault. The position page in the same file already fades its bar (line 372).
- Fix: Use the same LinearGradient as line 372 and let it start a little above the button (about 24 pt) so text fades out before it reaches the button.
- Test: InvestStyleTests: a source check that trade(_:) draws a fading background and not a plain palette.ground, in the style of HomeInboxFaultTests.

## 114. D14-app-luxury-vault (art, clear)
The empty vault shows a crosshair in a rectangle, which looks like a missing picture or a camera target, not a vault or a collection.
- Where: native/App/Ledger/Features/Luxury/LuxuryVault.swift:67; native/App/Ledger/Design/Icons/MBGlyph.swift:61
- Cause: The glyph emptyVault is a rectangle with a circle and four short ticks pointing inwards, which is the drawing of a crosshair. It has no door, hinge or handle, and it stands alone where the owner wants a real picture.
- Fix: Show a real picture already in the luxury art, for example an item from the showroom behind the same words and button, as the filled vault does. At the least, redraw the glyph as a safe door with a handle.
- Test: App test: LuxuryVaultSummary with no pieces gives a picture source that loads. Today the empty state has only the glyph.

## 129. S06-S11-auctions-offline (words, serious)
The offline state shows the normal empty page, 'No auctions are running right now. Check back soon.', with no word about the connection and no Try again. It is identical to E02.
- Where: native/App/Ledger/Core/Online/SupabaseAuctions.swift:173-178 (refresh); native/App/Ledger/Features/Auctions/AuctionsApp.swift:374-377 (LiveAuctionsList)
- Cause: refresh swallows every failure with try? and, with nothing remembered, returns an empty AuctionsSnapshot. The page only checks list.isEmpty and never looks at online.offline or a failure, so 'could not load' and 'none running' look the same.
- Fix: Add a couldNotLoad flag to AuctionsSnapshot (Core/Online/StoreService.swift:88), set when the call fails and nothing is remembered. When it is set and the list is empty, show MBEmptyState.error(title: "The auctions could not load. Check your connection.", retry: refreshAuctions). The same pattern already exists in RankingsBoards.swift:136-137 and PlayerNewsSection.swift:53. Do the same on the Mine tab.
- Test: SupabaseAuctionsTests: refresh with a failing service and no remembered snapshot must report couldNotLoad = true. A second test: an empty list with that flag gives the error text and a retry, not 'No auctions are running right now'.

## 148. found in the code (more, clear)
Choosing a rarity with no auctions says 'No auctions are running right now' although others are running.
- Where: native/App/Ledger/Features/Auctions/AuctionsApp.swift:360-377 (LiveAuctionsList)
- Cause: The empty text looks at the filtered list, not at summary.live.
- Fix: When summary.live is not empty, say 'No rare auctions right now' with the chosen rarity and a 'Show all' button that clears the filter.
- Test: 

## 274. Z207-empty-auctions (numbers, clear)
'Cash £2,721' here, but the bank (INSTEAD-Z201) shows 'Your balance £2,722' in the same game.
- Where: native/Engine/Sources/Simulation/BoxMoney.swift:67, native/App/Ledger/Features/Auctions/AuctionsApp.swift:113, native/App/Ledger/Features/Bank/BankAccountView.swift:142
- Cause: The auction purse rounds the money down to whole units (2,721.6 becomes 2,721), the bank rounds to the nearest (2,722).
- Fix: Keep auctionCash rounded down for bidding limits, but show the pill from the real cash minus what is held, so it is rounded like the bank.
- Test: With cash of 2,721.6 home units and nothing held, the auction pill text equals the bank balance text.

## 198. INSTEAD-Z203-empty-rentals (words, small)
A listing is offered with 'Only a company that needs a shop / retail unit in London can rent this', wordy and puzzling for a player whose only company is a café.
- Where: native/App/Ledger/Features/AirStay/AirStayApp.swift:89, 243, 311 (needsCompany)
- Cause: Small. The note names the internal premises type ('a shop / retail unit') in one long conditional sentence.
- Fix: Two short sentences: 'This is a shop. None of your companies needs a shop.'
- Test: The note contains no '/' and is at most 60 characters for every premises type.

## 271. INSTEAD-Z203-empty-rentals (art, clear)
Two different listings use the identical shop photo, one above the other.
- Where: native/App/Ledger/Features/AirStay/AirStayApp.swift:27-43, native/App/Ledger/Design/Art/ArtLibrary.swift:71-80
- Cause: The picture is a hash of the listing's id over a small pool: there are only 1 to 3 pictures per kind and size, so two neighbours often get the same one. The recent AirStay changes did not touch this. KNOWN 285 notes the look-alike listings but not this cause.
- Fix: When building the explore list, step to the next picture of the pool if the card before it has the same one, and store that choice by listing id so the listing page shows the same picture. More shop pictures per size would help further.
- Test: In a directory of shops of one size, no two neighbouring cards have the same photo source, and the listing page uses its card's photo.

