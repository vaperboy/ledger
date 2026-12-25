# Review notes

Paste into App Review Information. Put the support contact where `<contact email>` stands. Follow the steps on the submitted build before sending.

## Before you press Submit: open the review purchase window

App Review buys with sandbox accounts, which the server refuses outside this window. Open it just before submitting, and again if the review has not started within 72 hours. In the Supabase SQL editor:

```sql
update private.review_window set open_until = now() + interval '72 hours';
```

An administrator can also call `admin_set_review_window(true)`. Close it when the app is approved: `update private.review_window set open_until = null;`. While it is open anyone with a sandbox purchase (TestFlight included) gets it free; whatever an account gains from the first such purchase on can never be gifted, auctioned or sold.

```
SIGN IN
No account is needed to play. Tap Start, accept the terms, pick a face, name and country, and play as a guest. The guest's game stays on the phone.
Sign in with Apple is asked only when the player opens something shared with other players or kept on an account: more places on the city map, trading, auctions, rankings, friends, chat, gold, boxes and consumable purchases. The page says why and has a Back button, and the game is kept. No demo account is needed: any Apple Account creates a player at once. There is no other login.
Magnate Plus, Plus for life and Founder's Edition can be bought and restored without an account.

HOW TO REACH THE STORE (a few minutes)
1. Tap Start, accept the terms (18 or older), choose a face, name and country.
2. Follow the short guide and start your first company.
3. On Home, press "Next day" until the first goal is done.
4. You reach level 2 and the Store tab opens. Sign in with Apple when asked (also in Phone > Settings).

WHERE THINGS ARE
- Store tab: gold packs, boxes, card packs, plans, Restore purchases.
- Season Pass: Store, and Home > Goals > Battle Pass.
- Delete account: Phone > Settings > Privacy and data > Delete account. The Sign in with Apple token is revoked.
- Usage counting switch, privacy and terms: Settings > Privacy and data.
- Report or block a player: the player's profile; the warning button at the top of a friend chat; guest book notes in Homes; an election candidate's "Profile, report or block".
- Report an ad: Settings > Help and support > Report an ad, or the information button on the ad.
- Contact: Settings > Help and support > Support.
Some features open at higher levels after longer play (Group at 7, franchising at 18, Luxury at 22); a video of them is attached.

LOOT BOXES
Gold (bought with in-app purchase) opens boxes with random contents. Exact odds are shown on each box before buying and in "Odds and rules". Each Season Pass purchase includes one Cabinet box; its odds are printed with the offer. Paid boxes are not sold in Belgium and the Netherlands: the Season Pass gives gold there instead.

PLAYER TRADING
Players can trade cosmetic looks with each other for gold. Gold and items cannot be exchanged for real money or anything of value outside the game.

COMPUTER-RUN COMPANIES
Some companies in the city are run by the game. This is stated in the terms and in the Rankings help.

ADS
Google AdMob. Rewarded ads are optional. Free players see at most one full-screen ad a week. Subscribers see none. Only non-personalised ads are requested. The app does not track, so it shows no tracking prompt and never reads the advertising identifier. The app is iPhone only.

MODERATION
Every text a player can show to others is filtered on the server. Players can report and block. Reports reach a moderation page where text can be hidden and players warned or paused, within 24 hours. Contact: <contact email>.

An owner-only administration page exists in the app and is available only to the developer's account.
```
