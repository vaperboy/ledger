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

## Paid products (D111)

Files go in `native/App/Ledger/Resources/Content/art/`. Each piece stays out of the game until its picture is in and `"artReady": false` is taken off its line in `gold_cosmetics.json`. The server already records it for whoever bought the product.

| File | Shows | Pixels |
|---|---|---|
| `flair.starter.webp` | Small ribbon or opening-day rosette beside the player's name, cut out, transparent (the Starter Pack look, `gold.flair.starter`) | 512 x 512 |
| `roof.founder.webp` | Founder's building style: a gilded roof, cut out, transparent (`gold.style.founder`) | 512 x 512 |
| `artifact.card.c.founder.jpg` | Founder bank card face, black and gold, no real bank name or logo (`card.founder`) | 768 x 480 |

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

## City life 2

Files go in `native/App/Ledger/Resources/Content/art/`. Each screen works today with the stand-in named.

| File | Shows | Pixels | Stand-in today |
|---|---|---|---|
| `landmark.bridge.webp` | Stone road bridge, isometric, cut out, transparent | 768 x 512 | road bridge tile from the map |
| `landmark.airport.webp` | Airport terminal with one plane, isometric, cut out, transparent | 768 x 512 | hangar building |
| `sponsor.header.jpg` | Small shop front with plants, soft light, fades into dark at the bottom | 1170 x 720 | no picture |
## Homes
Files go in `native/App/Ledger/Resources/Content/art/` as `.webp`. The app loads them by the name below; nothing else is needed.
### Flip pictures (48)
Each is made from the existing listing photo of the same home: same house, camera, crop and light. `worn` is the run-down house before the work (peeling paint, damaged roof, overgrown garden, dirty windows). `work` is the same house half way through (scaffolding, building materials, a skip, fresh paint on one side). Until a picture exists the app shows the listing photo with its colours dulled.
| File | Shows | Made from | Pixels |
| `home.europe.1.photo.worn.webp` | Run-down Brick townhouse | `home.europe.1.photo.webp` | 800 x 799 |
| `home.europe.1.photo.work.webp` | Mid-work Brick townhouse | `home.europe.1.photo.webp` | 800 x 799 |
| `home.europe.2.photo.worn.webp` | Run-down Bay window house | `home.europe.2.photo.webp` | 794 x 800 |
| `home.europe.2.photo.work.webp` | Mid-work Bay window house | `home.europe.2.photo.webp` | 794 x 800 |
| `home.europe.3.photo.worn.webp` | Run-down Round tower house | `home.europe.3.photo.webp` | 800 x 799 |
| `home.europe.3.photo.work.webp` | Mid-work Round tower house | `home.europe.3.photo.webp` | 800 x 799 |
| `home.europe.4.photo.worn.webp` | Run-down Georgian house | `home.europe.4.photo.webp` | 800 x 799 |
| `home.europe.4.photo.work.webp` | Mid-work Georgian house | `home.europe.4.photo.webp` | 800 x 799 |
| `home.europe.5.photo.worn.webp` | Run-down French manor | `home.europe.5.photo.webp` | 794 x 800 |
| `home.europe.5.photo.work.webp` | Mid-work French manor | `home.europe.5.photo.webp` | 794 x 800 |
| `home.europe.6.photo.worn.webp` | Run-down Stone farmhouse | `home.europe.6.photo.webp` | 800 x 799 |
| `home.europe.6.photo.work.webp` | Mid-work Stone farmhouse | `home.europe.6.photo.webp` | 800 x 799 |
| `home.nordic.1.photo.worn.webp` | Run-down Fishing cottage | `home.nordic.1.photo.webp` | 800 x 800 |
| `home.nordic.1.photo.work.webp` | Mid-work Fishing cottage | `home.nordic.1.photo.webp` | 800 x 800 |
| `home.nordic.2.photo.worn.webp` | Run-down Red wooden house | `home.nordic.2.photo.webp` | 798 x 800 |
| `home.nordic.2.photo.work.webp` | Mid-work Red wooden house | `home.nordic.2.photo.webp` | 798 x 800 |
| `home.nordic.3.photo.worn.webp` | Run-down Hillside house | `home.nordic.3.photo.webp` | 796 x 800 |
| `home.nordic.3.photo.work.webp` | Mid-work Hillside house | `home.nordic.3.photo.webp` | 796 x 800 |
| `home.nordic.4.photo.worn.webp` | Run-down Dark timber villa | `home.nordic.4.photo.webp` | 797 x 800 |
| `home.nordic.4.photo.work.webp` | Mid-work Dark timber villa | `home.nordic.4.photo.webp` | 797 x 800 |
| `home.nordic.5.photo.worn.webp` | Run-down Fjord villa | `home.nordic.5.photo.webp` | 798 x 800 |
| `home.nordic.5.photo.work.webp` | Mid-work Fjord villa | `home.nordic.5.photo.webp` | 798 x 800 |
| `home.nordic.6.photo.worn.webp` | Run-down Tower villa | `home.nordic.6.photo.webp` | 796 x 800 |
| `home.nordic.6.photo.work.webp` | Mid-work Tower villa | `home.nordic.6.photo.webp` | 796 x 800 |
| `home.usa.1.photo.worn.webp` | Run-down Old porch house | `home.usa.1.photo.webp` | 800 x 796 |
| `home.usa.1.photo.work.webp` | Mid-work Old porch house | `home.usa.1.photo.webp` | 800 x 796 |
| `home.usa.2.photo.worn.webp` | Run-down Brick ranch house | `home.usa.2.photo.webp` | 800 x 799 |
| `home.usa.2.photo.work.webp` | Mid-work Brick ranch house | `home.usa.2.photo.webp` | 800 x 799 |
| `home.usa.3.photo.worn.webp` | Run-down Victorian house | `home.usa.3.photo.webp` | 800 x 796 |
| `home.usa.3.photo.work.webp` | Mid-work Victorian house | `home.usa.3.photo.webp` | 800 x 796 |
| `home.usa.4.photo.worn.webp` | Run-down Craftsman house | `home.usa.4.photo.webp` | 795 x 800 |
| `home.usa.4.photo.work.webp` | Mid-work Craftsman house | `home.usa.4.photo.webp` | 795 x 800 |
| `home.usa.5.photo.worn.webp` | Run-down Stone mansion | `home.usa.5.photo.webp` | 792 x 800 |
| `home.usa.5.photo.work.webp` | Mid-work Stone mansion | `home.usa.5.photo.webp` | 792 x 800 |
| `home.usa.6.photo.worn.webp` | Run-down Desert villa | `home.usa.6.photo.webp` | 795 x 800 |
| `home.usa.6.photo.work.webp` | Mid-work Desert villa | `home.usa.6.photo.webp` | 795 x 800 |
| `home.warm.1.photo.worn.webp` | Run-down Whitewashed cottage | `home.warm.1.photo.webp` | 798 x 800 |
| `home.warm.1.photo.work.webp` | Mid-work Whitewashed cottage | `home.warm.1.photo.webp` | 798 x 800 |
| `home.warm.2.photo.worn.webp` | Run-down Arcade bungalow | `home.warm.2.photo.webp` | 798 x 800 |
| `home.warm.2.photo.work.webp` | Mid-work Arcade bungalow | `home.warm.2.photo.webp` | 798 x 800 |
| `home.warm.3.photo.worn.webp` | Run-down Roof terrace house | `home.warm.3.photo.webp` | 799 x 800 |
| `home.warm.3.photo.work.webp` | Mid-work Roof terrace house | `home.warm.3.photo.webp` | 799 x 800 |
| `home.warm.4.photo.worn.webp` | Run-down Garden pavilions | `home.warm.4.photo.webp` | 798 x 800 |
| `home.warm.4.photo.work.webp` | Mid-work Garden pavilions | `home.warm.4.photo.webp` | 798 x 800 |
| `home.warm.5.photo.worn.webp` | Run-down Cove villa | `home.warm.5.photo.webp` | 800 x 800 |
| `home.warm.5.photo.work.webp` | Mid-work Cove villa | `home.warm.5.photo.webp` | 800 x 800 |
| `home.warm.6.photo.worn.webp` | Run-down Courtyard riad | `home.warm.6.photo.webp` | 799 x 800 |
| `home.warm.6.photo.work.webp` | Mid-work Courtyard riad | `home.warm.6.photo.webp` | 799 x 800 |
### Floor, wall and light choices (224)
Each is a transparent layer, the same pixel size as its room picture, drawn on top of it: a floor file holds only the new floor (furniture and rugs cut out), a walls file only the new walls (windows, shelves, frames and furniture cut out), a light file only the light and shade. Oak, white and daylight are the room picture itself and need no file. The app offers a floor, wall or light choice in a room only when its file exists for all four furniture styles of that room; until then the choice is hidden and cannot be bought.
| File | Shows | Made from | Pixels |
| `room.living.simple.floor.tile.webp` | Tiled floor, simple living room | `room.living.simple.webp` | 1000 x 897 |
| `room.living.simple.floor.stone.webp` | Stone floor, simple living room | `room.living.simple.webp` | 1000 x 897 |
| `room.living.simple.floor.marble.webp` | Marble floor, simple living room | `room.living.simple.webp` | 1000 x 897 |
| `room.living.simple.walls.warm.webp` | Warm walls, simple living room | `room.living.simple.webp` | 1000 x 897 |
| `room.living.simple.walls.deep.webp` | Deep blue walls, simple living room | `room.living.simple.webp` | 1000 x 897 |
| `room.living.simple.walls.panel.webp` | Wood panelled walls, simple living room | `room.living.simple.webp` | 1000 x 897 |
| `room.living.simple.light.soft.webp` | Soft lamp light, simple living room | `room.living.simple.webp` | 1000 x 897 |
| `room.living.simple.light.evening.webp` | Evening light, simple living room | `room.living.simple.webp` | 1000 x 897 |
| `room.living.modern.floor.tile.webp` | Tiled floor, modern living room | `room.living.modern.webp` | 1000 x 897 |
| `room.living.modern.floor.stone.webp` | Stone floor, modern living room | `room.living.modern.webp` | 1000 x 897 |
| `room.living.modern.floor.marble.webp` | Marble floor, modern living room | `room.living.modern.webp` | 1000 x 897 |
| `room.living.modern.walls.warm.webp` | Warm walls, modern living room | `room.living.modern.webp` | 1000 x 897 |
| `room.living.modern.walls.deep.webp` | Deep blue walls, modern living room | `room.living.modern.webp` | 1000 x 897 |
| `room.living.modern.walls.panel.webp` | Wood panelled walls, modern living room | `room.living.modern.webp` | 1000 x 897 |
| `room.living.modern.light.soft.webp` | Soft lamp light, modern living room | `room.living.modern.webp` | 1000 x 897 |
| `room.living.modern.light.evening.webp` | Evening light, modern living room | `room.living.modern.webp` | 1000 x 897 |
| `room.living.classic.floor.tile.webp` | Tiled floor, classic living room | `room.living.classic.webp` | 1000 x 887 |
| `room.living.classic.floor.stone.webp` | Stone floor, classic living room | `room.living.classic.webp` | 1000 x 887 |
| `room.living.classic.floor.marble.webp` | Marble floor, classic living room | `room.living.classic.webp` | 1000 x 887 |
| `room.living.classic.walls.warm.webp` | Warm walls, classic living room | `room.living.classic.webp` | 1000 x 887 |
| `room.living.classic.walls.deep.webp` | Deep blue walls, classic living room | `room.living.classic.webp` | 1000 x 887 |
| `room.living.classic.walls.panel.webp` | Wood panelled walls, classic living room | `room.living.classic.webp` | 1000 x 887 |
| `room.living.classic.light.soft.webp` | Soft lamp light, classic living room | `room.living.classic.webp` | 1000 x 887 |
| `room.living.classic.light.evening.webp` | Evening light, classic living room | `room.living.classic.webp` | 1000 x 887 |
| `room.living.designer.floor.tile.webp` | Tiled floor, designer living room | `room.living.designer.webp` | 1000 x 882 |
| `room.living.designer.floor.stone.webp` | Stone floor, designer living room | `room.living.designer.webp` | 1000 x 882 |
| `room.living.designer.floor.marble.webp` | Marble floor, designer living room | `room.living.designer.webp` | 1000 x 882 |
| `room.living.designer.walls.warm.webp` | Warm walls, designer living room | `room.living.designer.webp` | 1000 x 882 |
| `room.living.designer.walls.deep.webp` | Deep blue walls, designer living room | `room.living.designer.webp` | 1000 x 882 |
| `room.living.designer.walls.panel.webp` | Wood panelled walls, designer living room | `room.living.designer.webp` | 1000 x 882 |
| `room.living.designer.light.soft.webp` | Soft lamp light, designer living room | `room.living.designer.webp` | 1000 x 882 |
| `room.living.designer.light.evening.webp` | Evening light, designer living room | `room.living.designer.webp` | 1000 x 882 |
| `room.kitchen.simple.floor.tile.webp` | Tiled floor, simple kitchen | `room.kitchen.simple.webp` | 1000 x 942 |
| `room.kitchen.simple.floor.stone.webp` | Stone floor, simple kitchen | `room.kitchen.simple.webp` | 1000 x 942 |
| `room.kitchen.simple.floor.marble.webp` | Marble floor, simple kitchen | `room.kitchen.simple.webp` | 1000 x 942 |
| `room.kitchen.simple.walls.warm.webp` | Warm walls, simple kitchen | `room.kitchen.simple.webp` | 1000 x 942 |
| `room.kitchen.simple.walls.deep.webp` | Deep blue walls, simple kitchen | `room.kitchen.simple.webp` | 1000 x 942 |
| `room.kitchen.simple.walls.panel.webp` | Wood panelled walls, simple kitchen | `room.kitchen.simple.webp` | 1000 x 942 |
| `room.kitchen.simple.light.soft.webp` | Soft lamp light, simple kitchen | `room.kitchen.simple.webp` | 1000 x 942 |
| `room.kitchen.simple.light.evening.webp` | Evening light, simple kitchen | `room.kitchen.simple.webp` | 1000 x 942 |
| `room.kitchen.modern.floor.tile.webp` | Tiled floor, modern kitchen | `room.kitchen.modern.webp` | 1000 x 939 |
| `room.kitchen.modern.floor.stone.webp` | Stone floor, modern kitchen | `room.kitchen.modern.webp` | 1000 x 939 |
| `room.kitchen.modern.floor.marble.webp` | Marble floor, modern kitchen | `room.kitchen.modern.webp` | 1000 x 939 |
| `room.kitchen.modern.walls.warm.webp` | Warm walls, modern kitchen | `room.kitchen.modern.webp` | 1000 x 939 |
| `room.kitchen.modern.walls.deep.webp` | Deep blue walls, modern kitchen | `room.kitchen.modern.webp` | 1000 x 939 |
| `room.kitchen.modern.walls.panel.webp` | Wood panelled walls, modern kitchen | `room.kitchen.modern.webp` | 1000 x 939 |
| `room.kitchen.modern.light.soft.webp` | Soft lamp light, modern kitchen | `room.kitchen.modern.webp` | 1000 x 939 |
| `room.kitchen.modern.light.evening.webp` | Evening light, modern kitchen | `room.kitchen.modern.webp` | 1000 x 939 |
| `room.kitchen.classic.floor.tile.webp` | Tiled floor, classic kitchen | `room.kitchen.classic.webp` | 1000 x 948 |
| `room.kitchen.classic.floor.stone.webp` | Stone floor, classic kitchen | `room.kitchen.classic.webp` | 1000 x 948 |
| `room.kitchen.classic.floor.marble.webp` | Marble floor, classic kitchen | `room.kitchen.classic.webp` | 1000 x 948 |
| `room.kitchen.classic.walls.warm.webp` | Warm walls, classic kitchen | `room.kitchen.classic.webp` | 1000 x 948 |
| `room.kitchen.classic.walls.deep.webp` | Deep blue walls, classic kitchen | `room.kitchen.classic.webp` | 1000 x 948 |
| `room.kitchen.classic.walls.panel.webp` | Wood panelled walls, classic kitchen | `room.kitchen.classic.webp` | 1000 x 948 |
| `room.kitchen.classic.light.soft.webp` | Soft lamp light, classic kitchen | `room.kitchen.classic.webp` | 1000 x 948 |
| `room.kitchen.classic.light.evening.webp` | Evening light, classic kitchen | `room.kitchen.classic.webp` | 1000 x 948 |
| `room.kitchen.designer.floor.tile.webp` | Tiled floor, designer kitchen | `room.kitchen.designer.webp` | 1000 x 939 |
| `room.kitchen.designer.floor.stone.webp` | Stone floor, designer kitchen | `room.kitchen.designer.webp` | 1000 x 939 |
| `room.kitchen.designer.floor.marble.webp` | Marble floor, designer kitchen | `room.kitchen.designer.webp` | 1000 x 939 |
| `room.kitchen.designer.walls.warm.webp` | Warm walls, designer kitchen | `room.kitchen.designer.webp` | 1000 x 939 |
| `room.kitchen.designer.walls.deep.webp` | Deep blue walls, designer kitchen | `room.kitchen.designer.webp` | 1000 x 939 |
| `room.kitchen.designer.walls.panel.webp` | Wood panelled walls, designer kitchen | `room.kitchen.designer.webp` | 1000 x 939 |
| `room.kitchen.designer.light.soft.webp` | Soft lamp light, designer kitchen | `room.kitchen.designer.webp` | 1000 x 939 |
| `room.kitchen.designer.light.evening.webp` | Evening light, designer kitchen | `room.kitchen.designer.webp` | 1000 x 939 |
| `room.bedroom.simple.floor.tile.webp` | Tiled floor, simple bedroom | `room.bedroom.simple.webp` | 1000 x 894 |
| `room.bedroom.simple.floor.stone.webp` | Stone floor, simple bedroom | `room.bedroom.simple.webp` | 1000 x 894 |
| `room.bedroom.simple.floor.marble.webp` | Marble floor, simple bedroom | `room.bedroom.simple.webp` | 1000 x 894 |
| `room.bedroom.simple.walls.warm.webp` | Warm walls, simple bedroom | `room.bedroom.simple.webp` | 1000 x 894 |
| `room.bedroom.simple.walls.deep.webp` | Deep blue walls, simple bedroom | `room.bedroom.simple.webp` | 1000 x 894 |
| `room.bedroom.simple.walls.panel.webp` | Wood panelled walls, simple bedroom | `room.bedroom.simple.webp` | 1000 x 894 |
| `room.bedroom.simple.light.soft.webp` | Soft lamp light, simple bedroom | `room.bedroom.simple.webp` | 1000 x 894 |
| `room.bedroom.simple.light.evening.webp` | Evening light, simple bedroom | `room.bedroom.simple.webp` | 1000 x 894 |
| `room.bedroom.modern.floor.tile.webp` | Tiled floor, modern bedroom | `room.bedroom.modern.webp` | 1000 x 872 |
| `room.bedroom.modern.floor.stone.webp` | Stone floor, modern bedroom | `room.bedroom.modern.webp` | 1000 x 872 |
| `room.bedroom.modern.floor.marble.webp` | Marble floor, modern bedroom | `room.bedroom.modern.webp` | 1000 x 872 |
| `room.bedroom.modern.walls.warm.webp` | Warm walls, modern bedroom | `room.bedroom.modern.webp` | 1000 x 872 |
| `room.bedroom.modern.walls.deep.webp` | Deep blue walls, modern bedroom | `room.bedroom.modern.webp` | 1000 x 872 |
| `room.bedroom.modern.walls.panel.webp` | Wood panelled walls, modern bedroom | `room.bedroom.modern.webp` | 1000 x 872 |
| `room.bedroom.modern.light.soft.webp` | Soft lamp light, modern bedroom | `room.bedroom.modern.webp` | 1000 x 872 |
| `room.bedroom.modern.light.evening.webp` | Evening light, modern bedroom | `room.bedroom.modern.webp` | 1000 x 872 |
| `room.bedroom.classic.floor.tile.webp` | Tiled floor, classic bedroom | `room.bedroom.classic.webp` | 1000 x 845 |
| `room.bedroom.classic.floor.stone.webp` | Stone floor, classic bedroom | `room.bedroom.classic.webp` | 1000 x 845 |
| `room.bedroom.classic.floor.marble.webp` | Marble floor, classic bedroom | `room.bedroom.classic.webp` | 1000 x 845 |
| `room.bedroom.classic.walls.warm.webp` | Warm walls, classic bedroom | `room.bedroom.classic.webp` | 1000 x 845 |
| `room.bedroom.classic.walls.deep.webp` | Deep blue walls, classic bedroom | `room.bedroom.classic.webp` | 1000 x 845 |
| `room.bedroom.classic.walls.panel.webp` | Wood panelled walls, classic bedroom | `room.bedroom.classic.webp` | 1000 x 845 |
| `room.bedroom.classic.light.soft.webp` | Soft lamp light, classic bedroom | `room.bedroom.classic.webp` | 1000 x 845 |
| `room.bedroom.classic.light.evening.webp` | Evening light, classic bedroom | `room.bedroom.classic.webp` | 1000 x 845 |
| `room.bedroom.designer.floor.tile.webp` | Tiled floor, designer bedroom | `room.bedroom.designer.webp` | 1000 x 841 |
| `room.bedroom.designer.floor.stone.webp` | Stone floor, designer bedroom | `room.bedroom.designer.webp` | 1000 x 841 |
| `room.bedroom.designer.floor.marble.webp` | Marble floor, designer bedroom | `room.bedroom.designer.webp` | 1000 x 841 |
| `room.bedroom.designer.walls.warm.webp` | Warm walls, designer bedroom | `room.bedroom.designer.webp` | 1000 x 841 |
| `room.bedroom.designer.walls.deep.webp` | Deep blue walls, designer bedroom | `room.bedroom.designer.webp` | 1000 x 841 |
| `room.bedroom.designer.walls.panel.webp` | Wood panelled walls, designer bedroom | `room.bedroom.designer.webp` | 1000 x 841 |
| `room.bedroom.designer.light.soft.webp` | Soft lamp light, designer bedroom | `room.bedroom.designer.webp` | 1000 x 841 |
| `room.bedroom.designer.light.evening.webp` | Evening light, designer bedroom | `room.bedroom.designer.webp` | 1000 x 841 |
| `room.office.simple.floor.tile.webp` | Tiled floor, simple study | `room.office.simple.webp` | 1000 x 968 |
| `room.office.simple.floor.stone.webp` | Stone floor, simple study | `room.office.simple.webp` | 1000 x 968 |
| `room.office.simple.floor.marble.webp` | Marble floor, simple study | `room.office.simple.webp` | 1000 x 968 |
| `room.office.simple.walls.warm.webp` | Warm walls, simple study | `room.office.simple.webp` | 1000 x 968 |
| `room.office.simple.walls.deep.webp` | Deep blue walls, simple study | `room.office.simple.webp` | 1000 x 968 |
| `room.office.simple.walls.panel.webp` | Wood panelled walls, simple study | `room.office.simple.webp` | 1000 x 968 |
| `room.office.simple.light.soft.webp` | Soft lamp light, simple study | `room.office.simple.webp` | 1000 x 968 |
| `room.office.simple.light.evening.webp` | Evening light, simple study | `room.office.simple.webp` | 1000 x 968 |
| `room.office.modern.floor.tile.webp` | Tiled floor, modern study | `room.office.modern.webp` | 1000 x 966 |
| `room.office.modern.floor.stone.webp` | Stone floor, modern study | `room.office.modern.webp` | 1000 x 966 |
| `room.office.modern.floor.marble.webp` | Marble floor, modern study | `room.office.modern.webp` | 1000 x 966 |
| `room.office.modern.walls.warm.webp` | Warm walls, modern study | `room.office.modern.webp` | 1000 x 966 |
| `room.office.modern.walls.deep.webp` | Deep blue walls, modern study | `room.office.modern.webp` | 1000 x 966 |
| `room.office.modern.walls.panel.webp` | Wood panelled walls, modern study | `room.office.modern.webp` | 1000 x 966 |
| `room.office.modern.light.soft.webp` | Soft lamp light, modern study | `room.office.modern.webp` | 1000 x 966 |
| `room.office.modern.light.evening.webp` | Evening light, modern study | `room.office.modern.webp` | 1000 x 966 |
| `room.office.classic.floor.tile.webp` | Tiled floor, classic study | `room.office.classic.webp` | 1000 x 962 |
| `room.office.classic.floor.stone.webp` | Stone floor, classic study | `room.office.classic.webp` | 1000 x 962 |
| `room.office.classic.floor.marble.webp` | Marble floor, classic study | `room.office.classic.webp` | 1000 x 962 |
| `room.office.classic.walls.warm.webp` | Warm walls, classic study | `room.office.classic.webp` | 1000 x 962 |
| `room.office.classic.walls.deep.webp` | Deep blue walls, classic study | `room.office.classic.webp` | 1000 x 962 |
| `room.office.classic.walls.panel.webp` | Wood panelled walls, classic study | `room.office.classic.webp` | 1000 x 962 |
| `room.office.classic.light.soft.webp` | Soft lamp light, classic study | `room.office.classic.webp` | 1000 x 962 |
| `room.office.classic.light.evening.webp` | Evening light, classic study | `room.office.classic.webp` | 1000 x 962 |
| `room.office.designer.floor.tile.webp` | Tiled floor, designer study | `room.office.designer.webp` | 1000 x 962 |
| `room.office.designer.floor.stone.webp` | Stone floor, designer study | `room.office.designer.webp` | 1000 x 962 |
| `room.office.designer.floor.marble.webp` | Marble floor, designer study | `room.office.designer.webp` | 1000 x 962 |
| `room.office.designer.walls.warm.webp` | Warm walls, designer study | `room.office.designer.webp` | 1000 x 962 |
| `room.office.designer.walls.deep.webp` | Deep blue walls, designer study | `room.office.designer.webp` | 1000 x 962 |
| `room.office.designer.walls.panel.webp` | Wood panelled walls, designer study | `room.office.designer.webp` | 1000 x 962 |
| `room.office.designer.light.soft.webp` | Soft lamp light, designer study | `room.office.designer.webp` | 1000 x 962 |
| `room.office.designer.light.evening.webp` | Evening light, designer study | `room.office.designer.webp` | 1000 x 962 |
| `room.gallery.simple.floor.tile.webp` | Tiled floor, simple gallery | `room.gallery.simple.webp` | 1000 x 908 |
| `room.gallery.simple.floor.stone.webp` | Stone floor, simple gallery | `room.gallery.simple.webp` | 1000 x 908 |
| `room.gallery.simple.floor.marble.webp` | Marble floor, simple gallery | `room.gallery.simple.webp` | 1000 x 908 |
| `room.gallery.simple.walls.warm.webp` | Warm walls, simple gallery | `room.gallery.simple.webp` | 1000 x 908 |
| `room.gallery.simple.walls.deep.webp` | Deep blue walls, simple gallery | `room.gallery.simple.webp` | 1000 x 908 |
| `room.gallery.simple.walls.panel.webp` | Wood panelled walls, simple gallery | `room.gallery.simple.webp` | 1000 x 908 |
| `room.gallery.simple.light.soft.webp` | Soft lamp light, simple gallery | `room.gallery.simple.webp` | 1000 x 908 |
| `room.gallery.simple.light.evening.webp` | Evening light, simple gallery | `room.gallery.simple.webp` | 1000 x 908 |
| `room.gallery.modern.floor.tile.webp` | Tiled floor, modern gallery | `room.gallery.modern.webp` | 1000 x 903 |
| `room.gallery.modern.floor.stone.webp` | Stone floor, modern gallery | `room.gallery.modern.webp` | 1000 x 903 |
| `room.gallery.modern.floor.marble.webp` | Marble floor, modern gallery | `room.gallery.modern.webp` | 1000 x 903 |
| `room.gallery.modern.walls.warm.webp` | Warm walls, modern gallery | `room.gallery.modern.webp` | 1000 x 903 |
| `room.gallery.modern.walls.deep.webp` | Deep blue walls, modern gallery | `room.gallery.modern.webp` | 1000 x 903 |
| `room.gallery.modern.walls.panel.webp` | Wood panelled walls, modern gallery | `room.gallery.modern.webp` | 1000 x 903 |
| `room.gallery.modern.light.soft.webp` | Soft lamp light, modern gallery | `room.gallery.modern.webp` | 1000 x 903 |
| `room.gallery.modern.light.evening.webp` | Evening light, modern gallery | `room.gallery.modern.webp` | 1000 x 903 |
| `room.gallery.classic.floor.tile.webp` | Tiled floor, classic gallery | `room.gallery.classic.webp` | 1000 x 933 |
| `room.gallery.classic.floor.stone.webp` | Stone floor, classic gallery | `room.gallery.classic.webp` | 1000 x 933 |
| `room.gallery.classic.floor.marble.webp` | Marble floor, classic gallery | `room.gallery.classic.webp` | 1000 x 933 |
| `room.gallery.classic.walls.warm.webp` | Warm walls, classic gallery | `room.gallery.classic.webp` | 1000 x 933 |
| `room.gallery.classic.walls.deep.webp` | Deep blue walls, classic gallery | `room.gallery.classic.webp` | 1000 x 933 |
| `room.gallery.classic.walls.panel.webp` | Wood panelled walls, classic gallery | `room.gallery.classic.webp` | 1000 x 933 |
| `room.gallery.classic.light.soft.webp` | Soft lamp light, classic gallery | `room.gallery.classic.webp` | 1000 x 933 |
| `room.gallery.classic.light.evening.webp` | Evening light, classic gallery | `room.gallery.classic.webp` | 1000 x 933 |
| `room.gallery.designer.floor.tile.webp` | Tiled floor, designer gallery | `room.gallery.designer.webp` | 1000 x 931 |
| `room.gallery.designer.floor.stone.webp` | Stone floor, designer gallery | `room.gallery.designer.webp` | 1000 x 931 |
| `room.gallery.designer.floor.marble.webp` | Marble floor, designer gallery | `room.gallery.designer.webp` | 1000 x 931 |
| `room.gallery.designer.walls.warm.webp` | Warm walls, designer gallery | `room.gallery.designer.webp` | 1000 x 931 |
| `room.gallery.designer.walls.deep.webp` | Deep blue walls, designer gallery | `room.gallery.designer.webp` | 1000 x 931 |
| `room.gallery.designer.walls.panel.webp` | Wood panelled walls, designer gallery | `room.gallery.designer.webp` | 1000 x 931 |
| `room.gallery.designer.light.soft.webp` | Soft lamp light, designer gallery | `room.gallery.designer.webp` | 1000 x 931 |
| `room.gallery.designer.light.evening.webp` | Evening light, designer gallery | `room.gallery.designer.webp` | 1000 x 931 |
| `room.cellar.simple.floor.tile.webp` | Tiled floor, simple wine cellar | `room.cellar.simple.webp` | 1000 x 946 |
| `room.cellar.simple.floor.stone.webp` | Stone floor, simple wine cellar | `room.cellar.simple.webp` | 1000 x 946 |
| `room.cellar.simple.floor.marble.webp` | Marble floor, simple wine cellar | `room.cellar.simple.webp` | 1000 x 946 |
| `room.cellar.simple.walls.warm.webp` | Warm walls, simple wine cellar | `room.cellar.simple.webp` | 1000 x 946 |
| `room.cellar.simple.walls.deep.webp` | Deep blue walls, simple wine cellar | `room.cellar.simple.webp` | 1000 x 946 |
| `room.cellar.simple.walls.panel.webp` | Wood panelled walls, simple wine cellar | `room.cellar.simple.webp` | 1000 x 946 |
| `room.cellar.simple.light.soft.webp` | Soft lamp light, simple wine cellar | `room.cellar.simple.webp` | 1000 x 946 |
| `room.cellar.simple.light.evening.webp` | Evening light, simple wine cellar | `room.cellar.simple.webp` | 1000 x 946 |
| `room.cellar.modern.floor.tile.webp` | Tiled floor, modern wine cellar | `room.cellar.modern.webp` | 1000 x 929 |
| `room.cellar.modern.floor.stone.webp` | Stone floor, modern wine cellar | `room.cellar.modern.webp` | 1000 x 929 |
| `room.cellar.modern.floor.marble.webp` | Marble floor, modern wine cellar | `room.cellar.modern.webp` | 1000 x 929 |
| `room.cellar.modern.walls.warm.webp` | Warm walls, modern wine cellar | `room.cellar.modern.webp` | 1000 x 929 |
| `room.cellar.modern.walls.deep.webp` | Deep blue walls, modern wine cellar | `room.cellar.modern.webp` | 1000 x 929 |
| `room.cellar.modern.walls.panel.webp` | Wood panelled walls, modern wine cellar | `room.cellar.modern.webp` | 1000 x 929 |
| `room.cellar.modern.light.soft.webp` | Soft lamp light, modern wine cellar | `room.cellar.modern.webp` | 1000 x 929 |
| `room.cellar.modern.light.evening.webp` | Evening light, modern wine cellar | `room.cellar.modern.webp` | 1000 x 929 |
| `room.cellar.classic.floor.tile.webp` | Tiled floor, classic wine cellar | `room.cellar.classic.webp` | 1000 x 943 |
| `room.cellar.classic.floor.stone.webp` | Stone floor, classic wine cellar | `room.cellar.classic.webp` | 1000 x 943 |
| `room.cellar.classic.floor.marble.webp` | Marble floor, classic wine cellar | `room.cellar.classic.webp` | 1000 x 943 |
| `room.cellar.classic.walls.warm.webp` | Warm walls, classic wine cellar | `room.cellar.classic.webp` | 1000 x 943 |
| `room.cellar.classic.walls.deep.webp` | Deep blue walls, classic wine cellar | `room.cellar.classic.webp` | 1000 x 943 |
| `room.cellar.classic.walls.panel.webp` | Wood panelled walls, classic wine cellar | `room.cellar.classic.webp` | 1000 x 943 |
| `room.cellar.classic.light.soft.webp` | Soft lamp light, classic wine cellar | `room.cellar.classic.webp` | 1000 x 943 |
| `room.cellar.classic.light.evening.webp` | Evening light, classic wine cellar | `room.cellar.classic.webp` | 1000 x 943 |
| `room.cellar.designer.floor.tile.webp` | Tiled floor, designer wine cellar | `room.cellar.designer.webp` | 1000 x 923 |
| `room.cellar.designer.floor.stone.webp` | Stone floor, designer wine cellar | `room.cellar.designer.webp` | 1000 x 923 |
| `room.cellar.designer.floor.marble.webp` | Marble floor, designer wine cellar | `room.cellar.designer.webp` | 1000 x 923 |
| `room.cellar.designer.walls.warm.webp` | Warm walls, designer wine cellar | `room.cellar.designer.webp` | 1000 x 923 |
| `room.cellar.designer.walls.deep.webp` | Deep blue walls, designer wine cellar | `room.cellar.designer.webp` | 1000 x 923 |
| `room.cellar.designer.walls.panel.webp` | Wood panelled walls, designer wine cellar | `room.cellar.designer.webp` | 1000 x 923 |
| `room.cellar.designer.light.soft.webp` | Soft lamp light, designer wine cellar | `room.cellar.designer.webp` | 1000 x 923 |
| `room.cellar.designer.light.evening.webp` | Evening light, designer wine cellar | `room.cellar.designer.webp` | 1000 x 923 |
| `room.terrace.simple.light.soft.webp` | Soft lamp light, simple terrace | `room.terrace.simple.webp` | 1000 x 881 |
| `room.terrace.simple.light.evening.webp` | Evening light, simple terrace | `room.terrace.simple.webp` | 1000 x 881 |
| `room.terrace.modern.light.soft.webp` | Soft lamp light, modern terrace | `room.terrace.modern.webp` | 1000 x 886 |
| `room.terrace.modern.light.evening.webp` | Evening light, modern terrace | `room.terrace.modern.webp` | 1000 x 886 |
| `room.terrace.classic.light.soft.webp` | Soft lamp light, classic terrace | `room.terrace.classic.webp` | 1000 x 913 |
| `room.terrace.classic.light.evening.webp` | Evening light, classic terrace | `room.terrace.classic.webp` | 1000 x 913 |
| `room.terrace.designer.light.soft.webp` | Soft lamp light, designer terrace | `room.terrace.designer.webp` | 1000 x 881 |
| `room.terrace.designer.light.evening.webp` | Evening light, designer terrace | `room.terrace.designer.webp` | 1000 x 881 |
| `room.garden.simple.light.soft.webp` | Soft lamp light, simple garden | `room.garden.simple.webp` | 1000 x 755 |
| `room.garden.simple.light.evening.webp` | Evening light, simple garden | `room.garden.simple.webp` | 1000 x 755 |
| `room.garden.modern.light.soft.webp` | Soft lamp light, modern garden | `room.garden.modern.webp` | 1000 x 775 |
| `room.garden.modern.light.evening.webp` | Evening light, modern garden | `room.garden.modern.webp` | 1000 x 775 |
| `room.garden.classic.light.soft.webp` | Soft lamp light, classic garden | `room.garden.classic.webp` | 1000 x 767 |
| `room.garden.classic.light.evening.webp` | Evening light, classic garden | `room.garden.classic.webp` | 1000 x 767 |
| `room.garden.designer.light.soft.webp` | Soft lamp light, designer garden | `room.garden.designer.webp` | 1000 x 745 |
| `room.garden.designer.light.evening.webp` | Evening light, designer garden | `room.garden.designer.webp` | 1000 x 745 |
| `room.pool.simple.light.soft.webp` | Soft lamp light, simple pool | `room.pool.simple.webp` | 1000 x 715 |
| `room.pool.simple.light.evening.webp` | Evening light, simple pool | `room.pool.simple.webp` | 1000 x 715 |
| `room.pool.modern.light.soft.webp` | Soft lamp light, modern pool | `room.pool.modern.webp` | 1000 x 719 |
| `room.pool.modern.light.evening.webp` | Evening light, modern pool | `room.pool.modern.webp` | 1000 x 719 |
| `room.pool.classic.light.soft.webp` | Soft lamp light, classic pool | `room.pool.classic.webp` | 1000 x 816 |
| `room.pool.classic.light.evening.webp` | Evening light, classic pool | `room.pool.classic.webp` | 1000 x 816 |
| `room.pool.designer.light.soft.webp` | Soft lamp light, designer pool | `room.pool.designer.webp` | 1000 x 835 |
| `room.pool.designer.light.evening.webp` | Evening light, designer pool | `room.pool.designer.webp` | 1000 x 835 |
| `room.dock.simple.light.soft.webp` | Soft lamp light, simple dock | `room.dock.simple.webp` | 1000 x 765 |
| `room.dock.simple.light.evening.webp` | Evening light, simple dock | `room.dock.simple.webp` | 1000 x 765 |
| `room.dock.modern.light.soft.webp` | Soft lamp light, modern dock | `room.dock.modern.webp` | 1000 x 770 |
| `room.dock.modern.light.evening.webp` | Evening light, modern dock | `room.dock.modern.webp` | 1000 x 770 |
| `room.dock.classic.light.soft.webp` | Soft lamp light, classic dock | `room.dock.classic.webp` | 1000 x 783 |
| `room.dock.classic.light.evening.webp` | Evening light, classic dock | `room.dock.classic.webp` | 1000 x 783 |
| `room.dock.designer.light.soft.webp` | Soft lamp light, designer dock | `room.dock.designer.webp` | 1000 x 805 |
| `room.dock.designer.light.evening.webp` | Evening light, designer dock | `room.dock.designer.webp` | 1000 x 805 |
## Outfits with holes
See-through areas inside `avatar.body.<name>.webp`, found by a flood fill from the canvas border (alpha under 200). Redraw on the same 512 x 563 canvas.
Not repaired or not fully repaired, needs a new drawing:
| File | Hole | Size in pixels |
|---|---|---|
| `ev.hearts.locketwaistcoat` | Ragged patch on the left front, x 149-215, y 349-421 | 2217 |
| `ev.carnival.harlequinvest` | One diamond on each front, x 143-177 and 336-370, y 379-419 | 777 and 771 |
| `rank.merchant` | Triangle under the scarf, x 244-276, y 432-484 | 1063 |
| `ev.neon.glowstickvest` | Pink sticks cut out; the see-through parts are filled dark, the sticks are still missing | 248 |
Repaired by filling from the neighbouring pixels: `astronaut` (39), `ev.alpine.retroskisuit` (119), `ev.garden.gardenpartyshirt` (11), `ev.harvest.stallholdersapron` (52), `ev.jungle.vinegreenutilityvest` (14), `ev.neon.lasertux` (730, thin piping lines), `ev.space.lunarwalkersuit` (63), `ev.winter.snowflakeknit` (5), `s1.clerkvest` (6), `s2.sprout` (73), `s3.finisher` (12), `sunlinen` (14).

## MAISON covers (25 Dec, build 75 screenshots 235 to 238)

Files go in `native/App/Ledger/Resources/Content/art/`, replacing the file of the same name. Portrait, the whole subject inside the middle 70 percent of the width, no real brand marks. Until a picture is large enough the app shows it small and whole instead of stretching it.

| File | Shows | Pixels |
|---|---|---|
| `luxury.j5.jpg` | A made-up airliner-size private jet, whole, to match "An airliner fitted out as a home" (first) | 1200 x 1700 |
| `luxury.h2.jpg` | The dearest home (first) | 1200 x 1700 |
| `luxury.j1.jpg`, `luxury.h3.webp` | Cheapest jet, cheapest home | 1200 x 1700 |
| `luxury.c6.webp`, `luxury.c15.webp` | Dearest and cheapest car | 1200 x 1700 |
| `luxury.w8.jpg`, `luxury.w2.webp` | Dearest and cheapest watch or jewel | 1200 x 1700 |
| `luxury.a5.jpg`, `luxury.a1.jpg` | Dearest and cheapest art | 1200 x 1700 |
| `luxury.y3.webp`, `luxury.y1.webp` | Dearest and cheapest yacht | 1200 x 1700 |
| `luxury.e2.webp`, `luxury.e4.jpg` | Dearest and cheapest estate | 1200 x 1700 |
| `luxury.e1.jpg`, `e3`, `e5`, `h1`, `h4`, `j3`, `w5` | The other 384 pixel pictures | 1000 wide or more |

## AirStay listing photos (25 Dec)

| File | Shows | Pixels | Today |
|---|---|---|---|
| `premises.<kind>-<band>.<n>.jpg` (all 92) | The same room or unit, sharper | 1200 x 760 | 512 x 288, about 2.3 times stretched on a card |


## Start a company

The screens draw today's pictures. The first row is shown larger than 1.5 times its size on a phone.

| File | Shows | Pixels | Drawn now |
|---|---|---|---|
| `art/cells/premises/<kind>-<size>.jpg` | The premises pictures of "Start a company", steps 1, 3 and 4 | 1170 x 660 | 640 x 360 pictures |
| `art/cells/contracts/desk.jpg` | Wooden desk seen from above, under the contract of step 5 | 1170 x 2000 | The page colour |
## Start a company
The screens draw today's pictures. The first row is shown larger than 1.5 times its size on a phone.
| File | Shows | Pixels | Drawn now |
| `art/cells/premises/<kind>-<size>.jpg` | The premises pictures of "Start a company", steps 1, 3 and 4 | 1170 x 660 | 640 x 360 pictures |
| `art/cells/contracts/desk.jpg` | Wooden desk seen from above, under the contract of step 5 | 1170 x 2000 | The page colour |
## Trade pictures with damaged cut-outs
Seen on a coloured ground, 25 Dec. Files are in `native/App/Ledger/Resources/Content/art/`, 512 x 512, to be cut out again with real transparency (`trade.tutor.webp` is done).
| File | Fault |
|---|---|
| `trade.physio.webp` | Large torn white patches, holes through the bench |
| `trade.indoorski.webp` | Holes through the slope, white scraps |
| `trade.realdev.webp` | White slab behind the building, torn lower edge |
| `trade.estate.webp` | House body is see-through |
| `trade.drivsk.webp` | Roof sign is broken off |
| `trade.engcons.webp` | Holes in the roof of the model |
| `trade.pets.webp` | Torn square background |
| `trade.acctfirm.webp` | Torn square background |
| `trade.carclean.webp` | Torn square background |
| `trade.skires.webp` | Torn white background |
| `trade.shipping.webp` | Torn white water, a stray line at the right edge |
| `trade.boutique.webp`, `trade.bakery.webp`, `trade.construction.webp`, `trade.courier.webp`, `trade.gym.webp`, `trade.hardware.webp`, `trade.insbroker.webp`, `trade.insco.webp`, `trade.mktg.webp`, `trade.webshop.webp` | Ragged white patch under the object |
## Manager and hiring portraits
The approved pictures show a large person across the top of 'Your manager', 'Hire someone' and 'Your offer'. The face sheets are about 148 px and opaque, so these pages draw a small round portrait.
| one cut-out per face in the face sheets | head and shoulders, transparent background | 900 x 900 |
|---|---|---|---|
