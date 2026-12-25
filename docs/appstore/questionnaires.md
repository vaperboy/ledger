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

See [privacy-answers.md](privacy-answers.md).

## Export compliance

Only encryption built into iOS (HTTPS, hashing for Sign in with Apple and App Attest). Answer: no non-exempt encryption. `ITSAppUsesNonExemptEncryption = NO` is set in `native/App/project.yml`, so no upload question appears.

## Other

- Advertising identifier: no. It is never read.
- Content rights: the app contains no third-party content that needs permission beyond the listed sound credits (`native/App/Ledger/Resources/SOUND_CREDITS.md`); the owner confirms.
