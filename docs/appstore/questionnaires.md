# Questionnaires

## Age rating

| Question | Answer | Why |
|---|---|---|
| Parental controls | No | |
| Age assurance | No | the terms step is a confirmation, not a check |
| Unrestricted web access | No | |
| User-generated content | Yes | names, listings, guest book, election texts |
| Social media | No | |
| Messaging and chat | Yes | friend chat |
| Shared location | No | location is never read |
| Advertising | Yes | AdMob |
| Loot boxes | Yes | paid boxes and card packs |
| Simulated gambling | None | the player never places a bet; running a casino business is management |
| Gambling (real money) | No | nothing can be cashed out |
| Contests | Infrequent | rankings, weekly race, season rewards |
| Alcohol, tobacco or drug references | Infrequent | bars, breweries, wineries |
| Profanity, horror, violence, weapons, sexual content, medical, health | None | |

Then "Override to a higher rating": **18+**, to match the terms. Not Kids Category.

## App Privacy

Data collected: **Yes**. Tracking: **Yes** (Google AdMob, only if the player allows it).

| Data type | Linked | Tracking | Purposes | Source in the code |
|---|---|---|---|---|
| Name (username) | Yes | No | App functionality | profile |
| Email address | Yes | No | App functionality | Sign in with Apple, only if shared |
| User ID | Yes | No | App functionality | Apple sign-in, player code |
| Device ID | Yes | Yes | App functionality, Third-party advertising | identifierForVendor, push token, App Attest; AdMob advertising identifier |
| Purchase History | Yes | No | App functionality | StoreKit receipts on the server |
| Gameplay Content | Yes | No | App functionality | save, trades, rankings |
| Other User Content | Yes | No | App functionality | chat, guest book, names, texts |
| Customer Support | Yes | No | App functionality | feedback, game screenshot, reports |
| Product Interaction | Yes | No | Analytics, Third-party advertising | own analytics (switch in Settings), AdMob |
| Advertising Data | No | Yes | Third-party advertising | AdMob |
| Coarse Location | No | No | Third-party advertising | AdMob, from IP address |
| Crash Data | No | No | App functionality, Third-party advertising | MetricKit reports, AdMob |
| Performance Data | Yes | No | App functionality, Analytics | timing in analytics |
| Other Diagnostic Data | Yes | No | App functionality, Analytics | failed calls |

Not collected: phone number, postal address, contacts, photo library, precise location, health, payment or financial information, browsing or search history.

Compare with Xcode's privacy report of the archive before submitting; Google's SDK adds its own entries.

## Export compliance

Only encryption built into iOS (HTTPS, hashing for Sign in with Apple and App Attest). Answer: no non-exempt encryption. `ITSAppUsesNonExemptEncryption = NO` is set in `native/App/project.yml`, so no upload question appears.

## Other

- Advertising identifier: yes, to serve ads.
- Content rights: the app contains no third-party content that needs permission beyond the listed sound credits (`native/App/Ledger/Resources/SOUND_CREDITS.md`); the owner confirms.
