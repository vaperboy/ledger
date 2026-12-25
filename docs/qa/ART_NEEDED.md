# Art needed

## Store

Files go in `native/App/Ledger/Resources/Content/art/`. Sold today, no picture yet (the tile draws a symbol):

| File | Shows | Pixels |
|---|---|---|
| `roof.copper.webp` | Copper crown roof for northern countries, cut out, transparent | 512 x 512 |
| `roof.mansard.webp` | Paris mansard roof for western countries, cut out, transparent | 512 x 512 |
| `roof.nordicslate.webp` | Old town slate roof for old European and Canadian countries, cut out, transparent | 512 x 512 |
| `roof.barrel.webp` | Sunny barrel tile roof for warm countries, cut out, transparent | 512 x 512 |
| `roof.eastasian.webp` | Eastern eaves roof for East Asian countries, cut out, transparent | 512 x 512 |
| `roof.desert.webp` | Flat desert roof for desert countries, cut out, transparent | 512 x 512 |

Box bundle cards use `offer.boxbundle.<kind>x<count>.jpg` (768 x 384). A bundle without one draws stacked boxes.

Furniture sets, garage styles and showroom interiors stay hidden: `gold_cosmetics.json` has no items of kind `homeStyle`, `garageStyle` or `showroomInterior`, so there is no asset name to make yet. Once an item exists, its picture is named after its `art` field.
