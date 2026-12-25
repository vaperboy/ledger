# Website kit for Magnate: Business Tycoon

Everything a website builder needs for the game's site. Pictures are in `assets/`, texts in `texts/`.

## The game in plain words
Magnate: Business Tycoon is an iPhone game (iOS 18 or later), a business simulation. You start with one small business and grow it into a group of companies. Every sale, wage, loan and tax bill goes through real double-entry books, so you can see why money moves. You play in a shared online city: other players' shops, homes and buildings stand next to yours, and some companies in the city are run by the game. There are dozens of trades in 23 countries, from cafés and barbers to factories, farms, hotels and football clubs. Prices follow supply and demand. You buy land, build, rent out, flip houses, furnish a home and park your cars. Later you run a group with a board, chains of your own suppliers and landmarks funded together with other players.

It is not released yet. It is in closed testing. The site says **"Coming soon to the App Store"**, never "Download now".

Facts that may be stated: free to play, with ads; optional in-app purchases (gold, a Season Pass, plans called Magnate Plus and Magnate Pro); boxes with random contents show their odds before you buy or open them; you can play at once without an account, and Sign in with Apple joins the shared city; money in the game is made up and cannot be exchanged for real money; for players aged 18 and over. Subtitle used in the store: "Build a company, run a city".

## What the site must never say or do
- No download counts, ratings, reviews, awards, press quotes, player counts, release dates or "number one".
- No real brand names or logos, and no Apple logo or App Store badge picture: write the words.
- No trackers, analytics, cookies or advertising scripts. The privacy text says the site and the game track nobody.
- The screens in `assets/` are design pictures from development: say once, small, "Screens from development; details may change".

## Pages the game needs
| Page | Purpose |
|---|---|
| `/` | The home page: what the game is, pictures, "Coming soon to the App Store", questions and answers |
| `/privacy` | The text of `texts/privacy.html`, every sentence and contact detail unchanged |
| `/terms` | The text of `texts/terms.html`, unchanged |
| `/support` | The text of `texts/support.html`, unchanged |
| `/invite` | Works exactly like `texts/invite.html`: keep its script as it is (it reads `t`, `c` or `f` from the address and builds a `ledger://` link that opens the game). Restyle only. The game will link to `/invite?t=<code>` |
| `/delete-account` | How to delete an account: in the game, Settings, Privacy and data, Delete account; what the privacy text says is deleted; the support contact |
| `/app-ads.txt` | Plain text, exactly one line: `google.com, pub-9506760445031758, DIRECT, f08c47fec0942fa0`. It must sit at the root of the host that is used as the game's marketing address |

Addresses are written without `.html`. Links inside the texts that point to `ledger.vitoma.no` become the same page on the new site.

## Look
The owner's words: "sexy", "informative", "professional and rich, not like a cheap knock off". The icon gives the palette: deep navy, a teal horizon, warm gold. Most visitors arrive from the App Store on an iPhone, so the phone layout comes first: nothing wider than a 320 pixel screen, tap targets at least 44 pixels, fast first load.

## Pictures in `assets/`
- `icon-1024.png`, `icon-512.png`, `apple-touch-icon.png`, `favicon-32.png`, `favicon.ico`: the game's icon.
- `hero-wide.webp` (2400 wide) and `hero-tall.webp` (for phones): the city at blue hour, with calm sky in the upper third for a headline. Smaller versions end in `-sm`.
- `art-street.webp`, `art-villa.webp`, `art-industry.webp`, `art-boardroom.webp`: scenes for the sections about shops, homes, industry and the group.
- `screen-*.webp`: game screens (map, home, group, store, reveal, profile, bank, invest, market, airstay, luxury, rankings, insurance, findland, design, contract), 780 wide with `-sm` versions at 390. Their bottom bars are cropped, so heights differ: do not force them into one fixed phone frame.
- `home-*.webp`, `street-*.webp`, `factory-*.webp`, `buildings-*.webp`, `industry-*.webp`: cut-out illustrations of homes, streets and buildings, made for dark backgrounds.

All pictures belong to the game and may be used on its site.

## Texts in `texts/`
`privacy.html`, `terms.html`, `support.html` and `invite.html` are the current pages. `listing.md` is the App Store listing text and is the best source for wording.
