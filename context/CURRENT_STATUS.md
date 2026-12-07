# Current status

Updated 2026-12-07.

- Main branch: `claude/sleepy-albattani-bibb6n` at b1b26b9b. Last player build: TestFlight 15 (2aeb4d88).
- Next build: 16, once every open branch below is integrated and level 3 is green.
- Integration branch: `night/integ` (owner: integration agent). Holds access, navanim, productart, dashboard, cards, cosmetics.
- Server migrations not yet deployed: 0089, 0090 (main); 0093 (night/supply); 0095 (night/access).
- Owner actions pending: deploy migrations; run `supabase/admin/2026-12-reset.sql` by hand (night/access); store_testers SQL; check_live.sql for 0067–0088; deploy edge functions admob-ssv and send-push; Vault secrets `ledger_push_url`, `ledger_service_key`; AdMob SSV callback; App Review ATT video.
- Open question for the owner: pay out unclaimed bonus-track rewards at season end?
