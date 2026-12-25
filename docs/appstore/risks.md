# Risks and owner actions

Not legal advice.

## Decide before submitting

| Risk | Recommended action |
|---|---|
| A pending USPTO application for MAGNATE (serial 99884264, classes 9 and 41, including online games; checked 24 December 2026). IDLE MAGNATE is registered for game software. EUIPO and Norway not checked. | Have a trademark lawyer look before the name is used publicly. Check TMview. Have a second name ready. |
| Loot boxes in Belgium and the Netherlands. Paid boxes are off there, but card packs, the starter pack and pass boxes rely on the same switch, which reads the storefront and phone region. | Test with a Belgian sandbox account. The simplest alternative is not to sell in Belgium at all. |
| Box contents can be traded between players for gold, and gold is bought with money. Regulators treat tradable prizes as closer to gambling (Belgium, Netherlands, and attention elsewhere). | Keep no cash-out, ever. Consider binding box prizes to the account, or blocking look trading for BE and NL accounts too. |
| Other loot box laws: Brazil restricts paid loot boxes for minors, Australia rates them M or higher, South Korea requires odds disclosure in set places, China requires published odds. | 18+ and shown odds cover most. Check Brazil and Korea before selling there, or leave them out at launch. |
| Age assurance laws in some US states and elsewhere ask apps to use the store's age signal (Declared Age Range). The game only has a confirmation. | Ask the lawyer whether it applies to an 18+ game; if so, add the Declared Age Range check. |
| Privacy manifest says `NSPrivacyTracking` false and lists no tracking domains, while App Privacy answers say tracking. Google's SDK declares its own tracking. | Keep, and answer App Review if asked. Listing Google's domains would block them for players who refuse tracking. |
| Two subscription groups (Plus, Pro) allow holding both (3.1.2(b)). The app hides the Pro subscription from Plus members but not Plus from Pro subscribers. | Put all three subscriptions in one group in App Store Connect, or keep two and expect a question. |
| Some content has no report button of its own: company names on the exchange, franchise brands, ventures, shopping centre names. The support contact covers them. | Accept, or ask for a report button on those pages. |
| A deleted player's company names can stay in older public records. | Accept, or extend `0397_deleted_words.sql`. |
| Company owner as individual developer: 5.1.1(ix) asks a legal entity for gambling and finance services. The game is neither. | No action unless App Review raises it. |

## Do before submitting

1. Apply the new migrations to the live server, including `0390`, `0391`, `0392` and `0397`.
2. Publish `docs/privacy.html`, `terms.html`, `support.html`, `invite.html` and `app-ads.txt` to the site.
3. Confirm your account is an administrator (Phone > Admin shows Reports) and answer reports within 24 hours.
4. Sign the Paid Apps agreement, fill in tax and banking, declare EU trader status (the address, phone and email are shown on the store page; consider a support address instead of a personal one).
5. Reserve the name, create the 12 purchases, set App Store server notifications to work in sandbox.
6. Publish the AdMob consent message and set AdMob's maximum ad content rating.
7. Compile the build, then walk the review notes on a phone with the app freshly installed, including guest play, a sandbox purchase, restore and account deletion.
8. Record a short video of the late features for the review notes.
9. The site, the link scheme and the product ids still say "ledger". Players see the site in invite and legal links: move it to a Magnate domain or keep it.
10. Right before Submit, open the 72 hour review purchase window (first section of [review-notes.md](review-notes.md)); close it after approval.
