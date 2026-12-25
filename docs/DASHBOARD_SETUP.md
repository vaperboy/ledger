# Private dashboard: hosting steps

Files: `docs/dashboard/` (static, no build). It shows the admin summaries to an account listed in `public.admins`, the same account the in-app Admin app uses. It changes nothing on the server.

## Once
1. Server: the migration `0177_analytics.sql` must be applied (the `supabase-migrate` workflow applies every pending migration). Until then the page says which function is missing.
2. Website: upload the six files in `docs/dashboard/` to `magnate.mdpartner.no/dashboard/`, next to the privacy and support pages. HTTPS only.
3. Supabase, Authentication, URL Configuration, Redirect URLs: add `https://magnate.mdpartner.no/dashboard/` (with the slash). Leave the Site URL as it is.
4. Apple web sign-in (the app's own sign-in does not cover a browser):
   - Apple Developer, Identifiers: add a Services ID, turn on Sign in with Apple, choose the game's App ID as the primary App ID (this keeps it the same account).
   - Domain `ktcjbitrwuieuxthrqhu.supabase.co`, return URL `https://ktcjbitrwuieuxthrqhu.supabase.co/auth/v1/callback`.
   - Keys: create a Sign in with Apple key (.p8) and make the client secret from it (Supabase's Apple provider guide has the generator).
   - Supabase, Authentication, Providers, Apple: Client IDs = the Services ID first, then the app's bundle id (keep it, or the app's sign-in breaks); paste the secret.
5. Only if the admin account signs in with Google instead: step 3 is enough.

## Later
- The Apple client secret expires after at most 6 months: make a new one and paste it in.
- Open `https://magnate.mdpartner.no/dashboard/` on any device and sign in. The sign-in lasts until the tab is closed.
- Refused with your own account: the browser sign-in reached a different account than the game. Check step 4's primary App ID.
- Anyone can reach the sign-in screen; a stranger who signs in gets an empty account and a refusal.
- If your host allows headers, add `X-Frame-Options: DENY` and `X-Robots-Tag: noindex`.
- After a change to the page: `node native/tools/dashboard/check.js` (Playwright, all server calls are intercepted), then upload again.
