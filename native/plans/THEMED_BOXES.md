# Themed boxes: loot lists for approval

Plan only. No code or data was changed. Status: waiting for the owner.

## What is there today

- 18 box pictures exist (`box.theme.*`). No themed box is in `boxes.json`.
- Only `spring` is already in `item_themes.json` (plus spring cards). The other 17 theme ids are new entries (id and name only).
- Today a box ignores themes when it picks a cosmetic: it takes any boxable item of the rolled rarity. So each themed box needs its own list of item ids (like `boxes/events.json` does for events). No catalogue item has a theme tag, so tagging items would not work; a list per box is the safe way.
- Event items are exclusive to their event, so none of them are used here.

## Rules every box below keeps

- Odds add up to 10000. Gold and cash only in common and rare rows. Cash is at most 5 percent and at most 5000.
- Average gold per box is under a tenth of the price. The biggest gold prize is under the price.
- Pity: a rare or better item is guaranteed within 10 paid boxes. Owned items are not offered again.
- Elite is the best odds of its family; the three tiers have different prices and rising epic and legendary shares.
- Belgium and the Netherlands: every themed box is a paid box, so it is closed there like the other paid boxes. Odds are shown in "Odds and rules" before purchase.
- To stay inside all of this, no themed box gets its own odds. Each reuses a proven table, the same one the three event boxes use. Only the item pool changes.

| Tier | Price | Common | Rare | Epic | Legendary | Gold and cash rows |
|---|---|---|---|---|---|---|
| Basic | 40 | 56% item | 17% item | 7% | none | 5 gold 14%, 8 gold 4%, cash 1000 2% |
| Premium | 110 | 40% item | 32% item | 13% | 4% | 6 gold 5%, 12 gold 4%, cash 2000 2% |
| Elite | 260 | 7% item | 34% item | 35% | 15% | 10 gold 3%, 20 gold 4%, cash 5000 2% |

Item odds below are the item share of its rarity row, split equally over the items of that rarity in the box. The percentages are per single box. Common and rare gold and cash rows are not repeated per theme.

Items marked "NEW art needed" do not exist yet (31 in total). Everything else is an existing outfit, backdrop, flair, trade plate or bank card, and each existing item is used in only one theme.

## Summary

| Theme | Tier | Price | Existing items | New art |
|---|---|---|---|---|
| Autumn Harvest | Basic | 40 | 7 | 0 |
| Spring Market | Basic | 40 | 6 | 0 |
| Enchanted Forest | Basic | 40 | 5 | 1 |
| Ocean Pearl | Basic | 40 | 5 | 1 |
| Desert Relic | Basic | 40 | 4 | 2 |
| Frost | Basic | 40 | 6 | 0 |
| Ember | Premium | 110 | 7 | 1 |
| Emerald Compass | Premium | 110 | 6 | 1 |
| Crimson Seal | Premium | 110 | 7 | 1 |
| Crystal | Premium | 110 | 4 | 4 |
| Steam and Brass | Premium | 110 | 6 | 1 |
| Neon Circuit | Premium | 110 | 8 | 1 |
| Ironbound | Premium | 110 | 5 | 2 |
| Jade Garden | Premium | 110 | 4 | 2 |
| Gilded Hoard | Elite | 260 | 8 | 3 |
| Royal Velvet | Elite | 260 | 7 | 3 |
| Celestial Night | Elite | 260 | 7 | 3 |
| Pirate Hoard | Elite | 260 | 4 | 5 |

Basic boxes hold no legendary, so legendary items of a Basic theme are left out.

## Loot lists

### Autumn Harvest (`autumn`) - Basic tier, 40 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Cable-knit jumper | outfit | common | 18.7% | exists |
| Rain mac | outfit | common | 18.7% | exists |
| Fleece vest | outfit | common | 18.7% | exists |
| Autumn tweed | outfit | rare | 5.7% | exists |
| Flannel shirt | outfit | rare | 5.7% | exists |
| Orchard rows | backdrop | rare | 5.7% | exists |
| Houndstooth three-piece | outfit | epic | 7.0% | exists |

Pool: common 3, rare 3, epic 1. Gold and cash rows as in the Basic table. Missing rarity: none.

### Spring Market (`spring`) - Basic tier, 40 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Greenhouse | backdrop | common | 18.7% | exists |
| Summer linen shirt | outfit | common | 18.7% | exists |
| Terrace morning | backdrop | common | 18.7% | exists |
| Rooftop garden | backdrop | rare | 8.5% | exists |
| Sparkle | flair | rare | 8.5% | exists |
| Garden in bloom | backdrop | epic | 7.0% | exists |

Pool: common 3, rare 2, epic 1. Gold and cash rows as in the Basic table. Missing rarity: none.

### Enchanted Forest (`forest`) - Basic tier, 40 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Pine forest | backdrop | common | 18.7% | exists |
| Safari vest | outfit | common | 18.7% | exists |
| Windbreaker | outfit | common | 18.7% | exists |
| Field coat | outfit | rare | 8.5% | exists |
| Corduroy jacket | outfit | rare | 8.5% | exists |
| Hollow tree backdrop | backdrop | epic | 7.0% | NEW art needed |

Pool: common 3, rare 2, epic 1. Gold and cash rows as in the Basic table. Missing rarity: none.

### Ocean Pearl (`ocean`) - Basic tier, 40 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Harbour at dusk | backdrop | common | 18.7% | exists |
| Fog | backdrop | common | 18.7% | exists |
| Pearl shell flair | flair | common | 18.7% | NEW art needed |
| Navy peacoat | outfit | rare | 8.5% | exists |
| Lighthouse coast | backdrop | rare | 8.5% | exists |
| Marina sunset | backdrop | epic | 7.0% | exists |

Pool: common 3, rare 2, epic 1. Gold and cash rows as in the Basic table. Missing rarity: none.

### Desert Relic (`desert`) - Basic tier, 40 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Sandstone | backdrop | common | 28.0% | exists |
| Linen summer suit | outfit | common | 28.0% | exists |
| Desert noon | backdrop | rare | 8.5% | exists |
| Aviator jacket | outfit | rare | 8.5% | exists |
| Oasis palace backdrop | backdrop | epic | 3.5% | NEW art needed |
| Scarab flair | flair | epic | 3.5% | NEW art needed |

Pool: common 2, rare 2, epic 2. Gold and cash rows as in the Basic table. Missing rarity: none.

### Frost (`frost`) - Basic tier, 40 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Winter parka | outfit | common | 28.0% | exists |
| Paper white | backdrop | common | 28.0% | exists |
| Snow peaks | backdrop | rare | 8.5% | exists |
| Ski jacket | outfit | rare | 8.5% | exists |
| Aurora | backdrop | epic | 3.5% | exists |
| Holiday sweater | outfit | epic | 3.5% | exists |

Pool: common 2, rare 2, epic 2. Gold and cash rows as in the Basic table. Missing rarity: none.

### Ember (`ember`) - Premium tier, 110 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Charcoal two-piece | outfit | common | 13.3% | exists |
| Slate wall | backdrop | common | 13.3% | exists |
| Concrete studio | backdrop | common | 13.3% | exists |
| Leather jacket | outfit | rare | 16.0% | exists |
| Smouldering coal flair | flair | rare | 16.0% | NEW art needed |
| Ember | flair | epic | 6.5% | exists |
| Racing suit | outfit | epic | 6.5% | exists |
| Phoenix | flair | legendary | 4.0% | exists |

Pool: common 3, rare 2, epic 2, legendary 1. Gold and cash rows as in the Premium table. Missing rarity: none.

### Emerald Compass (`emerald`) - Premium tier, 110 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Forest | bank card | common | 20.0% | exists |
| Grey flannel | outfit | common | 20.0% | exists |
| Vineyard hills | backdrop | rare | 16.0% | exists |
| Pilot jacket | outfit | rare | 16.0% | exists |
| Emerald velvet | outfit | epic | 6.5% | exists |
| Glass tower lobby | backdrop | epic | 6.5% | exists |
| Compass flair | flair | legendary | 4.0% | NEW art needed |

Pool: common 2, rare 2, epic 2, legendary 1. Gold and cash rows as in the Premium table. Missing rarity: none.

### Crimson Seal (`crimson`) - Premium tier, 110 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Burgundy | bank card | common | 20.0% | exists |
| Oxford shirt | outfit | common | 20.0% | exists |
| Power red blazer | outfit | rare | 10.7% | exists |
| Quill | flair | rare | 10.7% | exists |
| Plum | backdrop | rare | 10.7% | exists |
| Rose dinner jacket | outfit | epic | 6.5% | exists |
| Signet ring | flair | epic | 6.5% | exists |
| Wax seal flair | flair | legendary | 4.0% | NEW art needed |

Pool: common 2, rare 3, epic 2, legendary 1. Gold and cash rows as in the Premium table. Missing rarity: none.

### Crystal (`crystal`) - Premium tier, 110 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Quartz shard flair | flair | common | 20.0% | NEW art needed |
| Prism backdrop | backdrop | common | 20.0% | NEW art needed |
| Rain on glass | backdrop | rare | 16.0% | exists |
| Amethyst suit | outfit | rare | 16.0% | NEW art needed |
| Opera foyer | backdrop | epic | 6.5% | exists |
| Facet flair | flair | epic | 6.5% | NEW art needed |
| Glass | bank card | legendary | 2.0% | exists |
| Crystal cave | backdrop | legendary | 2.0% | exists |

Pool: common 2, rare 2, epic 2, legendary 2. Gold and cash rows as in the Premium table. Missing rarity: none.

### Steam and Brass (`steampunk`) - Premium tier, 110 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Lab coat | outfit | common | 20.0% | exists |
| Brick loft | backdrop | common | 20.0% | exists |
| Bronze bull | flair | rare | 16.0% | exists |
| Herringbone blazer | outfit | rare | 16.0% | exists |
| Tycoon monocle | flair | epic | 6.5% | exists |
| Ticker tape | flair | epic | 6.5% | exists |
| Brass gear coat | outfit | legendary | 4.0% | NEW art needed |

Pool: common 2, rare 2, epic 2, legendary 1. Gold and cash rows as in the Premium table. Missing rarity: none.

### Neon Circuit (`neon`) - Premium tier, 110 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Track jacket | outfit | common | 20.0% | exists |
| Bomber jacket | outfit | common | 20.0% | exists |
| City at night | backdrop | rare | 16.0% | exists |
| Circuit sneaker flair | flair | rare | 16.0% | NEW art needed |
| Lightning | flair | epic | 6.5% | exists |
| Skyline penthouse | backdrop | epic | 6.5% | exists |
| Neon circuit suit | outfit | legendary | 1.3% | exists |
| Neon night street | backdrop | legendary | 1.3% | exists |
| Neon halo | flair | legendary | 1.3% | exists |

Pool: common 2, rare 2, epic 2, legendary 3. Gold and cash rows as in the Premium table. Missing rarity: none.

### Ironbound (`ironbound`) - Premium tier, 110 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Bookshelf wall | backdrop | common | 20.0% | exists |
| Iron-studded coat | outfit | common | 20.0% | NEW art needed |
| Navy pinstripe | outfit | rare | 16.0% | exists |
| Chain-link flair | flair | rare | 16.0% | NEW art needed |
| Vault door | backdrop | epic | 6.5% | exists |
| Boardroom black | outfit | epic | 6.5% | exists |
| Vault seal | flair | legendary | 4.0% | exists |

Pool: common 2, rare 2, epic 2, legendary 1. Gold and cash rows as in the Premium table. Missing rarity: none.

### Jade Garden (`jade`) - Premium tier, 110 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Cafe terrace | backdrop | common | 20.0% | exists |
| Jade fan flair | flair | common | 20.0% | NEW art needed |
| Silk robe | outfit | rare | 32.0% | exists |
| Silk wrap suit | outfit | epic | 6.5% | exists |
| Jade pavilion backdrop | backdrop | epic | 6.5% | NEW art needed |
| Gold dragon | flair | legendary | 4.0% | exists |

Pool: common 2, rare 1, epic 2, legendary 1. Gold and cash rows as in the Premium table. Missing rarity: none.

### Gilded Hoard (`gilded`) - Elite tier, 260 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Gilt vest | outfit | common | 7.0% | NEW art needed |
| Rich-list laurel | flair | rare | 17.0% | exists |
| Copper | bank card | rare | 17.0% | exists |
| Gold laurel | flair | epic | 8.8% | exists |
| Coin rain | flair | epic | 8.8% | exists |
| Crown | flair | epic | 8.8% | exists |
| Gilded trophy backdrop | backdrop | epic | 8.8% | NEW art needed |
| Gilded hall | backdrop | legendary | 3.8% | exists |
| Gilded armour coat | outfit | legendary | 3.8% | exists |
| Gold lame dinner jacket | outfit | legendary | 3.8% | exists |
| Golden idol flair | flair | legendary | 3.8% | NEW art needed |

Pool: common 1, rare 2, epic 4, legendary 4. Gold and cash rows as in the Elite table. Missing rarity: none.

### Royal Velvet (`royal`) - Elite tier, 260 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Velvet cushion flair | flair | common | 7.0% | NEW art needed |
| Pennant | flair | rare | 34.0% | exists |
| Velvet smoking jacket | outfit | epic | 8.8% | exists |
| Marble atrium | backdrop | epic | 8.8% | exists |
| Rose trade plate | trade plate | epic | 8.8% | exists |
| Throne room backdrop | backdrop | epic | 8.8% | NEW art needed |
| Opera house | backdrop | legendary | 3.8% | exists |
| Mink-collar coat | outfit | legendary | 3.8% | exists |
| Diamond-studded tux | outfit | legendary | 3.8% | exists |
| Royal sceptre flair | flair | legendary | 3.8% | NEW art needed |

Pool: common 1, rare 1, epic 4, legendary 4. Gold and cash rows as in the Elite table. Missing rarity: none.

### Celestial Night (`celestial`) - Elite tier, 260 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Crescent moon flair | flair | common | 7.0% | NEW art needed |
| Library | app screen | rare | 17.0% | exists |
| Star chart backdrop | backdrop | rare | 17.0% | NEW art needed |
| Comet | flair | epic | 11.7% | exists |
| Midnight evening suit | outfit | epic | 11.7% | exists |
| Zodiac coat | outfit | epic | 11.7% | NEW art needed |
| Nebula | backdrop | legendary | 3.8% | exists |
| Starlit observatory | backdrop | legendary | 3.8% | exists |
| Galaxy | flair | legendary | 3.8% | exists |
| Astronaut suit | outfit | legendary | 3.8% | exists |

Pool: common 1, rare 2, epic 3, legendary 4. Gold and cash rows as in the Elite table. Missing rarity: none.

### Pirate Hoard (`pirate`) - Elite tier, 260 gold

| Item | Type | Rarity | Odds per box | Art |
|---|---|---|---|---|
| Bandana and vest | outfit | common | 7.0% | NEW art needed |
| Captain's coat | outfit | rare | 11.3% | exists |
| Yacht deck | backdrop | rare | 11.3% | exists |
| Cutlass flair | flair | rare | 11.3% | NEW art needed |
| Pirate frock | outfit | epic | 11.7% | exists |
| Cavalry coat | outfit | epic | 11.7% | exists |
| Treasure cove backdrop | backdrop | epic | 11.7% | NEW art needed |
| Jolly Roger flair | flair | legendary | 7.5% | NEW art needed |
| Skull-keyed chest backdrop | backdrop | legendary | 7.5% | NEW art needed |

Pool: common 1, rare 3, epic 3, legendary 2. Gold and cash rows as in the Elite table. Missing rarity: none.

## Weak matches to know about

Some existing items fit by mood, not by name: Houndstooth three-piece (Autumn), Linen summer suit (Desert), Glass tower lobby (Emerald), Opera foyer (Crystal), Bookshelf wall (Ironbound), Cafe terrace (Jade). Swap them for new art if you want a tighter fit.

## Engine work this needs later (not done)

- 17 new ids and names in `item_themes.json`.
- 18 new box entries in `boxes.json` and 18 prices in `prices.json`.
- A per-box item list, and a rule for the pool: today the box code only knows the 12 fixed box ids and picks from the whole boxable catalogue.
- Update GoldBoxesTests: the test that every paid box belongs to one family (basic, premium, elite) must know the themed boxes; fairness, pity, odds-add-up and disclosure tests already cover any box once it exists.
- Region closure for Belgium and the Netherlands must include the new boxes.

## Questions for the owner

1. How many tiers per theme?
   - A (recommended): one tier per theme, as listed above (6 Basic, 8 Premium, 4 Elite). 18 boxes, simple shelf.
   - B: all three tiers for every theme (54 boxes). Needs far more items and art.
   - C: only the 4 Elite and 8 Premium themes now, Basic ones later.
2. Prices?
   - A (recommended): 40, 110, 260 gold, the same as the event boxes, so the proven odds and fairness tests apply as they are.
   - B: 25, 75, 200 gold, the same as the normal boxes. Cheaper, but then themed boxes would be cheaper than event boxes with the same odds.
3. Are themed items exclusive to their box?
   - A (recommended): no. The items stay in the normal shop and normal boxes too (they are store items now). The themed box is a way to aim for a look. Nothing in the shop changes.
   - B: yes, remove them from the shop and normal boxes. This makes the themes feel special but changes what players can buy today.
4. What happens when a player owns every item of a rarity in a theme box?
   - A (recommended): that roll gives an item from the normal box pool of the same rarity. No gold back, so fairness stays intact.
   - B: the roll gives an artifact of the same rarity (what the code does now when a pool is empty).
5. Missing art: the 31 new pieces.
   - A (recommended): start with the 10 themes that need 0 or 1 new piece (Autumn, Spring, Frost, Forest, Ocean, Ember, Emerald, Crimson, Steam, Neon). Launch those first, then add the rest as art is made.
   - B: make all 31 first, then launch all 18 together.
   - C: swap the new pieces for existing items now, even if the match is weaker, so everything launches at once.
