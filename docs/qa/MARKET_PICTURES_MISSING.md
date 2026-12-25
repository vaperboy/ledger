# Models with no picture of their own

Checked 25 Dec 2026 against `native/App/Ledger/Resources/Content/art` and `Resources/art/cells`.

## Player listings in the Marketplace (the practice and tour market, `MockMarketplace`)

Each needs its own drawing. Until then it shows the nearest picture of its body or kind.

| Model | Shows now |
|---|---|
| Nordhav 70 estate | the general estate car (`items/car_estate`) |
| Vallon 30 hatchback | the general small car (`items/car_compact`) |
| Fenwick Carrier panel van | the general panel van (`items/van_l`) |
| Halden Courier van | the general box van (`items/van_box`) |
| Larkfield 12 light plane | the general plane picture |
| Marenco Sail 38 | the general boat picture |
| Vintage dive watch | one of the general luxury pictures |
| Heavy duty pizza oven | the general oven picture |

## New-car brand models (dealership brand contracts, `car_brands.json`)

None of these has a picture file named for it.

- Volkart: Pico, Lyra, Orsa Estate, Tarn SUV, Voltra E
- Kasumi Motors: Hana, Sora, Kaede, Yama SUV, Denki
- Hanwool: Sol, Dae, Gaon SUV, Bit
- Citrelle: Petite, Avenue, Boulevard, Rive SUV
- Nordvik: Fjord Estate, Skog SUV, Is, Nord E
- Weissmann: W3, W5, WX SUV, WE
- Aurelio: Vela, Corsa, Tempesta
- Hartwell: Dorset, Kingsley SUV, Windsor
- Lonestar Motor: Ranger Pickup, Frontier SUV, Sierra Truck, Volt-X
- Zhanlu: Lu, Hai, Long SUV, Feng
- Solera: Brisa, Costa, Montaña SUV

## Has its own picture

All 59 vehicle models in `vehicle_art.json` have a cell in `Resources/art/cells/items`.
