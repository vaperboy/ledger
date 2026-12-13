# Product and service requirements

Written 13 Dec for the owner. The data lives in `native/Engine/Sources/Businesses/Resources/product_needs.json`; this file is made from it.

## The rules

- A new business sells only its core product (the first on its list). The player turns more on in Sales.
- Core product: needs nothing extra.
- Every other product: needs the equipment and staff listed below. If one is missing it is blocked with a plain reason, for example "Needs the oven and prep kitchen and one cook."
- Team size: a business can run 1 core product plus 2 more for every person on the team (so 5 people run up to 11). This applies to service, shop, venue, production, project and transport trades. Property, finance and energy trades have no limit.
- Spreading hours: each product running beyond the first takes 3% of the team's capacity, down to 80% at the lowest.
- Products with no row below (and products you name yourself) only follow the team-size rule.

## Table

### Café

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| lunch, toasti | Oven and prep kitchen | one cook |
| cake, pastr | Display fridge | - |
| iced, cold brew | Grinders and brewing | - |
| beans | Grinders and brewing | - |

### Bakery and pastry

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| croissant | Proofers and retarders | - |
| cake | Mixers and dough sheeter | - |
| sandwich | Shop counter and display | one general helper |
| cookie | Deck and rack ovens | - |

### Restaurant

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| dessert, kids | Walk-in cooler and freezer | one cook |
| main, roast | Professional kitchen line | one cook |
| tasting | Professional kitchen line | one head chef |
| wine | Wine and bar setup | one waiter / server |

### Food truck

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| drink, soda | Cold storage | - |
| dessert | Cold storage | - |
| fries, vegan | Grill and fryers | - |

### Craft brewery

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| keg, gift | Bottling and kegging line | - |
| seasonal | Fermentation tanks | - |

### Vineyard and winery

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| sparkling, reserve | Fermentation tanks and barrels | - |
| ros | Press and crusher | - |

### Farm and forestry

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| milk, beef, egg | Barn and storage | - |

### Bar and nightclub

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| vip, bottle | VIP area and furniture | - |
| bar drinks | Bar installation and coolers, Glassware and dispensing | one bartender |
| private hire | Sound and light system | - |

### Gym

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| premium | Sauna and wellness | - |
| personal, class | - | one personal trainer |
| supplement | - | one receptionist |

### Casino

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| poker, high-roller | VIP lounge and bar | one casino dealer |
| restaurant | VIP lounge and bar | one bartender |

### Entertainment centre

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| food, birthday | Bar and kitchen | one shop assistant |

### Ski resort

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| ski school | - | one ski instructor |
| equipment hire | Rental skis and boards | - |
| night | Snowmaking system | - |
| restaurant | Mountain restaurant kitchen | one cook |

### Indoor ski hall

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| lessons | - | one ski instructor |
| equipment | Rental skis and boards | - |
| apres | Restaurant and après-ski bar | one cook |
| party | Restaurant and après-ski bar | - |

### Convenience store

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| coffee | Coffee machine | - |
| top-up, parcel, lottery | POS and scanner | - |
| soft drinks | Freezers and chillers | - |

### Clothing boutique

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| alteration, made-to-measure, styling | - | one shop assistant |

### Webshop

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| subscription, express | Delivery van | - |
| marketplace, dropship | Shop platform and payment | one developer |

### Supermarket

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| bakery counter | In-store bakery | one general helper |
| meat | Refrigeration and freezers | one butcher / fish cutter |
| ready meals, dairy | Refrigeration and freezers | - |
| home delivery | - | one general helper |

### Building-supplies store

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| timber cutting | Cutting and paint-mixing station | - |
| building supplies, timber and sheet | Forklift and pallet trucks | - |
| tool hire, kitchen fitting | - | one salesperson |

### Pet daycare and grooming

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| grooming | Grooming stations | one groomer / carer |
| boarding, daycare | Kennels and play zones | one general helper |
| vet visit | Pet taxi van | - |

### Car repair workshop

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| mot | Inspection lane (brakes, emissions) | - |
| brake, tyre | Tyre changer and wheel balancer | - |
| air conditioning, diagnostics | Diagnostic computer and software | - |
| bodywork | Workshop tools and air system | one mechanic |

### Photography and video

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| drone | Drone (registered) | - |
| studio hire | Lighting and backdrops | - |
| wedding | Lens set | - |
| prints | Editing workstation and software | - |

### Mobile car cleaning

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| ceramic | Ceramic coating kit | - |
| polish | Polisher kit and compounds | - |
| interior, valet | Steam cleaner and extractor | - |
| fleet | Service van | - |

### Handyman

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| emergency | Work van | - |
| painting | Ladders and scaffolding tower | - |
| home check | Measuring and moisture instruments | - |

### Cleaning company

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| deep, tenancy, post-building | Floor scrubbing machine | - |
| office contract | Uniforms and ID badges | - |
| carpet | Dosing system and chemicals stock | - |

### Software and web agency

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| hosting | Cloud and CI infrastructure | - |
| design system | - | one designer |

### Marketing agency

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| video | Small photo and video studio | - |
| brand identity | - | one designer |
| media buying | Analytics and ad-management tools | - |

### Law firm

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| will, probate, conveyancing | - | one paralegal |
| trademark | Legal research subscriptions | - |

### Accounting firm

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| payroll | Accounting software and portal | - |
| audit | - | one accountant |

### Hair salon

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| colour | Wash basins | - |
| membership | Booking system and POS | - |
| styling products | Product retail stock | - |

### Driving school

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| theory | Theory classroom and projector | - |
| mock test | Driving simulator | - |
| block, intensive | Booking and student system | - |

### Physiotherapy clinic

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| rehab, ergonomics | Exercise and rehab equipment | - |
| course of | Patient journal system | - |
| sports massage | Treatment benches | - |

### Dental clinic

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| implant, crown | Intraoral scanner and crown mill | one dentist |
| hygienist | - | one dental nurse |
| whitening | Dental treatment units | - |
| orthodontic | Dental X-ray and scanner | - |

### Online tutoring

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| masterclass | Drawing tablet and whiteboard software | - |
| study guides | Teaching materials and platform | - |

### Game studio

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| port | Console dev kits and test devices | - |
| in-game | Engine and tool licences | - |

### Security company

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| alarm, cctv, monitoring | Alarm monitoring centre | - |
| patrol | Patrol cars | - |

### Construction firm

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| extension, loft | Scaffolding system | one carpenter |
| new-build | Excavator 14 t | one site foreman |
| commercial | - | one project manager |

### Electrical contractor

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| ev charger | Fitted vans | - |
| rewire, fuse | - | one general helper |

### Plumbing firm

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| bathroom, replacement | - | one general helper |
| leak | Drain camera and leak detector | - |

### Engineering and architecture office

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| design | - | one architect |
| permit | CAD/BIM licences | - |

### Furniture workshop

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| kitchen, wardrobe, fit-out | Finishing booth | one salesperson |
| restoration | Finishing booth | - |
| flat-pack | Panel saw and edge bander | - |

### Salmon farm

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| smoked, roe, ready meals | - | one machine operator |
| farm visits | Work boats | - |

### Manufacturing factory

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| prototype | - | one engineer |
| quality inspection | Quality lab and measuring | - |
| assembly, packaging | Robot cell and automation | - |

### Taxi service

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| airport, tourist, school | Taxi cars (electric estate) | - |
| corporate | Dispatch app and meters | - |

### Courier and last-mile delivery

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| bulk, returns | Sorting line and scanners | - |
| signature | Routing and tracking software | - |

### Freight trucking

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| hazardous | Fleet and tachograph system | - |
| groupage | Trailers | - |

### Shipping company

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| reefer | Navigation and safety systems | - |
| port handling | Port and crane agreements | - |
| time charter | - | one ship / plant engineer |

### Regional airline

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| business cabin | - | one cabin crew |
| charter | Crew simulator access | - |
| ancillar | Flight operations system | - |

### Warehouse and fulfilment

| Product name contains | Equipment needed | Staff needed |
|---|---|---|
| pick and pack, returns | Packing stations and conveyor | - |
| cross-dock | Forklifts and reach trucks | - |
| kitting | Handheld scanners and printers | - |
| inventory reporting | Warehouse management software | - |
