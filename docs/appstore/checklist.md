# App Store Connect checklist

- [ ] Put both subscriptions (`com.ledger.plus.monthly`, `com.ledger.plus.yearly`) in ONE subscription group, so a change between them replaces the old plan. Follow the steps in [purchases.md](purchases.md).
- [ ] App Privacy: enter [privacy-answers.md](privacy-answers.md). Tracking: No. Advertising identifier: No.
- [ ] AdMob, Privacy and messaging: publish the consent message, and publish no IDFA explainer message (it would ask for tracking).
- [ ] Publish the updated `docs/privacy.html` to the site.
- [ ] Apply the new migrations to the live server.
- [ ] Sandbox test with a Belgian storefront: no paid boxes, X-ray only, no selling box looks.
