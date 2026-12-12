# Old screens review (read-only, branch engine/review-screens, base engine/player-company 5926dd4)

New look (see home-reference.png, bank-reference.png): one bank-card hero with big figure, round action buttons, rings and engine numbers, speech-bubble talk, clean cards with one primary button.
Pictures come from tours run 49030744484 (T01, T02, T03, T04, T19, T20). Screens marked "no picture" are not reached by any targeted tour; the verdict there is from code only (few new components used).
Size: small = restyle rows/buttons, medium = rebuild the layout, large = rebuild layout plus new engine numbers/rings.

## Large
- Luxury: showroom is a plain filter-chip strip, text gate banner ("By application only") and a photo list; no rings, no engine numbers, no bubbles. Large. luxury.png
- Rankings: plain text rows with thin bars and underlines; no rings, no podium card, no engine numbers beyond one figure. Large. rankings.png, rankings-country.png
- Competition (Reviews): file is a 35-line wrapper over a plain review list, no rings or numbers. Large. no picture
- Online/friends: Friends screen has no new components (0 new-look cards), plain rows. Large. profile-friends.png (entry only)
- Start (title screen): plain buttons, 0 new components. Medium-large. no picture
- Season pass: tier bar is one thin progress line with plain text; track section sits in a thin card. Large. goals-season.png

## Medium
- Goals: goal rows already have rings, but buttons are small pills ("Claim"), tab strip is thin text. Medium. goals-season.png, goals-claim.png
- Paywall: 12 text blocks, one new component; no ring or price card. Medium. no picture (store.png is the Store tab)
- AirStay: tab strip and search field are thin; listing cards are good, top bar title is cut off ("Air S..."). Medium. airstay.png
- Marketplace (phone app): filter chips and plain offer rows with a slider dot; no ring on price band. Medium. marketplace.png
- News: 26 plain text blocks, thin rows; inbox/news tabs thin. Medium. inbox-news.png
- Atlas: map plus plain lists, 14 text blocks, few new components. Medium. no picture
- Expand abroad: country list in plain rows; 3 new components. Medium. no picture
- Stats (Insights): 84 lines of plain rows, 1 new component; panel itself is newer. Medium. no picture
- World (elections, president, donate, record, shadow): 444-line hub with plain rows, 3 new components; President and Shadow better. Medium. no picture
- Founding (Found a company): rows are thin info lines ("What it costs", "Must be paid"); buttons are standard width not compact; no ring for cost vs cash. Medium. found-setup.png, found-review.png
- Reports (Day report, Recap, Annual, Tax): Day report is a thin text list in a popup; Recap/Tax have 0 new components. Medium. day-report.png
- Insurance: ring present but thin text beside it, two plain cards. Small-medium. insurance.png

## Small
- Settings: plain toggles and slider in cards; fine, needs bubble-free restyle only. Small. settings.png
- Invest: "Competing players" and "Your companies" blocks are plain text with a "Try again" button. Small. invest.png
- Store tab: shelf text only when offline; tabs thin. Small. store.png
- Profile: cards are new; Wardrobe/Cabinet/Trophies rows are thin lines. Small. profile-friends.png
- Bank phone app: new look but the explanation under "Your account" is hard to read on the picture. Small. bank-reference.png
- Save slots, Brand kit, Startups list (263 lines, 0 new components): not pictured. Small-medium.

## Notes
- Top bar of inner phone apps shows "PHONE" plus title, and truncates long titles (Luxury, AirStay, Marketplace, Insurance, Profile) when the cash pill is shown. One shared fix. See luxury.png, airstay.png.
- Not covered by pictures: Online screens, Paywall, Start, Competition, Atlas, Expand abroad, Stats, World. They need a new tour or the level 3 screens job on an integration ref.
