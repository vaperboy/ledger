# Left over from the owner's screenshots of build 75

267 faults are fixed on helper branches. A second reader found the 38 below not fully dealt with (25 Dec 2026). Each belongs to the builder named in the heading. Where the approved mockup replaces the page, the mockup settles it; check that the fault is really gone.

## Shared design: tab bar, popups, headers, money, company navigation: builder motion (shared bars), company (lit item on company pages), looks (soft building pictures)
- 116. The '?' only moves. decisionLook always sets look.lead, falling back to the family glyph, and the decision family glyph is .question (MBEvent.swift:26). MBDecisionCard draws leadView(lead) on the right of the header when hasSenderArt is true. With the trade crest now set, the trade picture sits on the left and a large question-mark circle appears on the right. The test only checks hasSenderArt.
- 193. The tab bar still lights Home on a company's Marketing page; the fault and the approved picture have Group. Only the Back path is handled.
- 234. Home is still the lit tab on a company page. The Back part is fixed for a section with its own page opened from Home, which now has the company page under it.
- 247. Still soft. The tiles are small native pixels (40 px per bay and per storey), so baking up to 2.5 times only resamples the same pixels, and the card still stretches them past 1.5 times. BuildingPicture also still caps the request at natural size. Pixel snapping may close fractional seams, but the blur and stair edges remain, and no ART_NEEDED entry was added. Cached composites can also become up to about six times larger in bytes.

## City map: list, place panel, city panel, layers and pins: builder map
- 6. Closing now returns to the list, and ungrouped rows keep their position. Scroll targets are only the LazyVStack's direct children, so rows inside an opened 'Show all' group (one VStack child) have no target. After closing a card from deep in a group, the list jumps back to the top of the group and the player's place is lost.
- 27. Neutral cells are skipped and the radius is 80, but nothing caps the tint at a third. Blots are 160x80 on 110x55 cells, so neighbouring good or bad cells still merge into a continuous wash. On the Free layer nearly every place is free (green) or taken (red), so it still covers most of the map. The test only checks the constant and shows().
- 30. ranked() still lets a later pin take rank 0 without being checked against an earlier rank-1 pin, and both are drawn at zoom 0.95 to 1.8. I simulated the new test's own data: ranks are [0,3,3,2,3,3,1,3,3,2,3,0] and pins 6 and 11 overlap at level 1 (x 240 and 440, pill width 208). Price tags can still lie on each other, and testLongPriceTagsNeverLieOnEachOther will fail.

## Day report and the words on the day's cards: builder home
- 38. Partly fixed. The half-screen slabs are gone: there are seven slots with 22 pt bars, weekday letters and a zero line, and the chart is hidden under 3 days. The chart still shows no values anywhere (no figure for today or for the highest or lowest bar, no scale), which the fault names. The letters are correct because day offset 0 is a Monday.
- 41. Opening 'Running costs' still gives no breakdown when the weekly bills have no statement line for today. The player sees the company name and one generic sentence, 'One day's share of what it costs each week to keep going.' The repeated figure is gone for a single company only. The fixer admits there is no itemised list. The claimed next-build rework (named items in moneyLines) conflicts with this code.
- 45. Revenue, Day result, Equipment and the single caption are reworded. With more than one company the reasons rows still say 'Profit today' under a negative figure (reasonRow detail in DayReportScreen, unchanged), and the owner has several companies. 'Running costs' keeps its name, and its plain note shows only when the row is opened.
- 47. The figure is smaller, spacing is tighter and three small costs share one row. But rows are still 44 pt, and a crest row, a Cash change row, weekday letters and a Next day card were added. By estimate from the tokens, a normal report with the chart is about 720 pt or more against about 690 pt visible, more with a next-step card, so it still scrolls. This is not from a screen run.
- 50. Only 'Next day: ...' is drawn, and only when nextDayPromise returns one. The decided 'In 5 hours: ...' line is still missing. next-build already draws both through DayReportNext with server deadlines, so this branch's endCard would duplicate the Next day line after a merge.

## Home page and Inbox: builder home, phone (Inbox)
- 103. Only partly. The tint now follows the panel colour on dark looks and fades out. MBScroll still clips at the header's lower edge, and the gradient there is only about half opaque (stops are measured over status bar, header and 20 pt overhang), so cards are still visibly cut mid-line at that edge, only dimmed. Light looks still use the near-black scrim colour. Needs a screenshot; no test.
- 109. Relabelled 'Bank, <date>', 'Paid in', 'Paid out'. The same 1 800 in and 6 663 out still sit directly above 'Yesterday you lost 601 kr', and nothing says why they differ (purchases and other payments are not trading results).
- 126. Only the bell's number is gone (now a dot). The Phone tab count (7) still disagrees with the '1 thing needs you' row, beside the popup; neither was changed.
- 281. Back from News to the Inbox already worked. News still sits among the filter chips looking like a filter, and is still remembered: PhoneTabSelection restores the saved tab, so the bell can open on News. The fixer's own OWNER_REQUESTS line admits this.
- 282. No change. The Inbox stays plain white. This follows owner decisions D030/D044 (bought backgrounds stay out of phone apps), so it needs the owner's answer.

## Start a company: look, ready to open, sign: builder start
- 65. Picture, then Name, Colour and Sign is closer, but it is not the approved street scene with your shop, awning and sign in your colours. The picture is a generic premises or building drawing that does not change with the colour; only a separate sign card does. For the home business in the screenshot it is the 640x360 home picture drawn about 1.83 times its size, against the 1.5 times ruling. ART_NEEDED lists sharper premises pictures but no street scene.
- 74. Rows now show head count, wage, equipment price and stock amount. The sizes are unchanged, though: Small differs from Standard only by half stock, so for a trade with no stock the two are identical and a tap changes nothing. With no optional equipment and no team difference, All in also equals Standard. The control shows whenever any one of the three options exists. Equipment is still not named.

## Company pages: papers, Sales, price page, way back: builder company
- 180. The add box is now 30 pt, so it lines up. But mbSlotWell fills with the static MB.well (#1C1A17, near-black brown; MBCardSurface.swift:76), the same fill CompanySlot had, so it is still a near-black box on the palette page. It needs the palette's well.

## Manager page and hiring talk: builder people
- 132. MBButtonSize.regular is an alias for .compact (MBButtons.swift), so MBPrimaryButtonStyle(size: .regular) is a 30 pt pill only as wide as its text, and it sits left-aligned in the leading VStack. It is not the wide solid bottom button, and the fixer's 'full-width' claim is wrong. The label and the 'you pay even if you hire nobody' line are fixed. Fix: use MBPrimaryButtonStyle() (large). 'Send the offer' and 'Change the plan' have the same small size.
- 133. The company name now appears once. The hire state still shows the header title 'Manager' directly above 'Hire a general manager' (titleVisible is true when managerID == nil), so that repetition from the fault remains.
- 147. MBPortrait .hero is 128 pt, about 118 pt of face or about 354 px on a 3x phone, drawn from face cells of 150 to 172 px. That is about 2.2x stretch and still soft, above the 1.5x ruling. Size .l (80 pt, about 1.35x) would meet it. The art is already listed in ART_NEEDED.

## Marketing pages: builder start
- 186. It is the same stock laptop-and-books cut-out on a card, now flat colour, with a bigger headline and .fit art. The offers and How it went pages still do not look like a finished advert. There is no new advert art.
- 187. Scene, headline, figures and two large buttons are there. There are no day bars: after week 1 it is a single unlabelled 24 pt capsule. There is no separate 'why' sentence, because the reason is used as the headline and the line below only names the agency. Before week 1 closes there are no bars or figures. The scene is a building, not the shop on the street.
- 227. The loose-channel page only gains a picture and the heading 'Your ads are running' above the same list. There is no verdict, bars, figures, or Run one more week and Stop it actions.
- 228. A 240 pt picture and one row still leave a large empty lower area with nothing to do. No brief or action was added (briefing() is untouched).
- 231. The Stop pill is now the bright neutral outline, so it no longer looks switched off. The loose-channel page still has no clear main action, which is the second half of the fault.
- 232. The channel names and notes are now plain ('Many people see it. Good for shops and cafes.'). Nothing on the row says what the ad is doing for this company, which the fault also names.
- 233. Only ads a manager starts from now on carry by=manager. The ad already running in an existing save, as in the screenshot, still says nothing, and no row says why the ad was started.

## Suppliers and harbour warehouse: builder supplies
- 210. All government rows now show the same product picture (the same chair three times). Sellers are still not told apart, unlike the approved page with a picture for each supplier.
- 214. The false 'Sign in' text is gone. But when the server lacks the call (notOnServer), WarehouseScreen hides the renting half and shows nothing (failure != .notOnServer). The ruling requires 'Not available yet. This switches on with the next server update.' there.
- 219. Only the page environment is cleared, so the page takes the player's look. The bar still takes the company palette: RootView.companyPalette reads path.last.coloursOf, and this view-destination link leaves the company route last. Page and bar can still differ.
- 223. A button and the land price are added. There is still no building cost and no upkeep for a player without a warehouse (upkeep shows only for owned buildings), so the player still cannot judge.

## Phone apps: Rankings, Luxury, AirStay: builder phone
- 238. Not fixed. luxury.j5.jpg is unchanged, still a small business jet described as an airliner. It is only listed in ART_NEEDED.
- 248. The bar only hides while scrolling down. On opening Explore and on any upward scroll it still floats over a card and can cover the 'Fits' badge. The ruling says content must be inset so no bar floats over it. Only the end of the list is inset.
- 256. The boxed card is gone, but in the owner's state (Not placed) the skeleton is caption plus blocks of 100, 16 and 8pt (about 190pt). The real hero is a caption plus one line (about 80pt), so the page still jumps by about 100pt on first load. The ruling requires equal heights.
- 268. The join line depends on weeksLeft and daysLeft from new migration 0566, which is not live. It also reuses a number already taken on next-build (0566_store_catalog.sql), so it cannot be applied as pushed. Until fixed the player still sees 'Not placed' and 'Counted after 26 game weeks and 7 real days'.
