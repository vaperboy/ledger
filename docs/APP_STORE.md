# App Store submission

Checked against the App Review Guidelines on developer.apple.com, 24 December 2026.

## Name

**Magnate: Business Tycoon** (24 characters, chosen by the owner). Icon label and in-game name: Magnate. Plans: Magnate Plus and Magnate Pro. Product ids, bundle id and the `ledger://` link scheme are unchanged.

What was checked on 24 December 2026, and what was not:

- App Store search (Apple's search service, US, `https://itunes.apple.com/search?term=magnate&entity=software&country=us`): no app called exactly "Magnate: Business Tycoon". Close names: [Magnate - board game](https://apps.apple.com/us/app/magnate-board-game/id6447988118), [Magnates](https://apps.apple.com/us/app/magnates/id6757449681), [Magnate - Budget Tracker](https://apps.apple.com/us/app/magnate-budget-tracker/id1555724052), [TV Magnate](https://apps.apple.com/us/app/tv-magnate/id624499225), [Scrapyard Magnate](https://apps.apple.com/us/app/scrapyard-magnate-simulation/id6499314112), and a shopping app called exactly [Magnate](https://apps.apple.com/us/app/magnate/id6504511217). App Store Connect decides whether the name is free.
- Google Play: a web search and one Play search page showed no game called exactly Magnate. Not an exhaustive check.
- Other stores: [Business Magnate](https://store.steampowered.com/app/950990) is a business simulation on Steam.
- USPTO (word search on [tmsearch.uspto.gov](https://tmsearch.uspto.gov), record dated 3 October 2026): **a pending application for the word MAGNATE** exists, [serial 99884264](https://tsdr.uspto.gov/#caseNumber=99884264&caseType=SERIAL_NO&searchType=statusSearch), Stahr A.I., Inc., filed 14 June 2026, intent to use, classes 9 ("educational software ... financial literacy and investing") and 41 ("online computer games"). Status: "non-final action mailed". This is close to this game. IDLE MAGNATE is registered for game software ([registration 7589472](https://tsdr.uspto.gov/#caseNumber=97391390&caseType=SERIAL_NO&searchType=statusSearch), AppQuantum).
- EUIPO and the Norwegian register: **not checked** (the search service refused automated requests). Search "magnate" in [TMview](https://www.tmdn.org/tmview/), classes 9 and 41.
- This is not legal advice. Ask a trademark lawyer before launch, because the pending application could lead to a complaint.

Subtitle (30): `Build a company, run a city`

Promotional text (170): `Start with one small business. Hire, set prices, borrow, build and trade with other players. Every company keeps real books, so you see exactly why money moves.`

## Owner to-do list, in order

Website
1. Publish `docs/privacy.html`, `terms.html`, `support.html` to ledger.vitoma.no. The live pages are older (17 November and 10 November): they describe an anonymous account and Google sign-in. `terms.html` and `privacy.html` here describe guest play: publish them with a build that has it.
2. Publish `docs/invite.html`. https://ledger.vitoma.no/invite.html returns 404 and the friend invite link points to it.
3. Add the AdMob `app-ads.txt` file to the site.

Name
- Have the trademark question above answered before the name is used.
- Approve a new app icon: the present one is the letter L. Check the pictures in the app for the old word.
- The site address is still ledger.vitoma.no and players see it in invite links and legal links. Keep it or move it.
- Rename the app in App Store Connect, the AdMob console and the consent message.

Server
4. Apply the new migrations to the live server, including `0390_text_filter.sql` and `0391_moderation.sql`. Without them there is no server text filter and no Reports page.
   Also apply `0365_guest_plans.sql` and deploy the new `store-purchase` function, or plans bought as a guest do not move to the account.
5. Check that your Apple account is listed as an administrator (Phone > Admin shows Reports).
6. Set App Store server notifications and purchase checking to work in Apple's sandbox.
7. Keep the Google sign-in provider switched off in Supabase.
8. Publish `docs/dashboard` again so it shows the number of open reports.

App Store Connect
9. Reserve the name "Magnate: Business Tycoon" (see Name).
10. Sign the Paid Apps agreement; fill in tax and banking.
11. Create every in-app purchase in section 8, each with a review screenshot, and attach all of them to the first version. Set up the subscription group; the Plus free week is on the yearly plan only.
12. App Privacy answers (section 6), including Product Interaction, Purchase History and tracking (Device ID, Advertising Data).
13. Age rating (section 5) with the override to 18+. Do not tick Kids.
14. Export compliance (section 4).
15. EU Digital Services Act trader status, with the contact shown.
16. Screenshots (section 9), description and keywords (section 3), review notes (section 7).
17. Record a short screen video of the late features (Group, franchising, Luxury) from your own account and attach it to the review notes.

AdMob
18. Publish the consent (GDPR) message.

Every day after launch
19. Open Phone > Admin > Reports and answer each report within 24 hours. The terms promise this.

## 3. Description

```
Start with one small business and grow it into a group of companies.

RUN THE BUSINESS
Choose from 72 trades in 23 countries. Pick the premises, hire staff, buy equipment and set prices. Play the day, then read what happened and why.

FOLLOW THE MONEY
Every sale, wage, loan and tax bill is booked. Your bank account and statements show where the money went.

GROW
Add locations, buy land and build, franchise, insure, invest in shares and pitch ventures.

PLAY WITH OTHERS
Trade on the Marketplace, bid at auctions, add friends, join groups and climb the rankings. Some companies in the city are run by the game.

SPEND IT
Furnish homes, collect cars and art, and dress up your profile and companies.

GOOD TO KNOW
- For players aged 18 and over.
- Play at once, no account needed. Sign in with Apple to join the shared city: other players, the map, rankings, friends and gold. Plans can be bought without an account.
- Money in the game is made up. It cannot be cashed out.
- Free to play, with ads. In-app purchases are optional. Boxes have random contents and show their odds before you open them.

SUBSCRIPTIONS AND PURCHASES
Magnate Plus (monthly or yearly): no ads, the premium Season Pass track every season and a monthly profile flair.
Magnate Pro yearly: a gold bundle once, a profile icon and no ads.
Payment is charged to your Apple Account. Subscriptions renew automatically unless cancelled at least 24 hours before the period ends. Manage or cancel them in your App Store account settings.

Terms of use: https://ledger.vitoma.no/terms.html
Privacy policy: https://ledger.vitoma.no/privacy.html
```

Keywords (100): `tycoon,management,economy,company,shop,trade,stocks,auction,franchise,invest,builder,money,boss,ceo`

What's New (first public version): `The first public version. Build a business, hire a team, trade with other players and grow your group of companies.`

- Support URL: https://ledger.vitoma.no/support.html
- Marketing URL: https://ledger.vitoma.no/
- Privacy Policy URL: https://ledger.vitoma.no/privacy.html
- Category: Games, Simulation. Second category: Strategy.
- Copyright: 2026 Matas Dovyda
- License agreement: Apple's standard EULA.

## 4. Export compliance

The app uses only encryption built into iOS (HTTPS, hashing for Sign in with Apple and App Attest). Answer: no non-exempt encryption. `ITSAppUsesNonExemptEncryption = NO` is already set in `native/App/project.yml`.

## 5. Age rating answers

| Question | Answer |
|---|---|
| Parental controls, age assurance | No |
| Unrestricted web access | No |
| User-generated content | Yes (names, guest book, chat) |
| Social media | No |
| Messaging and chat | Yes (friends) |
| Shared location | No |
| Advertising | Yes |
| Loot boxes | Yes |
| Simulated gambling | None (the player never places a bet; running a casino business is management) |
| Gambling (real money) | No |
| Contests | Infrequent (weekly race between friends) |
| Alcohol, tobacco or drug references | Infrequent (bars, breweries, wineries, wine cellar) |
| Profanity, horror, violence, weapons, sexual content, medical, health | None |

Then choose "Override to a higher rating": **18+**, because the terms say 18 and over. Not a Kids Category app. Do not write "for kids" anywhere in the listing.

## 6. App Privacy answers

Data is collected: Yes. Tracking: Yes (advertising by Google AdMob, only if the player allows it).

| Data type | Linked to the player | Used for tracking | Purposes |
|---|---|---|---|
| Name (username) | Yes | No | App functionality |
| Email address (from Apple, if shared) | Yes | No | App functionality |
| User ID | Yes | No | App functionality |
| Device ID | Yes | Yes | App functionality, Third-party advertising |
| Purchase History | Yes | No | App functionality |
| Product Interaction | Yes | No | Analytics, Third-party advertising |
| Advertising Data | No | Yes | Third-party advertising |
| Coarse Location (AdMob, from IP address) | No | No | Third-party advertising |
| Gameplay Content | Yes | No | App functionality |
| Other User Content (chat, guest book, names, feedback pictures) | Yes | No | App functionality |
| Customer Support (feedback and reports) | Yes | No | App functionality |
| Crash Data | No | No | App functionality, Third-party advertising |
| Performance Data | Yes | No | App functionality, Analytics |
| Other Diagnostic Data | Yes | No | App functionality, Analytics |

Not collected: phone number, address, contacts, photos, precise location, health, financial information, browsing or search history.

Before submitting, make an Xcode privacy report from the archive and compare it with this table; Google's SDK adds its own entries.

## 7. Review notes (paste into App Store Connect)

```
SIGN IN
No account is needed to play. Tap Play, accept the terms, pick a face, name and country, and play the guide and your own company as a guest. The guest's game stays on the phone.
Sign in with Apple is asked only when the player opens something shared with other players or kept on an account: buying or renting more places on the city map, trading with players, auctions, rankings, friends, chat, exchange, funding, gold, boxes, gold packs and the Season Pass. Plans (Plus, Pro, Founder's Edition) do not need an account. The page says why and has "Not now, keep playing alone", and the game is kept. No demo account is needed: any Apple Account creates a player at once. There is no other login.
Subscriptions and one-time plans can be bought and restored without an account. Gold packs and the Season Pass need an account, because gold and pass rewards are stored on the server for that account.

HOW TO REACH THE STORE AND PURCHASES (a few minutes)
1. Tap Play, choose a face, name and country, and confirm you are 18 or over.
2. Follow the short guide to start your first company.
3. On Home, press "Next day" until the first weekly report appears (7 game days).
4. That completes the first goal and reaches level 2. Open the Store: plans and Restore purchases work at once. For gold packs and the Season Pass, sign in with Apple when the Store asks (Phone > Settings also has it).

WHERE THINGS ARE
- Store tab (opens at level 2, see above): gold packs, boxes, plans, Restore purchases.
- Season Pass: Home > Goals > Battle Pass, and Store.
- Delete account: Phone > Settings > Privacy and data > Delete account. Sign in with Apple tokens are revoked.
- Usage counting switch and privacy and terms links: Settings > Privacy and data.
- Report or block a player: the player's profile; inside a chat (button at the top); guest book notes in Homes.
- Report an ad: Settings > Help and support > Report an ad, or the information button on the ad.
- Contact: Settings > Help and support > Support.
Some features open at higher levels after longer play (Group at 7, franchising at 18, Luxury at 22); a video of them is attached.

LOOT BOXES
Gold (bought with in-app purchase) opens boxes with random contents. Exact odds are on each box before buying: under the box in the Store and in "Odds and rules". The Season Pass purchases include one Cabinet box; its odds are printed under the buy button. Nothing can be exchanged for real money. Money and items in the game stay in the game. Paid boxes are not sold where the law does not allow them.

COMPUTER-RUN COMPANIES
Some companies in the city are run by the game. This is stated in the terms and in the Rankings help.

ADS
Rewarded ads are optional. Free players see at most one full-screen ad a week. Subscribers see none. The tracking prompt is optional and the game is the same either way.

MODERATION
Every text a player can show to others is filtered on the server. Players can report and block. Reports reach a moderation page where text can be hidden and players warned or paused, within 24 hours. Contact: matas1114@gmail.com.

An owner-only administration page exists in the app and is available only to the developer's account.
```

## 8. In-app purchases to create

Prices are the US tiers in `native/App/Ledger.storekit`.

| Product ID | Type | Price | Display name |
|---|---|---|---|
| com.ledger.gold.pouch | Consumable | 1.99 | Pouch of gold (20) |
| com.ledger.gold.purse | Consumable | 4.99 | Purse of gold (55) |
| com.ledger.gold.chest | Consumable | 9.99 | Chest of gold (120) |
| com.ledger.gold.vault | Consumable | 19.99 | Vault of gold (260) |
| com.ledger.gold.hoard | Consumable | 49.99 | Hoard of gold (700) |
| com.ledger.season.bundle | Consumable | 9.99 | Season Pass |
| com.ledger.season.levels | Consumable | 19.99 | Season Pass Plus Levels |
| com.ledger.pro | Non-consumable | 99.99 | Magnate Pro |
| com.ledger.founder | Non-consumable | 199.99 | Founder's Edition |
| com.ledger.plus.monthly | Auto-renewable | 3.99 | Magnate Plus, monthly |
| com.ledger.plus.yearly | Auto-renewable, 1 week free | 24.99 | Magnate Plus, yearly |
| com.ledger.pro.yearly | Auto-renewable | 39.99 | Magnate Pro, yearly |

## 9. Screenshots

Required (screenshot specifications page, 24 December 2026): iPhone with Dynamic Island, medium display, 1206 x 2622 or 1179 x 2556 portrait, 1 to 10 pictures. Also upload the large display, 1320 x 2868. The app is iPhone only, so no iPad set. PNG or JPEG without transparency. Use a test account, no real names, and do not show prices in the pictures.

| # | Screen | Caption |
|---|---|---|
| 1 | Home with several businesses | Grow one shop into a group |
| 2 | A business overview | See why customers come and go |
| 3 | Choosing a trade when founding | 72 trades, 23 countries |
| 4 | Map with land and a building site | Buy land and build |
| 5 | Bank statements | Every coin accounted for |
| 6 | Marketplace or auctions | Trade with other players |
| 7 | Stock exchange | Invest in shares |
| 8 | A home with its rooms | Spend what you earn |

Check captions 3 and the description numbers again if the trade or country lists change.

## 10. Open risks and server work

Risks:
- Guest mode, with plans that can be bought without an account, answers guideline 5.1.1(v). These notes are only true for a build that contains branch w-b-guest at 96135fa72 or later, with migration `0365_guest_plans.sql` applied and the new `store-purchase` function live. Not yet compiled or tried on a phone: before submitting, delete the app, install the build and follow the review note as written.
- The pending USPTO application for MAGNATE (see Name).
- The time to level 2 comes from the rules (first goal gives 60 XP, level 2 needs 50). It has not been timed on a device.
- The privacy manifest says `NSPrivacyTracking` false and lists no tracking domains. Google's SDK declares Device ID tracking in its own manifest and publishes no tracking domains, and a listed domain is blocked for players who refuse tracking. Apple's text also reads "your app or third-party SDK uses data for tracking", so Apple could ask for the other choice; then set it to true and list the ad domain.
- Australia rates loot boxes 16+ and Brazil restricts them for minors: the 18+ rating and terms cover the age, but check Brazil before selling there.

Moderation limits:
- The word list catches common words in English and several European languages, not every insult or spelling.
- Hiding a company name changes the server copy. If the player's phone sends the same words again and they are not on the word list, they come back; pause the player's listings then.
