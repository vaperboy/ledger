# Homes pictures

All files are webp in `native/App/Ledger/Resources/Content/art/<name>.webp`. Positions and sizes are data in `native/Engine/Sources/Simulation/Resources/home_art.json`; change a picture and its numbers there, never in a view. Positions are fractions of the picture from the top left.

## Designs (24): the home itself and its listing photo

`home.<region>.<n>` is the whole plot with a natural edge on a transparent background, used for the parking view. `home.<region>.<n>.photo` is the square listing photo (opaque), cropped a little on wide cards, shown whole on listing pages. A spot is the centre of a car on the ground; a home takes as many cars on its drive as it has spots. Cars with a smaller y are drawn first. Width is the plot in metres. Cost is the fixed building cost at price level 1, converted by the country cost index.

| Name | Shows | Pixels | Metres wide | Car spots (x, y) | Photo pixels | Building cost |
|---|---|---|---|---|---|---|
| `home.europe.1` | European brick townhouse | 758 x 798 | 20 | (0.22, 0.85) | 800 x 799 | 520000 |
| `home.europe.2` | European bay window house | 849 x 736 | 28 | (0.17, 0.79); (0.31, 0.885) | 794 x 800 | 950000 |
| `home.europe.3` | European round tower house | 833 x 756 | 30 | (0.3, 0.8); (0.5, 0.8) | 800 x 799 | 1800000 |
| `home.europe.4` | European georgian house | 829 x 804 | 38 | (0.17, 0.66); (0.36, 0.86); (0.56, 0.68) | 800 x 799 | 3100000 |
| `home.europe.5` | European french manor | 850 x 840 | 54 | (0.36, 0.49); (0.42, 0.585); (0.66, 0.5); (0.61, 0.575) | 794 x 800 | 8200000 |
| `home.europe.6` | European stone farmhouse | 878 x 779 | 40 | (0.19, 0.61); (0.34, 0.545); (0.17, 0.74) | 800 x 799 | 4100000 |
| `home.nordic.1` | Nordic fishing cottage | 767 x 599 | 19 | (0.33, 0.72) | 800 x 800 | 480000 |
| `home.nordic.2` | Nordic red wooden house | 833 x 736 | 24 | (0.2, 0.77) | 798 x 800 | 900000 |
| `home.nordic.3` | Nordic hillside house | 887 x 740 | 34 | (0.22, 0.8); (0.37, 0.86) | 796 x 800 | 1700000 |
| `home.nordic.4` | Nordic dark timber villa | 832 x 764 | 36 | (0.7, 0.79); (0.55, 0.86) | 797 x 800 | 2900000 |
| `home.nordic.5` | Nordic fjord villa | 918 x 814 | 46 | (0.13, 0.47); (0.24, 0.5) | 798 x 800 | 7600000 |
| `home.nordic.6` | Nordic tower villa | 822 x 850 | 34 | (0.19, 0.73) | 796 x 800 | 4300000 |
| `home.usa.1` | American old porch house | 799 x 646 | 22 | (0.6, 0.76) | 800 x 796 | 460000 |
| `home.usa.2` | American brick ranch house | 902 x 544 | 34 | (0.235, 0.72); (0.31, 0.87) | 800 x 799 | 880000 |
| `home.usa.3` | American victorian house | 836 x 649 | 38 | (0.87, 0.665) | 800 x 796 | 1650000 |
| `home.usa.4` | American craftsman house | 838 x 673 | 34 | (0.64, 0.75); (0.55, 0.86) | 795 x 800 | 2800000 |
| `home.usa.5` | American stone mansion | 915 x 701 | 58 | (0.66, 0.56); (0.735, 0.66); (0.64, 0.77); (0.6, 0.915) | 792 x 800 | 7000000 |
| `home.usa.6` | American desert villa | 836 x 558 | 46 | (0.14, 0.6); (0.22, 0.74); (0.33, 0.64) | 795 x 800 | 4200000 |
| `home.warm.1` | warm climate whitewashed cottage | 782 x 768 | 18 | (0.25, 0.8) | 798 x 800 | 420000 |
| `home.warm.2` | warm climate arcade bungalow | 886 x 781 | 32 | (0.2, 0.72); (0.35, 0.8) | 798 x 800 | 820000 |
| `home.warm.3` | warm climate roof terrace house | 827 x 814 | 28 | (0.21, 0.7); (0.24, 0.87) | 799 x 800 | 1550000 |
| `home.warm.4` | warm climate garden pavilions | 829 x 730 | 38 | (0.23, 0.8); (0.36, 0.74); (0.45, 0.86) | 798 x 800 | 2700000 |
| `home.warm.5` | warm climate cove villa | 952 x 797 | 50 | (0.19, 0.66); (0.33, 0.62); (0.36, 0.8); (0.5, 0.86) | 800 x 800 | 6600000 |
| `home.warm.6` | warm climate courtyard riad | 840 x 794 | 34 | (0.17, 0.76); (0.3, 0.7); (0.32, 0.86) | 799 x 800 | 3900000 |

## Cars (24)

`sw` drives out, `ne` noses to the garage; drives and garages use `sw`. The soft shadow is in the picture. Every car type has one real length, width and height in the engine (`CarStyle.size`). Body is the share of the picture width the car fills. Picture width in metres = (length + width) x 0.866 / body, so a car is drawn at its real size and never shrunk to fit. The anchor is the point of the car picture that goes on the spot.

| Name | Pixels | Body | Anchor (x, y) |
|---|---|---|---|
| `car.classic.ne` | 440 x 283 | 0.8568 | (0.5, 0.5572) |
| `car.classic.sw` | 440 x 297 | 0.8568 | (0.5, 0.5791) |
| `car.electric.ne` | 440 x 323 | 0.8545 | (0.5, 0.6105) |
| `car.electric.sw` | 440 x 339 | 0.8545 | (0.5, 0.6291) |
| `car.estate.ne` | 440 x 308 | 0.8614 | (0.5, 0.595) |
| `car.estate.sw` | 440 x 327 | 0.8636 | (0.5, 0.6195) |
| `car.family.ne` | 440 x 310 | 0.8568 | (0.5, 0.597) |
| `car.family.sw` | 440 x 334 | 0.8591 | (0.5, 0.6255) |
| `car.hatchback.ne` | 440 x 313 | 0.8432 | (0.5, 0.5963) |
| `car.hatchback.sw` | 440 x 335 | 0.8409 | (0.5, 0.6225) |
| `car.limousine.ne` | 440 x 288 | 0.8955 | (0.5, 0.5794) |
| `car.limousine.sw` | 440 x 300 | 0.8955 | (0.5, 0.5973) |
| `car.pickup.ne` | 440 x 320 | 0.875 | (0.5, 0.6143) |
| `car.pickup.sw` | 440 x 326 | 0.8727 | (0.5, 0.6217) |
| `car.saloon.ne` | 440 x 300 | 0.8636 | (0.5, 0.5848) |
| `car.saloon.sw` | 440 x 300 | 0.8636 | (0.5, 0.5852) |
| `car.sports.ne` | 440 x 292 | 0.8568 | (0.5, 0.5701) |
| `car.sports.sw` | 440 x 296 | 0.8545 | (0.5, 0.5759) |
| `car.supercar.ne` | 440 x 286 | 0.8614 | (0.5, 0.5639) |
| `car.supercar.sw` | 440 x 303 | 0.8636 | (0.5, 0.5886) |
| `car.suv.ne` | 440 x 323 | 0.8659 | (0.5, 0.6157) |
| `car.suv.sw` | 440 x 337 | 0.8659 | (0.5, 0.6312) |
| `car.van.ne` | 440 x 362 | 0.8727 | (0.5, 0.6589) |
| `car.van.sw` | 440 x 394 | 0.8705 | (0.5, 0.6869) |

## Garages (4)

`garage.simple`, `garage.modern`, `garage.classic`, `garage.designer`: 1000 x 779, transparent background, two bays 3.2 m wide, lines running south-west to north-east at 30 degrees, 20.5 m across the picture (set from the car pictures so two cars stand apart inside their bays; a contact shadow is drawn under each car). Bay centres: [[0.4275, 0.5712], [0.598, 0.697]]. Bay length and door height come from the home design (`HomeParking.garageBay`). The contact sheets are `docs/mockups/parking-*.jpg`.

Room tags on listing photos are in `home_art.json` under `tags`.

## Rooms (40): open rooms, shown whole (aspect fit, never cropped)

Frames are four corners (top left, top right, bottom right, bottom left) of an empty picture frame; the player's own art is drawn into them. Shelf spots are where the bottom centre of an owned bottle stands.

| Name | Pixels | Places |
|---|---|---|
| `room.bedroom.classic` | 1000 x 845 | frame 1: (0.711, 0.2) (0.827, 0.2604) (0.827, 0.3917) (0.711, 0.3314) |
| `room.bedroom.designer` | 1000 x 841 | frame 1: (0.724, 0.2093) (0.844, 0.2747) (0.843, 0.4174) (0.723, 0.352) |
| `room.bedroom.modern` | 1000 x 872 | frame 1: (0.726, 0.203) (0.852, 0.2706) (0.852, 0.4174) (0.726, 0.3498) |
| `room.bedroom.simple` | 1000 x 894 | frame 1: (0.681, 0.1902) (0.807, 0.2573) (0.805, 0.4027) (0.68, 0.3356) |
| `room.cellar.classic` | 1000 x 943 | bottles: (0.6225, 0.3314) (0.6863, 0.3696) (0.75, 0.4077) (0.8137, 0.4459) (0.8775, 0.4841), height 0.0615 |
| `room.cellar.designer` | 1000 x 923 | bottles: (0.6225, 0.3348) (0.6847, 0.3738) (0.747, 0.4128) (0.8093, 0.4518) (0.8715, 0.4908), height 0.0628 |
| `room.cellar.modern` | 1000 x 929 | bottles: (0.6275, 0.3245) (0.6913, 0.363) (0.755, 0.4015) (0.8187, 0.44) (0.8825, 0.4785), height 0.0624 |
| `room.cellar.simple` | 1000 x 946 | bottles: (0.625, 0.3266) (0.6904, 0.3665) (0.7557, 0.4064) (0.821, 0.4464) (0.8864, 0.4863), height 0.0613 |
| `room.dock.classic` | 1000 x 783 |  |
| `room.dock.designer` | 1000 x 805 |  |
| `room.dock.modern` | 1000 x 770 |  |
| `room.dock.simple` | 1000 x 765 |  |
| `room.gallery.classic` | 1000 x 933 | frame 1: (0.124, 0.3408) (0.229, 0.284) (0.229, 0.4202) (0.124, 0.478); frame 2: (0.303, 0.2433) (0.405, 0.1876) (0.405, 0.3248) (0.303, 0.3783); frame 3: (0.597, 0.1865) (0.698, 0.2444) (0.697, 0.3816) (0.597, 0.3237); frame 4: (0.77, 0.284) (0.875, 0.3419) (0.874, 0.478) (0.77, 0.4202) |
| `room.gallery.designer` | 1000 x 931 | frame 1: (0.12, 0.3512) (0.239, 0.2846) (0.24, 0.4468) (0.12, 0.5156); frame 2: (0.299, 0.2546) (0.413, 0.1912) (0.413, 0.348) (0.299, 0.4135); frame 3: (0.588, 0.1912) (0.702, 0.2546) (0.702, 0.4157) (0.588, 0.348); frame 4: (0.76, 0.2846) (0.88, 0.3502) (0.88, 0.5166) (0.76, 0.4468) |
| `room.gallery.modern` | 1000 x 903 | frame 1: (0.107, 0.3433) (0.232, 0.2746) (0.232, 0.4485) (0.107, 0.5194); frame 2: (0.292, 0.2425) (0.411, 0.175) (0.411, 0.3466) (0.292, 0.4153); frame 3: (0.588, 0.1739) (0.707, 0.2414) (0.707, 0.4142) (0.588, 0.3455); frame 4: (0.765, 0.2735) (0.892, 0.3433) (0.892, 0.5205) (0.765, 0.4474) |
| `room.gallery.simple` | 1000 x 908 | frame 1: (0.107, 0.3414) (0.229, 0.2731) (0.229, 0.4493) (0.107, 0.5176); frame 2: (0.291, 0.2401) (0.409, 0.1729) (0.409, 0.3458) (0.291, 0.4119); frame 3: (0.589, 0.1707) (0.706, 0.2379) (0.706, 0.4108) (0.588, 0.3414); frame 4: (0.766, 0.2709) (0.889, 0.3403) (0.889, 0.5176) (0.766, 0.446) |
| `room.garden.classic` | 1000 x 767 |  |
| `room.garden.designer` | 1000 x 745 |  |
| `room.garden.modern` | 1000 x 775 |  |
| `room.garden.simple` | 1000 x 755 |  |
| `room.kitchen.classic` | 1000 x 948 |  |
| `room.kitchen.designer` | 1000 x 939 |  |
| `room.kitchen.modern` | 1000 x 939 |  |
| `room.kitchen.simple` | 1000 x 942 |  |
| `room.living.classic` | 1000 x 887 | frame 1: (0.741, 0.2142) (0.871, 0.2897) (0.87, 0.4126) (0.741, 0.3371) |
| `room.living.designer` | 1000 x 882 | frame 1: (0.823, 0.2755) (0.928, 0.3401) (0.928, 0.4989) (0.823, 0.4354) |
| `room.living.modern` | 1000 x 897 | frame 1: (0.824, 0.2676) (0.931, 0.3289) (0.929, 0.4716) (0.824, 0.4091) |
| `room.living.simple` | 1000 x 897 | frame 1: (0.721, 0.2096) (0.895, 0.311) (0.894, 0.447) (0.721, 0.3456) |
| `room.office.classic` | 1000 x 962 | frame 1: (0.81, 0.2952) (0.91, 0.342) (0.91, 0.5146) (0.81, 0.4667) |
| `room.office.designer` | 1000 x 962 | frame 1: (0.808, 0.29) (0.911, 0.342) (0.911, 0.5312) (0.809, 0.4771) |
| `room.office.modern` | 1000 x 966 | frame 1: (0.808, 0.2764) (0.915, 0.3271) (0.915, 0.5207) (0.807, 0.47) |
| `room.office.simple` | 1000 x 968 | frame 1: (0.806, 0.2738) (0.914, 0.3254) (0.914, 0.5186) (0.806, 0.4669) |
| `room.pool.classic` | 1000 x 816 |  |
| `room.pool.designer` | 1000 x 835 |  |
| `room.pool.modern` | 1000 x 719 |  |
| `room.pool.simple` | 1000 x 715 |  |
| `room.terrace.classic` | 1000 x 913 |  |
| `room.terrace.designer` | 1000 x 881 |  |
| `room.terrace.modern` | 1000 x 886 |  |
| `room.terrace.simple` | 1000 x 881 |  |

## Wine (6)

The bottle covers y 0.033 to 0.967 of the picture.

| Name | Pixels | Bottle |
|---|---|---|
| `wine.v1` | 600 x 600 | Harbour red |
| `wine.v2` | 600 x 600 | Old vine white |
| `wine.v3` | 600 x 600 | Hillside reserve |
| `wine.v4` | 600 x 600 | Cellar vintage champagne |
| `wine.v5` | 600 x 600 | Grand estate claret |
| `wine.v6` | 600 x 600 | Century port |
