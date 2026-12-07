# Art still needed for cosmetics

Drop each file into `native/App/Ledger/Resources/Content/art/` under the exact name (any of .webp, .png or .jpg). The app picks it up on the next build; until then it draws the fallback named in each row.

## 1. Missing pictures

| Asset name | Item | Picture wanted | Drawn at | Fallback today |
|---|---|---|---|---|
| `backdrop.screen.default.tall` | Midnight (free screen background) | A deep navy night sky over a dark city of quiet office windows, soft champagne glow low on the horizon, no text | full screen, 1290 x 2796 px (9:19.5 portrait) | code-drawn dark ground with gold specks |
| `artifact.card.gold` | Ledger gold (free bank card) | Champagne-gold metal card face with a fine guilloche pattern and a small embossed L mark, no numbers or text | Home net-worth card, 768 x 480 px (1.6:1) | code-drawn gold card |

## 2. Portrait versions of the screen backgrounds

Screen backgrounds now fill the whole screen behind every page. Today they crop a 768 x 384 landscape picture, which looks soft at full height. Each needs a tall version of the same scene: 1290 x 2796 px (9:19.5 portrait), main subject in the top half, calm lower half so cards stay readable, no text.

| Asset name | Item | Picture wanted |
|---|---|---|
| `backdrop.screen.fog.tall` | Fog | A soft grey fog behind every screen. Same scene as the current picture, recomposed tall. |
| `backdrop.screen.brickloft.tall` | Brick loft | Old brick walls behind every screen. Same scene as the current picture, recomposed tall. |
| `backdrop.screen.citynight.tall` | City night | Lit streets behind every screen. Same scene as the current picture, recomposed tall. |
| `backdrop.screen.library.tall` | Library | Shelves of old ledgers behind every screen. Same scene as the current picture, recomposed tall. |
| `backdrop.screen.tradingfloor.tall` | Trading floor | A busy floor behind every screen. Same scene as the current picture, recomposed tall. |
| `backdrop.screen.dawn.tall` | Dawn | A rose dawn over the ground. Same scene as the current picture, recomposed tall. |
| `backdrop.screen.sand.tall` | Sand | Warm sand under the figures. Same scene as the current picture, recomposed tall. |
| `backdrop.screen.harbour.tall` | Harbour | A deep teal harbour behind every screen. Same scene as the current picture, recomposed tall. |
| `backdrop.screen.yachtsunset.tall` | Yacht sunset | A yacht deck at golden hour behind every screen. Same scene as the current picture, recomposed tall. |

## 3. Moving legendary items (optional)

These legendary items are marked animated. No loop files exist and the app does not play loops yet; it animates them in code instead (slow drift and light sweep for backdrops, glow pulse for flairs). If loops are made later, each should be a seamless 4 to 6 second H.264 .mp4 with the same framing as the still, named as below.

| Loop name | Item | Size |
|---|---|---|
| `avatar.body.tailcoat.anim.mp4` | Tycoon's tailcoat (outfit) | same canvas as the outfit layer |
| `avatar.body.rank.tycoon.anim.mp4` | Tycoon's crown suit (outfit) | same canvas as the outfit layer |
| `avatar.body.minkcoat.anim.mp4` | Mink-collar coat (outfit) | same canvas as the outfit layer |
| `avatar.body.lame.anim.mp4` | Gold lame dinner jacket (outfit) | same canvas as the outfit layer |
| `avatar.body.diamondtux.anim.mp4` | Diamond-studded tux (outfit) | same canvas as the outfit layer |
| `avatar.body.astronaut.anim.mp4` | Astronaut suit (outfit) | same canvas as the outfit layer |
| `avatar.hair.mohawk.anim.mp4` | Mohawk (hair) | same canvas as the outfit layer |
| `backdrop.gold.backdrop.goldhall.anim.mp4` | Gilded hall (backdrop) | 768 x 384 px (2:1) |
| `backdrop.gold.backdrop.nebula.anim.mp4` | Nebula (backdrop) | 768 x 384 px (2:1) |
| `backdrop.gold.backdrop.opera.anim.mp4` | Opera house (backdrop) | 768 x 384 px (2:1) |
| `backdrop.gold.backdrop.crystalcave.anim.mp4` | Crystal cave (backdrop) | 768 x 384 px (2:1) |
| `flair.gold.flair.sun.anim.mp4` | Rich-list sun (richListFlair) | 512 x 512 px (1:1) |
| `flair.gold.flair.diamond.anim.mp4` | Diamond (richListFlair) | 512 x 512 px (1:1) |
| `flair.gold.flair.phoenix.anim.mp4` | Phoenix (richListFlair) | 512 x 512 px (1:1) |
| `flair.gold.flair.dragon.anim.mp4` | Gold dragon (richListFlair) | 512 x 512 px (1:1) |
| `flair.gold.flair.aurora.anim.mp4` | Aurora ribbon (richListFlair) | 512 x 512 px (1:1) |
| `flair.gold.flair.galaxy.anim.mp4` | Galaxy (richListFlair) | 512 x 512 px (1:1) |
| `flair.gold.flair.vault.anim.mp4` | Vault seal (richListFlair) | 512 x 512 px (1:1) |
| `flair.gold.flair.hallofame.anim.mp4` | Hall of fame star (richListFlair) | 512 x 512 px (1:1) |
| `flair.gold.flair.founder.anim.mp4` | Founder laurel (richListFlair) | 512 x 512 px (1:1) |
| `avatar.body.neonsuit.anim.mp4` | Neon circuit suit (outfit) | same canvas as the outfit layer |
| `avatar.body.gildedmail.anim.mp4` | Gilded armour coat (outfit) | same canvas as the outfit layer |
| `avatar.body.holotrench.anim.mp4` | Hologram trench (outfit) | same canvas as the outfit layer |
| `avatar.body.smokecape.anim.mp4` | Smoke-silk cape (outfit) | same canvas as the outfit layer |
| `avatar.body.sunburst.anim.mp4` | Sunburst robe (outfit) | same canvas as the outfit layer |
| `backdrop.gold.backdrop.neonstreet.anim.mp4` | Neon night street (backdrop) | 768 x 384 px (2:1) |
| `backdrop.gold.backdrop.observatory.anim.mp4` | Starlit observatory (backdrop) | 768 x 384 px (2:1) |
| `flair.gold.flair.neonhalo.anim.mp4` | Neon halo (richListFlair) | 512 x 512 px (1:1) |
| `flair.gold.flair.smokering.anim.mp4` | Smoke ring (richListFlair) | 512 x 512 px (1:1) |
| `artifact.card.p.glass.anim.mp4` | Glass (bankCard) | 768 x 480 px (1.6:1) |

## Not needed

- Every other store, box, season-pass and collection cosmetic has a picture: 139 backdrops, 91 flairs, 7 trade plates, 4 save slots, 12 bank cards, 257 outfits, 18 hair styles, 24 faces, 43 cards, 24 artifacts, 5 collection pictures and every box. Screen backgrounds and bank cards looked empty in the Store only because the app did not follow their `art` name; that is fixed in code.
- Skin tones are colour swatches by design.
- Name plates, frames (themes) and profile icons are retired and refunded; they are not shown anywhere.
