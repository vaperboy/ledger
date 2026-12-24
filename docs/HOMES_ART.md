# Homes pictures

Files go in `native/App/Ledger/Resources/Content/art/<key>.webp` (or jpg/png). The app loads them by key; until a file is there it shows an existing picture or an icon.
Light in every picture: late afternoon sun from the upper left, shadows fall down and to the right. No people, no text, no brand marks.

A car is drawn on a drive only when both `drive.<region>.<tier>` and `car.<style>.<angle>` exist. Positions live in `HomeArt.spots` (`native/Engine/Sources/Simulation/HomeArt.swift`); change them there if a picture differs.

## Home fronts (20), 1500 x 1000, street view, eye height 2 m, slight three-quarter angle
- `home.nordic.1`: Nordic: timber and brick, pitched roofs, birches and pines, cool sky; studio: small block, ground floor flat with one parking bay
- `home.nordic.2`: Nordic: timber and brick, pitched roofs, birches and pines, cool sky; flat: low apartment house with one parking bay
- `home.nordic.3`: Nordic: timber and brick, pitched roofs, birches and pines, cool sky; terraced house with one garage door and a short drive
- `home.nordic.4`: Nordic: timber and brick, pitched roofs, birches and pines, cool sky; family house with a double garage and a drive for two
- `home.nordic.5`: Nordic: timber and brick, pitched roofs, birches and pines, cool sky; villa with a large garage wing and a forecourt for four
- `home.europe.1`: European: rendered or stone town architecture, tiled roofs, hedges, soft sky; studio: small block, ground floor flat with one parking bay
- `home.europe.2`: European: rendered or stone town architecture, tiled roofs, hedges, soft sky; flat: low apartment house with one parking bay
- `home.europe.3`: European: rendered or stone town architecture, tiled roofs, hedges, soft sky; terraced house with one garage door and a short drive
- `home.europe.4`: European: rendered or stone town architecture, tiled roofs, hedges, soft sky; family house with a double garage and a drive for two
- `home.europe.5`: European: rendered or stone town architecture, tiled roofs, hedges, soft sky; villa with a large garage wing and a forecourt for four
- `home.usa.1`: American: siding or brick suburb, lawn, wide concrete drive, clear sky; studio: small block, ground floor flat with one parking bay
- `home.usa.2`: American: siding or brick suburb, lawn, wide concrete drive, clear sky; flat: low apartment house with one parking bay
- `home.usa.3`: American: siding or brick suburb, lawn, wide concrete drive, clear sky; terraced house with one garage door and a short drive
- `home.usa.4`: American: siding or brick suburb, lawn, wide concrete drive, clear sky; family house with a double garage and a drive for two
- `home.usa.5`: American: siding or brick suburb, lawn, wide concrete drive, clear sky; villa with a large garage wing and a forecourt for four
- `home.warm.1`: Warm climate: white or terracotta walls, palms or olive trees, deep blue sky; studio: small block, ground floor flat with one parking bay
- `home.warm.2`: Warm climate: white or terracotta walls, palms or olive trees, deep blue sky; flat: low apartment house with one parking bay
- `home.warm.3`: Warm climate: white or terracotta walls, palms or olive trees, deep blue sky; terraced house with one garage door and a short drive
- `home.warm.4`: Warm climate: white or terracotta walls, palms or olive trees, deep blue sky; family house with a double garage and a drive for two
- `home.warm.5`: Warm climate: white or terracotta walls, palms or olive trees, deep blue sky; villa with a large garage wing and a forecourt for four

## Drives (20), 1500 x 1000, same house as the front, camera 4 m up looking down about 20 degrees, parking area empty

Point = bottom centre of the car (where the tyres touch), x and y as shares of width and height from the top left. Width = car picture width as a share of the drive picture. se = car nose points down-right, nw = up-left. The paving must run at that angle under each point.
- tier 1: (0.68, 0.84) width 0.34 se
- tier 2: (0.68, 0.84) width 0.34 se
- tier 3: (0.72, 0.85) width 0.32 se
- tier 4: (0.52, 0.83) width 0.27 se; (0.79, 0.88) width 0.3 se
- tier 5: (0.22, 0.89) width 0.27 nw; (0.5, 0.82) width 0.23 se; (0.73, 0.86) width 0.26 se; (0.9, 0.92) width 0.28 se
- keys: `drive.nordic.1`, `drive.nordic.2`, `drive.nordic.3`, `drive.nordic.4`, `drive.nordic.5`, `drive.europe.1`, `drive.europe.2`, `drive.europe.3`, `drive.europe.4`, `drive.europe.5`, `drive.usa.1`, `drive.usa.2`, `drive.usa.3`, `drive.usa.4`, `drive.usa.5`, `drive.warm.1`, `drive.warm.2`, `drive.warm.3`, `drive.warm.4`, `drive.warm.5`

## Cars (24), 800 x 500, transparent background, no shadow (the app adds it)
Three-quarter view from 4 m up looking down about 20 degrees. `se`: front and right side visible, nose down-right. `nw`: rear and left side visible, nose up-left. Tyres touch the bottom edge, car centred, fills 92 percent of the width.
- `car.hatchback.se`, `car.hatchback.nw`: hatchback
- `car.family.se`, `car.family.nw`: family
- `car.estate.se`, `car.estate.nw`: estate
- `car.van.se`, `car.van.nw`: van
- `car.electric.se`, `car.electric.nw`: electric
- `car.suv.se`, `car.suv.nw`: suv
- `car.saloon.se`, `car.saloon.nw`: saloon
- `car.sports.se`, `car.sports.nw`: sports
- `car.supercar.se`, `car.supercar.nw`: supercar
- `car.classic.se`, `car.classic.nw`: classic
- `car.limousine.se`, `car.limousine.nw`: limousine
- `car.pickup.se`, `car.pickup.nw`: pickup

## Rooms (40), 1500 x 1000, interior from a corner, eye height 1.5 m
Art, watches and wine are listed under the picture, not drawn into it, so there are no placement points.
- `room.living.simple`: living room, plain, inexpensive
- `room.living.modern`: living room, modern, clean lines
- `room.living.classic`: living room, classic wood and fabric
- `room.living.designer`: living room, designer pieces, gallery quality
- `room.kitchen.simple`: kitchen, plain, inexpensive
- `room.kitchen.modern`: kitchen, modern, clean lines
- `room.kitchen.classic`: kitchen, classic wood and fabric
- `room.kitchen.designer`: kitchen, designer pieces, gallery quality
- `room.bedroom.simple`: bedroom, plain, inexpensive
- `room.bedroom.modern`: bedroom, modern, clean lines
- `room.bedroom.classic`: bedroom, classic wood and fabric
- `room.bedroom.designer`: bedroom, designer pieces, gallery quality
- `room.office.simple`: study, plain, inexpensive
- `room.office.modern`: study, modern, clean lines
- `room.office.classic`: study, classic wood and fabric
- `room.office.designer`: study, designer pieces, gallery quality
- `room.terrace.simple`: terrace, plain, inexpensive
- `room.terrace.modern`: terrace, modern, clean lines
- `room.terrace.classic`: terrace, classic wood and fabric
- `room.terrace.designer`: terrace, designer pieces, gallery quality
- `room.gallery.simple`: gallery with empty lit walls and plinths, plain, inexpensive
- `room.gallery.modern`: gallery with empty lit walls and plinths, modern, clean lines
- `room.gallery.classic`: gallery with empty lit walls and plinths, classic wood and fabric
- `room.gallery.designer`: gallery with empty lit walls and plinths, designer pieces, gallery quality
- `room.cellar.simple`: wine cellar with racks, plain, inexpensive
- `room.cellar.modern`: wine cellar with racks, modern, clean lines
- `room.cellar.classic`: wine cellar with racks, classic wood and fabric
- `room.cellar.designer`: wine cellar with racks, designer pieces, gallery quality
- `room.garden.simple`: garden, plain, inexpensive
- `room.garden.modern`: garden, modern, clean lines
- `room.garden.classic`: garden, classic wood and fabric
- `room.garden.designer`: garden, designer pieces, gallery quality
- `room.pool.simple`: pool, plain, inexpensive
- `room.pool.modern`: pool, modern, clean lines
- `room.pool.classic`: pool, classic wood and fabric
- `room.pool.designer`: pool, designer pieces, gallery quality
- `room.dock.simple`: private dock with one empty berth, plain, inexpensive
- `room.dock.modern`: private dock with one empty berth, modern, clean lines
- `room.dock.classic`: private dock with one empty berth, classic wood and fabric
- `room.dock.designer`: private dock with one empty berth, designer pieces, gallery quality

## Wine bottles (6), 600 x 600, single bottle, front view, plain dark background
- `wine.v1`: Harbour red
- `wine.v2`: Old vine white
- `wine.v3`: Hillside reserve
- `wine.v4`: Cellar vintage champagne
- `wine.v5`: Grand estate claret
- `wine.v6`: Century port
