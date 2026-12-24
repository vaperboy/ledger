# App Store submission

Checked against the App Review Guidelines on developer.apple.com, 24 December 2026.

## 1. Before pressing Submit

| # | Task | Who |
|---|---|---|
| 1 | Publish `docs/privacy.html`, `terms.html`, `support.html` to ledger.vitoma.no. The live pages are older (17 November and 10 November): they describe an anonymous account and Google sign-in. | Owner |
| 2 | Publish `docs/invite.html`. https://ledger.vitoma.no/invite.html returns 404 and the friend invite link points to it. | Owner |
| 3 | Choose an app name that does not use "Ledger" alone (see 2). | Owner |
| 4 | Sign the Paid Apps agreement, tax and banking. | Owner |
| 5 | Create every in-app purchase in section 8, with a review screenshot each, and attach all of them to the first version. Set up the subscription group and the Plus free week on the yearly plan only. | Owner |
| 6 | App Privacy answers (section 6), including Product Interaction and Purchase History. | Owner |
| 7 | Age rating (section 5) with the override to 18+. Do not tick Kids. | Owner |
| 8 | EU Digital Services Act trader status, with the contact shown. | Owner |
| 9 | Publish the AdMob consent (GDPR) message in AdMob, and add `app-ads.txt` to the site. | Owner |
| 10 | Keep the Google sign-in provider switched off in Supabase. | Owner |
| 11 | Server running, with App Store server notifications and purchase checking set to work in Apple's sandbox. | Owner |

## 2. Name, subtitle, promotional text

"Ledger" is a well known trademark (the Ledger crypto wallet). Using it alone risks rejection or a complaint. Check availability in App Store Connect.

Name options (30 characters at most):

1. Ledger: Company Tycoon (keeps the current name, carries the trademark risk)
2. Own It All: Business Sim
3. Founder's Book: Business Sim

If the name changes, the name inside the app, the icon label (`INFOPLIST_KEY_CFBundleDisplayName`) and the site must change with it.

Subtitle (30): `Build a company, run a city`

Promotional text (170): `Start with one small business. Hire, set prices, borrow, build and trade with other players. Every company keeps real books, so you see exactly why money moves.`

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
- Online only. You sign in with Apple.
- Money in the game is made up. It cannot be cashed out.
- Free to play, with ads. In-app purchases are optional. Boxes have random contents and show their odds before you open them.

SUBSCRIPTIONS AND PURCHASES
Ledger Plus (monthly or yearly): no ads, the premium Season Pass track every season and a monthly profile flair.
Ledger Pro yearly: a gold bundle once, a profile icon and no ads.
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
The game is online only (shared market, auctions, rankings, purchases held on the account), so it uses Sign in with Apple and no other login. There is no demo password: please sign in with any Apple Account. A new player starts immediately.

WHERE THINGS ARE
- Store tab (opens at level 2, reached in the first minutes of the tutorial): gold packs, boxes, plans, Restore purchases.
- Season Pass: Home > Goals > Battle Pass, and Store.
- Delete account: Phone > Settings > Privacy and data > Delete account. Sign in with Apple tokens are revoked.
- Usage counting switch and privacy and terms links: Settings > Privacy and data.
- Report or block a player: the player's profile; inside a chat (button at the top); guest book notes in Homes.
- Report an ad: Settings > Help and support > Report an ad, or the information button on the ad.
- Contact: Settings > Help and support > Support.
Some features open at higher levels (Group at 7, franchising at 18, Luxury at 22).

LOOT BOXES
Gold (bought with in-app purchase) opens boxes with random contents. Exact odds are on each box before buying: under the box in the Store and in "Odds and rules". The Season Pass purchases include one Cabinet box; its odds are printed under the buy button. Nothing can be exchanged for real money. Money and items in the game stay in the game. Paid boxes are not sold where the law does not allow them.

COMPUTER-RUN COMPANIES
Some companies in the city are run by the game. This is stated in the terms and in the Rankings help.

ADS
Rewarded ads are optional. Free players see at most one full-screen ad a week. Subscribers see none. The tracking prompt is optional and the game is the same either way.

MODERATION
Names and messages are filtered, players can report and block, and reports are answered within 24 hours. Contact: matas1114@gmail.com.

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
| com.ledger.pro | Non-consumable | 99.99 | Ledger Pro |
| com.ledger.founder | Non-consumable | 199.99 | Founder's Edition |
| com.ledger.plus.monthly | Auto-renewable | 3.99 | Ledger Plus, monthly |
| com.ledger.plus.yearly | Auto-renewable, 1 week free | 24.99 | Ledger Plus, yearly |
| com.ledger.pro.yearly | Auto-renewable | 39.99 | Ledger Pro, yearly |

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
- Sign-in is required before playing. Guideline 5.1.1(v) asks that features not tied to an account work without one. The review note explains why; a rejection would need a guest mode.
- The name "Ledger" (see 2).
- A reviewer must be able to reach the Store quickly. Check on a fresh account how long level 2 takes.
- Australia rates loot boxes 16+ and Brazil restricts them for minors: the 18+ rating and terms cover the age, but check Brazil before selling there.

Server work:
- Filter every text on the server: company listing, exchange and venture names, group application notes, group commitment text and election texts are not checked there today.
- A longer word list than the present nine, for names and chat.
- A way to see and act on reports within 24 hours (admin page or an email when a report arrives).
