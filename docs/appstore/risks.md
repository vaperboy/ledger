# Risks and owner actions

Not legal advice.

## Decide before submitting

| Risk | Recommended action |
|---|---|
| A pending USPTO application for MAGNATE (serial 99884264, classes 9 and 41, including online games; checked 24 December 2026). IDLE MAGNATE is registered for game software. EUIPO and Norway not checked. | Have a trademark lawyer look before the name is used publicly. Check TMview. Have a second name ready. |
| Loot boxes in Belgium and the Netherlands. Paid boxes and selling box looks for gold are off there, by App Store country (Admin > Launch > Countries). X-ray purchases, where the item is shown before paying, stay. | Test with a Belgian sandbox account. The simplest alternative is not to sell in Belgium at all. |
| Box contents can be traded between players for gold, and gold is bought with money. Regulators treat tradable prizes as closer to gambling. | Keep no cash-out, ever. It is off for BE and NL; add countries in Admin if needed. |
| Other loot box laws: Brazil restricts paid loot boxes for minors, Australia rates them M or higher, South Korea requires odds disclosure in set places, China requires published odds. | 18+ and shown odds cover most. Check Brazil and Korea before selling there, or leave them out at launch. |
| Friends can each stake 10 gold on the weekly race, winner takes the pot (3.1.1, 5.3). It is a contest of skill: the highest average growth per game week wins, money bought with gold does not count, there is no draw of luck, and a pot without one clear winner is handed back. Gold can never be turned back into money. The growth figure is reported by the phone. | Keep no cash-out, ever. If App Review calls it wagering, hide the stake button where paid boxes are hidden; a server-computed score would remove the cheating route. |
| Age assurance laws in some US states and elsewhere ask apps to use the store's age signal (Declared Age Range). The game only has a confirmation. | Ask the lawyer whether it applies to an 18+ game; if so, add the Declared Age Range check. |
| The app does not track, but Google's library ships its own privacy manifest. | Check Xcode's privacy report of the archive before submitting ([privacy-answers.md](privacy-answers.md)). In AdMob, publish no IDFA explainer message. |
| Two subscription groups (Plus, Pro) allow holding both (3.1.2(b)). | Put all three subscriptions in one group in App Store Connect ([checklist.md](checklist.md)). |
| Blocking a player stops contact and hides their look listings, but their company names stay in public lists. | Accept, or filter public lists for blocked players if App Review asks. |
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
