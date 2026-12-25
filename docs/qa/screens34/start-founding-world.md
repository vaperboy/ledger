# Guide tips, first setup, founding a company, company names per trade, and the World pages (countries, president, election)

Faults seen on the pictures of batch 34 and confirmed in the newest code on 25 Dec 2026. Files: native/App/Ledger/Design/Components/MBSpotlight.swift, native/App/Ledger/Core/Coach/CoachDirector.swift, native/App/Ledger/Core/Coach/CoachScript.swift, native/App/Ledger/Features/Founding/FoundCompanySteps.swift, native/App/Ledger/Features/Founding/FoundCompanySummary.swift, native/App/Ledger/Features/Founding/SalesChannelPicker.swift, native/Engine/Sources/Businesses/SalesWays.swift, native/App/Ledger/Features/Start/FounderSetupScreen.swift, native/App/Ledger/Design/Components/MBFounderCard.swift, native/App/Ledger/Features/Founding/TradeChoiceCard.swift, native/Engine/Sources/Businesses/CompanySetup.swift, native/Engine/Sources/Countries/Resources/countries.json, native/App/Ledger/Features/World/WorldCountries.swift, native/App/Ledger/Features/World/PresidentScreen.swift, native/App/Ledger/Features/World/WorldKit.swift, native/App/Ledger/Features/World/CivicModels.swift

## 0. A10-founding-2-trade-chosen (layout, clear)
The tip 'Tap Open my own to choose this one.' sits on top of the page header: the back button and title are hidden, and only a sliver of a letter shows at the left.
- Where: native/App/Ledger/Design/Components/MBSpotlight.swift:45-46 and native/App/Ledger/Core/Coach/CoachDirector.swift:167-186 (CoachPlacement.fit); text in CoachScript.swift:65
- Cause: When the lit button is in the bottom bar, fit() returns 'not at bottom' and MBSpotlight pins the bubble to the very top of the screen. There it covers the header with the title and 'Step 1 of 5'. The reader is wrong about the back button: on this step Back is in the bottom bar and is visible.
- Fix: When the bubble goes above the lit place, put its lower edge one gap above the hole instead of at the top of the screen (and the mirror case when it goes below).
- Test: CoachDirectorTests: with a hole at y 870-915 on a 956 pt page and a 45 pt bubble, the bubble frame ends just above the hole and does not reach the header (y below 110). Fails today.

## 1. A10-founding-2-trade-chosen (art, clear)
The picture for 'Cleaning company' is a bedroom with a bed, a desk and a laptop. Nothing shows cleaning.
- Where: native/App/Ledger/Features/Founding/FoundCompanySteps.swift:78
- Cause: The trade step draws only the picture of the premises. The cleaning company starts from home, so the only picture is a bedroom. The trade list draws the same band but adds the trade's own picture (TradeChoiceCard.swift:36-41); this page leaves it out.
- Fix: Overlay the same CompanyCrest(art: .file("trade.\(choice.id)")) on the band at line 78, as TradeChoiceCard does. trade.cleaning.webp exists.
- Test: The trade step contains the trade's own picture for each trade (identifier or art name trade.<id>). Fails today for every trade.

## 2. A11-founding-3-setup (words, clear)
Words that do not fit a cleaning company: 'Companies and players order in bulk at better prices... late deliveries cost your name.' A cleaning firm does not take bulk orders or make deliveries.
- Where: native/App/Ledger/Features/Founding/SalesChannelPicker.swift:7-15
- Cause: pitch(_:) has one fixed text for every trade, but SalesChannel.options offers business customers to service trades too (cleaning, security, staffing, webdev, plumber and others; native/Engine/Sources/Businesses/SalesWays.swift:160-168). 'Order in bulk' and 'late deliveries' do not fit those.
- Fix: Give pitch the trade. For service trades say: 'Companies hire you for weeks at a time and pay better prices. Jobs are rarer. Each contract comes to your Inbox; late work hurts your name.' Keep today's text for trades that sell goods, and keep the list of service trades beside businessSuppliers in SalesWays.swift.
- Test: For cleaning, security, staffing, plumber, electrician, webdev and mktg the business pitch contains neither 'bulk' nor 'deliveries'. Fails today.

## 3. A07-setup-2-country (words, small)
'Start' is greyed out, no country card looks chosen, and no words say to tap one. The United States card says 'Your region' where every other card says 'Prices in ...'.
- Where: native/App/Ledger/Features/Start/FounderSetupScreen.swift:258 and the coach line in Core/Coach/CoachScript.swift:34
- Cause: Small. The home-region card swaps its currency text for 'Your region', so that card alone hides which money it uses. The only words that tell the player to tap ('Tap your country, then tap Start.') are marked patient and appear only after 8 idle seconds, while Start is grey.
- Fix: Show both facts: 'Your region, prices in USD'. Put the line 'Tap your country' above the grid while no country is chosen.
- Test: Every country card's caption contains its currency code, also when the code equals the device region. Fails today for the device region.

## 4. A03-setup-0-face (layout, small)
The founder card at the top shows three empty dashed boxes (two on A06 and A07) that look like unfinished placeholders.
- Where: native/App/Ledger/Features/Start/FounderSetupScreen.swift:94 and native/App/Ledger/Design/Components/MBFounderCard.swift:102
- Cause: Small. The name and country boxes fill in as the player goes on, which is by design. The third box is the trade: setup always passes tradeLine "", so this dashed box can never fill during setup and stays an empty placeholder to the last step.
- Fix: Draw the trade slot only when the caller can fill it (make tradeLine optional; nil means no slot) and pass nil from the setup.
- Test: The setup card at its last step (name and country chosen) has no empty dashed slot left. Fails today.

## 11. B07-home-new-company (words, small)
Each trade card shows only a price such as '£6,165' with no 'to open', and leaves a large blank area under it.
- Where: native/App/Ledger/Features/Founding/TradeChoiceCard.swift:46
- Cause: Small. The figure has no words for the eye; only VoiceOver hears 'start-up cost'. The trade step labels the same figure 'to open' (FoundCompanySteps.swift:85). The blank area is kept by minHeight 188 for the payback line and is a matter of look that waits for the new design.
- Fix: Add a caption 'to open' under the figure at line 46.
- Test: The card's visible texts contain 'to open' for a trade that can be chosen. Fails today.

## 16. found in the code (more, clear)
The three-colour bar on the sign step has no words, so a player cannot know which colour is savings, loan or grant.
- Where: native/App/Ledger/Features/Founding/FoundCompanySteps.swift:257-282 (MoneySources)
- Cause: The names 'Your savings', 'Bank loan' and 'Grant' exist in the code but are used only for VoiceOver.
- Fix: Show a small coloured dot, the name and the amount under the bar for each part above zero.
- Test: 

## 17. found in the code (more, clear)
The same bar shows all savings as used, while the page says the player pays only part of them now.
- Where: native/App/Ledger/Features/Founding/FoundCompanySteps.swift:263 against FoundCompanySummary.swift:34
- Cause: The bar uses quote.savings (9,000), but 'You pay now' uses paidFromSavings (6,675); 2,325 stays in the account (native/Engine/Sources/Simulation/FirstRunQuote.swift:18). Bar parts add up to 29,878, the money really used is 27,553.
- Fix: Use quote.paidFromSavings for the first part of the bar. Test: the bar's parts add up to paid now + loan + grant.
- Test: 

## 18. found in the code (more, clear)
The guide says 'Now tap the gold button.' while the button on that page is pale blue.
- Where: native/App/Ledger/Core/Coach/CoachScript.swift:66; button at Features/Founding/FirstTradePage.swift:57-61
- Cause: The page wears MBAppLook.city (FoundCompanyScreen.swift:67). Its accent is A9C6FF, and MBGoldFill (MBButtons.swift:353-360) paints the button in that accent, not in gold.
- Fix: Name the button by its words: 'Now tap Open.' Test: no guide line names a colour.
- Test: 

## 178. INSTEAD-A13-first-home, A15 to A21 (layout, clear)
The tip 'Scroll down. / Skip' lies on top of the Risks card and hides its sentences ('It starts at home, so there is no rent...').
- Where: native/App/Ledger/Core/Coach/CoachScript.swift:27; native/App/Ledger/Core/Coach/CoachDirector.swift:138-139, 172-174; native/App/Ledger/Design/Components/MBSpotlight.swift:36-46
- Cause: Small. While the signature pad is below the screen the tutorial shows 'Scroll down.' with no target, and a tip without a target is always laid at the bottom of the screen on top of the page text. The covered sentences can be scrolled clear, but the tip lies over text all the way down the page.
- Fix: For the scroll cue use a short pill resting directly on the page's bottom bar and give the page a bottom margin of the same height while it shows, so it never lies on a sentence. Keep Skip.
- Test: Layout test: with a scrollDown cue the tip frame does not intersect the scroll area's visible text area (content inset equals the tip height).

## 88. J03-joint-venture.jpg (words, clear)
'Albionbrook Construction' sells sourdough loaves and gets wedding cake orders.
- Where: native/Engine/Sources/Businesses/CompanySetup.swift:22-28; native/Engine/Sources/Countries/Resources/countries.json (names.companyEnd)
- Cause: The save is test data, but the name comes from the game's own generator. Only Norway has company endings per family; in the other 22 countries companyEnd is one list ('Ltd, Group, Services, Trading, Construction, Partners'), so any trade can be called Construction. Computer rivals use it (Competitors.swift:67), and so does a player who leaves the name empty (CompanyFounding.swift:26).
- Fix: Give each country endings per family as Norway has; until then, drop the building word for every family except project.
- Test: Engine test: over 500 seeds and all countries, generateName for families venue, prod and retail never ends in the country's building word.

## 91. J05-car-dealer.jpg (words, small)
A 'Vehicle dealership' is named 'Brown Construction'.
- Where: native/Engine/Sources/Businesses/CompanySetup.swift:22-28; native/Engine/Sources/Countries/Resources/countries.json (names.companyEnd)
- Cause: Same cause as fault 51: a retail trade in the UK draws its name ending from a list that includes 'Construction'.
- Fix: The same fix as 51.
- Test: The same test as 51, with family retail.

## 192. I02-app-world-countries (art, clear)
Countries are shown by letter circles 'UK, AU, BR, CA, DK, FI' instead of flags or pictures.
- Where: native/App/Ledger/Features/World/WorldCountries.swift:102-103 (countryRow)
- Cause: The row draws the country code as text in a circle. The same rows are on the player's World page (native/App/Ledger/Features/World/WorldNews.swift:269), opened from News.
- Fix: Show the flag, which the row's data already carries (CountryLine.flag), or a country picture, in the same circle.
- Test: The country row uses c.flag, and no country on the list has an empty flag.

## 193. I02-app-world-countries (words, small)
Every country says 'Average demand', so the column tells the player nothing.
- Where: native/App/Ledger/Features/World/WorldCountries.swift:109; native/Engine/Sources/Countries/Country.swift:236-263
- Cause: Small. When no economy news is known the row prints the demand level of marketStrength, but the engine sets marketStrength to 1 for every finished country, so it can only say 'Average demand'.
- Fix: Show something that differs between countries and is already in the data, for example buying power in words ('People have more to spend') or the wage level.
- Test: Over all countries the row's demand text has more than one value.

## 260. INSTEAD-I05-world-president (numbers, clear)
The rate rings are drawn wrongly: '2%' fills about 40% of its circle and '20%' about half.
- Where: native/App/Ledger/Features/World/PresidentScreen.swift:201-203, 229, 243, 247; native/Engine/Sources/Simulation/Government.swift:6-7
- Cause: The ring is filled as rate divided by the highest rate the president may set: 2% of 5% = 40%, 20% of 40% = 50%. The number in the middle is the rate itself, so ring and number disagree for anyone who does not know the limit.
- Fix: Fill the ring with the rate itself (value: t and value: g), or keep the fill and add 'highest 5%' and 'highest 40%' under each ring. The second keeps the information.
- Test: Either the ring value equals the rate, or each ring has a visible 'highest' caption equal to the range's upper bound.

## 261. INSTEAD-I05-world-president (words, small)
'These are the rates the game uses now, for every tax in it.' is confusing and only two taxes are shown. The vacant office has a tiny flag-on-stand symbol in place of a picture.
- Where: native/App/Ledger/Features/World/PresidentScreen.swift:252, native/App/Ledger/Features/World/WorldKit.swift:256-262 (medallion)
- Cause: The sentence says 'for every tax in it', but only transfer tax and gains tax are shown or set here. The vacant office draws the podium icon in a dark circle, where a picture belongs.
- Fix: Write 'The game uses these two rates now.' and put a picture of an empty office chair or the office building in the medallion when the seat is vacant.
- Test: The offline sentence does not contain 'every tax'; the vacant seat resolves to a picture file.

## 262. INSTEAD-I04-world-election (words, clear)
'No vote is under way. A new cycle opens soon after the last one ends.' does not make sense. The page is otherwise four empty circles and more than half blank.
- Where: native/App/Ledger/Features/World/CivicModels.swift:212
- Cause: 'A new cycle opens soon after the last one ends' speaks of a cycle that never ran in a new game, and gives no time. The server version at line 217 is already plain.
- Fix: Write 'There is no vote right now. The next one opens soon.' and leave the four steps with a line that says what each is for.
- Test: The local no-election line contains no 'cycle' and equals the wording of the server line in meaning.

