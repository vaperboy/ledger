# App Store submission

Checked against the App Review Guidelines on developer.apple.com (page last updated 16 October 2026), 25 December 2026. The app was not compiled or run on a device for this check.

| File | Contents |
|---|---|
| [listing.md](listing.md) | Name, subtitle, promotional text, description, keywords, what's new |
| [review-notes.md](review-notes.md) | Text for App Review, with the test path |
| [questionnaires.md](questionnaires.md) | Age rating, App Privacy, export compliance |
| [purchases.md](purchases.md) | The 12 in-app purchases |
| [screenshots.md](screenshots.md) | Screenshot plan |
| [risks.md](risks.md) | Open risks and what the owner has to decide or do |
| [privacy-answers.md](privacy-answers.md) | App Privacy answers that match the code |
| [checklist.md](checklist.md) | What to switch in App Store Connect and AdMob |

## Where the guidelines are met in the code

| Guideline | What the app does |
|---|---|
| 1.2 filter | Server filter on every text others can see (`0390_text_filter.sql`, shopping centre and guest book names) |
| 1.2 report and block | Player profile (reached from friend chat, market listing, rankings, election candidates, groups), guest book note |
| 1.2 timely response | Phone > Admin > Reports (`0391_moderation.sql`); terms promise 24 hours |
| 1.2 contact | Settings > Help and support > Support; support, terms and privacy pages |
| 2.1(b) | All 12 purchases are reachable from the Store (level 2) |
| 3.1.1 restore | Store > Plans and every purchase page |
| 3.1.1 loot box odds | On each box, in "Odds and rules", under the pass and bundle buttons |
| 3.1.2(c) | Price, length, renewal text, Terms and Privacy on the plan page |
| 4.8 | Sign in with Apple |
| 5.1.1(v) deletion | Settings > Privacy and data > Delete account; revokes the Apple token; removes chat text, guest book notes, election and application texts (`0397_deleted_words.sql`) |
| 5.1.1(v) guests | Play without an account; plans can be bought and restored without one |
| 5.1.2(i) | No tracking: non-personalised ads only, no tracking prompt, the advertising identifier is never read |
| 5.3.2 | Terms say Apple does not sponsor rankings or season rewards |
