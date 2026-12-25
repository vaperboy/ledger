# App Store Connect checklist

- [ ] Put all three subscriptions (`com.ledger.plus.monthly`, `com.ledger.plus.yearly`, `com.ledger.pro.yearly`) in ONE subscription group, so an upgrade replaces the old plan instead of running beside it. Order the levels: Plus yearly and Plus monthly above Pro yearly, or as you want upgrades to go. The test file `native/App/Ledger.storekit` still has two groups.
- [ ] App Privacy: enter [privacy-answers.md](privacy-answers.md). Tracking: No. Advertising identifier: No.
- [ ] AdMob, Privacy and messaging: publish the consent message, and publish no IDFA explainer message (it would ask for tracking).
- [ ] Publish the updated `docs/privacy.html` to the site.
- [ ] Apply the new migrations to the live server.
- [ ] Sandbox test with a Belgian storefront: no paid boxes, X-ray only, no selling box looks.
