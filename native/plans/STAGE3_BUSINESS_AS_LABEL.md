# Stage 3: business as a label, Build engine wired in

Owner rules: `PLAYER_IS_COMPANY.md` (F11 chains and franchises, Build tab section, small rules). Data model: `PLAYER_COMPANY_MODEL.md`.

## 3a. Chains become one business (branch engine/stage3-chains)
- A chain is one business that uses several buildings. Chain records as separate companies, chain branches, chain locations as companies and branch boards go; a location is a building used by the business.
- Intercompany supply, group supply rules and group entity money go.
- Franchising stays: another player runs your brand with your standards and pays royalties.
- Contract keys removed: chain and the chain-related keys.

## 3b. Build engine in the game (branch engine/stage3-build)
- Plots, construction projects, upgrades, condition, insurance and town tenants from the Property module run in the weekly simulation on Holdings buildings and plots.
- Self-managed builds use materials the player holds and builder crews hired as staff contracts; project-manager builds pay the 18 percent fee and buy their own materials.
- Factories and farms run Production lines in their buildings each week: machines and workers from Holdings, stock lots in Holdings, seasons and spoilage, town buys leftovers at 40 percent.
- Engine actions the screens will call in stage 6: buy plot, start build, hire project manager, upgrade, set rent, insure, start production, sell to town.

## 3c. Contract finish line
- Only the venture keys (own, capital, inj, ownNet, dp27) stay in `legacyKeysStillAllowed`; stage 8 removes them.
