# Still to do

## Engine
- Supply is billed on the server's real-time market week (Monday UTC), not per game week of each company.
- XP farming: repeated small loans still feed Season and ladder XP; needs a cap or cooldown.
- Playtest thresholds (bot invariants) and Ladder tuning are unverified; the long balance probes are skipped in CI.
- Engine actions with no screen yet: location proposals and premises-move offers from managers, supplier stop and contract end for player suppliers, supplier delivery record and block, executive courses and office-role results, performance-analyst auto switch, own adviser firms, accountant choices, rebrand cost, draft-invoice send, bid preview, customer discount end, dealer policies, staff perk cover and story, market competitors and city profile, start estimate, government admin list.
- Engine reads tested but not used by any screen: exchange order, listing and dividend previews, setup funding, sourcing contracts, team search.
- Gold purchases and bundles in the Store are a mock.

## UI/UX
- Expand abroad, Insurance, Atlas and Weather have no fallback when the week data is missing (first week, new company).
- The Country app stays hidden until the player is a level away from unlocking it.
- Accountant leaderboard and rating: the server call for rating a hire exists in the client, no screen uses it.
- Block list: the client call exists, no screen shows blocked players.
- Sign out in Settings only pauses the online session until the next launch or "Go online"; the anonymous server account stays in the Keychain, so a lost session means a new empty account.
- UI feature tours and popup screenshots run only by hand (workflow `native-tours`, `native-ios` screenshot job); keep them in step with new screens.
- English text only; no localisation files.

## Assets
- Pictures: categories without a picture still fall back to code-drawn emblems (EmblemView).
- Photos exist only for AirStay (offices, shops, stores) and TechPro (van, pickup, car, premium); other outside apps have none.
- App icon is a placeholder; no store screenshots.
- Sounds: the .caf cues MBSound plays (named in `MBSoundCue.fileName`) are not in Resources/Sounds yet; each ships only after the owner approves it in the gallery.

## Server
- Sign-in buttons follow the server's provider settings: Apple shows once the Apple provider is on (client id `com.matasdovyda.ledger`), Google only when its provider is on as well. Manual linking and anonymous sign-ins must stay on, and `ledger://auth-callback` must be a redirect URL for Google. Sign in with Apple needs the capability on the App ID.
- `0033_account_delete.sql` (deletion settles open deals first, full data export) must be applied.
- Migrations 0001 to 0021 are applied to the live project; `0022_anonymous_players.sql` (anonymous players may create a profile and read their status), `0023_fake_players_supply_notices.sql` and `0024_friend_race.sql` (friend race, shared goal, gifts and pass notices; the friend screens stay empty and gifts fail until it is applied) must be applied by SQL until the `SUPABASE_DB_PASSWORD` repository secret is set (the workflow also reads `SUPABASE_ACCESS_TOKEN`).
- The `invite` edge function needs deploying.
- TestFlight upload needs the App Store Connect secrets (`APPLE_TEAM_ID`, `IOS_BUNDLE_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64`).

## Assets to draw
- 30 event paintings (moment.*), generated after the owner confirms the cost; nothing else is planned.
