# App Privacy answers

These match the code. Enter them in App Store Connect, App Privacy. Where they differ from what was entered before, the last section says so.

**Data collected: Yes. Used to track you: No, for every data type.**

The app shows no App Tracking Transparency prompt, has no `NSUserTrackingUsageDescription`, does not import AppTrackingTransparency or AdSupport, and asks Google for non-personalised ads only (`npa=1`, `Core/Ads/AdMobProvider.swift`). `PrivacyInfo.xcprivacy` has tracking false and no tracking domains.

| Data type | Collected | Linked to the player | Tracking | Purposes | Why, and where |
|---|---|---|---|---|---|
| Name (username) | Yes | Yes | No | App functionality | profile |
| Email address | Yes | Yes | No | App functionality | Sign in with Apple, only if shared |
| User ID | Yes | Yes | No | App functionality | Apple sign-in, player code; the account id is sent to Google with a rewarded ad so the server can confirm the reward |
| Device ID | Yes | Yes | No | App functionality, Third-party advertising | identifierForVendor, push token, App Attest; Google's ad library uses its own device identifiers, never the advertising identifier |
| Purchase History | Yes | Yes | No | App functionality | StoreKit receipts on the server |
| Gameplay Content | Yes | Yes | No | App functionality | save, trades, rankings |
| Other User Content | Yes | Yes | No | App functionality | chat, guest book, names, texts |
| Customer Support | Yes | Yes | No | App functionality | feedback, game screenshot, reports |
| Product Interaction | Yes | Yes | No | Analytics, Third-party advertising | our own counting (switch in Settings); AdMob |
| Advertising Data | Yes | Yes | No | Third-party advertising | AdMob: which ads were seen; linked because of the account id above |
| Coarse Location | Yes | No | No | Third-party advertising | AdMob, from the IP address |
| Crash Data | Yes | No | No | App functionality, Third-party advertising | MetricKit reports; AdMob |
| Performance Data | Yes | Yes | No | App functionality, Analytics, Third-party advertising | timing in our counting; AdMob |
| Other Diagnostic Data | Yes | Yes | No | App functionality, Analytics | failed calls |
| Other Data | Yes | Yes | No | App functionality | the App Store country, to apply the box rules of that country |

Not collected: phone number, postal address, contacts, photos or videos, audio, precise location, health, fitness, payment or financial information, sensitive information, browsing history, search history, environment scanning, body data.

Google's own privacy manifest ships inside its library. Before submitting, make Xcode's privacy report of the archive and compare: if Google's manifest declares tracking or a tracking domain, decide with a lawyer before answering No. Google's list of what its library collects: https://developers.google.com/admob/ios/privacy/data-disclosure

## Earlier answers that must change

| Was | Now |
|---|---|
| Tracking: Yes | Tracking: No |
| Device ID, tracking Yes | tracking No |
| Advertising Data, not linked, tracking Yes | linked Yes, tracking No |
| Coarse Location, Crash Data listed under "not linked" | unchanged, and now marked as collected |
| Performance Data without Third-party advertising | add Third-party advertising |
| no "Other Data" | add it (App Store country) |
| "Advertising identifier: yes" | No |
