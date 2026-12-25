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

## City life 1

Files go in `native/App/Ledger/Resources/`. Until then the screen draws what is named in the last column.

| File | Shows | Pixels | Drawn now |
|---|---|---|---|
| `art/cells/products/job_lift.jpg` | A lift with its door open in a hall, for "Your lift needs service" | 1170 x 520 | Trade picture |
| `art/cells/products/gift_flowers.jpg` | Flower bunch drawing, cut out on white | 400 x 340 | Bouquet product picture |
| `art/cells/products/gift_balloons.jpg` | Three balloons drawing, cut out on white | 400 x 340 | Star symbol |
| `art/cells/products/gift_cake.jpg` | Cake with one candle drawing, cut out on white | 400 x 340 | Celebration cake picture |
| `art/cells/products/gift_plant.jpg` | Potted plant drawing, cut out on white | 400 x 340 | Potted plant picture |
| `art/cells/premises/shop-divide-before.jpg` | Street floor with one shop, for "Change the shop" | 640 x 360 | Text card |
| `art/cells/premises/shop-divide-after.jpg` | The same street floor as two shops | 640 x 360 | Text card |
| `art/cells/premises/architect-<item id>.jpg` | One per architect style item, the building in that style | 512 x 512 | Name and price card |

## Group

Files go in `native/App/Ledger/Resources/Content/art/`. Year goals give good name, a trophy and a logo today; the trophies use existing cups, and these rewards in the approved mockup have no picture:

| File | Shows | Pixels |
|---|---|---|
| `group.sign.chain.webp` | Gold chain sign for the cafe and shop fronts, cut out, transparent | 512 x 512 |
| `group.flag.headoffice.webp` | Flag pole for the head office roof, plain cloth to take the new country's colours, transparent | 512 x 512 |
| `group.boardroom.gold.jpg` | Board room look for a reached profit goal | 1170 x 600 |
| `trophy.yeargoal.<kind>.webp` | One cup per goal: chain, country, profit, noLosers, directors, grow, cut out, transparent | 512 x 512 |
