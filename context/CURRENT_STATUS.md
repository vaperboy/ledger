# Current status

Updated 2026-12-08.

- Main branch: `claude/sleepy-albattani-bibb6n` at 3d95fe45 (night/integ merged: access, navanim, productart, dashboard, cards, cosmetics, dayturn, home, supply, boxes, personas, Liquid Glass, Companies tab). Build 16 sent to TestFlight (run 47974278459).
- Shipped with the accessibility audit red by owner decision (contrast issues now mapped on 32 screens).
- Known open: C01 header band over the company tab strip; Profile/Records title wraps; HomeView uses EquippedBackground instead of MBGround; migration 0096 redefines desk_inbox() after 0093 (SQL tests not run).
- Server migrations not yet deployed: 0089, 0090, 0093, 0095, 0096.
- Owner actions pending: deploy migrations; run `supabase/admin/2026-12-reset.sql` by hand (night/access); store_testers SQL; check_live.sql for 0067–0088; deploy edge functions admob-ssv and send-push; Vault secrets `ledger_push_url`, `ledger_service_key`; AdMob SSV callback; App Review ATT video.
- Open question for the owner: pay out unclaimed bonus-track rewards at season end?
