# Way-back walk

Build: origin/claude/next-build b789dc565, iOS 27 simulator. Test: `native/App/LedgerUITests/WayBackWalkTests.swift`. Rich game complete for map, company, phone and tabs; the fresh game's map and part of its phone apps are missing. Older build: see the batch 39 walk for the current one.

Pictures are on the test Mac only. These are the test's own readings; the hand-checked faults are listed first. "stayed" for a swipe on a popup is expected.

## Confirmed from pictures

| Game | Door | What happens on Back |
|---|---|---|
| rich and fresh | Manage > Customers | Home, not Manage |
| rich and fresh | a place opened from the Map list | closing it shows the map, not the list |
| rich and fresh | Bank > Tax | phone home screen, not the Bank |
| rich | Insurance > a company | phone home screen, not the company list |
| rich and fresh | Choose a city | back button right, edge swipe does nothing |

## Every door walked

| Game | Door | Way back seen | Back lands | Swipe lands | Picture (back) |
|---|---|---|---|---|---|
| fresh | Manage > manage-customers | yes: back-button | somewhere else (-) | somewhere else (-) | fresh-043-Manage-manage-customers-back.png |
| fresh | company Manage | yes: back-button | somewhere else (-) | somewhere else (-) | fresh-007-company-Manage-back.png |
| fresh | phone Bank > bank-tab-Tax | yes: back-button | somewhere else (Phone) | somewhere else (Phone) | fresh-066-phone-Bank-bank-tab-Tax-back.png |
| rich | Manage > manage-customers | yes: back-button | somewhere else (-) | somewhere else (-) | rich-229-Manage-manage-customers-back.png |
| rich | build-rent-place > rent-place-9746 | yes: back-button | somewhere else (Map) | somewhere else (Map) | rich-310-build-rent-place-rent-place-9746-back.png |
| rich | build-rent-place > rent-place-city:UK.lon.1.2.10.1 | yes: back-button | somewhere else (Map) | somewhere else (Map) | rich-314-build-rent-place-rent-place-city-UK-lon-1-2-10-1-back.png |
| rich | company Manage | yes: back-button | somewhere else (-) | somewhere else (-) | rich-197-company-Manage-back.png |
| rich | phone Bank > bank-tab-Tax | yes: back-button | somewhere else (Phone) | somewhere else (Phone) | rich-011-phone-Bank-bank-tab-Tax-back.png |
| rich | phone Insurance > atlas-company > atlas-company-1016 | yes: back-button | somewhere else (Phone) | somewhere else (Phone) | rich-027-phone-Insurance-atlas-company-atlas-company-1016-back.png |
| fresh | Manage > manage-growth | yes: popup-close | one step back | stayed | fresh-047-Manage-manage-growth-back.png |
| fresh | city picker | yes: popup-close | one step back | stayed | fresh-019-city-picker-back.png |
| fresh | list row free place | yes: city-place-close | stayed | stayed | fresh-007-list-row-free-place-back.png |
| fresh | map list mode | yes: same button again | one step back | stayed | fresh-003-map-list-mode-back.png |
| fresh | own place | yes: city-place-close | stayed | stayed | fresh-015-own-place-back.png |
| fresh | phone AirStay > header-menu | yes: popup-close | one step back | stayed | fresh-177-phone-AirStay-header-menu-back.png |
| fresh | phone Bank > bank-tab-Tax > header-menu | yes: popup-close | one step back | stayed | fresh-070-phone-Bank-bank-tab-Tax-header-menu-back.png |
| fresh | phone Bank > header-menu | yes: popup-close | one step back | stayed | fresh-062-phone-Bank-header-menu-back.png |
| fresh | phone Inbox > header-menu | yes: popup-close | one step back | stayed | fresh-207-phone-Inbox-header-menu-back.png |
| fresh | phone Insurance > header-menu | yes: popup-close | one step back | stayed | fresh-082-phone-Insurance-header-menu-back.png |
| fresh | phone Invest > header-menu | yes: popup-close | one step back | stayed | fresh-090-phone-Invest-header-menu-back.png |
| fresh | phone Invest > market-tab-Invest > header-menu | yes: popup-close | one step back | stayed | fresh-129-phone-Invest-market-tab-Invest-header-menu-back.png |
| fresh | phone Marketplace > header-menu | yes: popup-close | one step back | stayed | fresh-155-phone-Marketplace-header-menu-back.png |
| fresh | phone Marketplace > mk-shop > mk-buy | yes: popup-close | one step back | stayed | fresh-163-phone-Marketplace-mk-shop-mk-buy-back.png |
| fresh | phone Rankings > board-view-nearby > header-menu | yes: popup-close | one step back | stayed | fresh-191-phone-Rankings-board-view-nearby-header-menu-back.png |
| fresh | phone Rankings > header-menu | yes: popup-close | one step back | stayed | fresh-185-phone-Rankings-header-menu-back.png |
| rich | Manage > manage-growth | yes: popup-close | one step back | stayed | rich-233-Manage-manage-growth-back.png |
| rich | city picker | yes: popup-close | one step back | stayed | rich-019-city-picker-back.png |
| rich | list row free place | yes: city-place-close | stayed | stayed | rich-007-list-row-free-place-back.png |
| rich | map list mode | yes: same button again | one step back | stayed | rich-003-map-list-mode-back.png |
| rich | own place | yes: city-place-close | stayed | stayed | rich-015-own-place-back.png |
| rich | phone AirStay > header-menu | yes: popup-close | one step back | stayed | rich-095-phone-AirStay-header-menu-back.png |
| rich | phone Bank > bank-tab-Tax > header-menu | yes: popup-close | one step back | stayed | rich-015-phone-Bank-bank-tab-Tax-header-menu-back.png |
| rich | phone Bank > header-menu | yes: popup-close | one step back | stayed | rich-007-phone-Bank-header-menu-back.png |
| rich | phone Inbox > header-menu | yes: popup-close | one step back | stayed | rich-125-phone-Inbox-header-menu-back.png |
| rich | phone Invest > header-menu | yes: popup-close | one step back | stayed | rich-039-phone-Invest-header-menu-back.png |
| rich | phone Invest > market-tab-Invest > header-menu | yes: popup-close | one step back | stayed | rich-045-phone-Invest-market-tab-Invest-header-menu-back.png |
| rich | phone Marketplace > header-menu | yes: popup-close | one step back | stayed | rich-073-phone-Marketplace-header-menu-back.png |
| rich | phone Marketplace > mk-shop > mk-buy | yes: popup-close | one step back | stayed | rich-081-phone-Marketplace-mk-shop-mk-buy-back.png |
| rich | phone Profile > header-menu | yes: popup-close | one step back | stayed | rich-136-phone-Profile-header-menu-back.png |
| rich | phone Rankings > board-view-nearby > header-menu | yes: popup-close | one step back | stayed | rich-109-phone-Rankings-board-view-nearby-header-menu-back.png |
| rich | phone Rankings > header-menu | yes: popup-close | one step back | stayed | rich-103-phone-Rankings-header-menu-back.png |
| fresh | Manage > company-customise | yes: back-button | one step back | one step back | fresh-011-Manage-company-customise-back.png |
| fresh | Manage > company-settings | yes: back-button | one step back | one step back | fresh-015-Manage-company-settings-back.png |
| fresh | Manage > manage-equipment | yes: back-button | one step back | one step back | fresh-031-Manage-manage-equipment-back.png |
| fresh | Manage > manage-licences | yes: back-button | one step back | one step back | fresh-023-Manage-manage-licences-back.png |
| fresh | Manage > manage-marketing | yes: back-button | one step back | one step back | fresh-039-Manage-manage-marketing-back.png |
| fresh | Manage > manage-places | yes: back-button | one step back | one step back | fresh-027-Manage-manage-places-back.png |
| fresh | Manage > manage-services | yes: back-button | one step back | one step back | fresh-051-Manage-manage-services-back.png |
| fresh | Manage > manage-suppliers | yes: back-button | one step back | one step back | fresh-035-Manage-manage-suppliers-back.png |
| fresh | Manage > manager-row | yes: back-button | one step back | one step back | fresh-019-Manage-manager-row-back.png |
| fresh | company from Home | yes: back-button | one step back | one step back | fresh-003-company-from-Home-back.png |
| fresh | overview panel | yes: build-overview-close | one step back | one step back | fresh-023-overview-panel-back.png |
| fresh | phone AirStay | yes: back-button | one step back | one step back | fresh-167-phone-AirStay-back.png |
| fresh | phone Bank | yes: back-button | one step back | one step back | fresh-058-phone-Bank-back.png |
| fresh | phone Inbox | yes: back-button | one step back | one step back | fresh-195-phone-Inbox-back.png |
| fresh | phone Insurance | yes: back-button | one step back | one step back | fresh-074-phone-Insurance-back.png |
| fresh | phone Insurance > atlas-claims-open | yes: back-button | one step back | one step back | fresh-078-phone-Insurance-atlas-claims-open-back.png |
| fresh | phone Invest | yes: back-button | one step back | one step back | fresh-086-phone-Invest-back.png |
| fresh | phone Luxury | yes: back-button | one step back | one step back | fresh-133-phone-Luxury-back.png |
| fresh | phone Luxury > luxury-hero | yes: back-button | one step back | one step back | fresh-137-phone-Luxury-luxury-hero-back.png |
| fresh | phone Marketplace | yes: back-button | one step back | one step back | fresh-151-phone-Marketplace-back.png |
| fresh | phone Marketplace > mk-shop | yes: back-button | one step back | one step back | fresh-159-phone-Marketplace-mk-shop-back.png |
| fresh | phone Rankings | yes: back-button | one step back | one step back | fresh-181-phone-Rankings-back.png |
| fresh | see the place | yes: city-place-page | one step back | one step back | fresh-011-see-the-place-back.png |
| rich | Manage > company-customise | yes: back-button | one step back | one step back | rich-201-Manage-company-customise-back.png |
| rich | Manage > company-settings | yes: back-button | one step back | one step back | rich-205-Manage-company-settings-back.png |
| rich | Manage > manage-equipment | yes: back-button | one step back | one step back | rich-217-Manage-manage-equipment-back.png |
| rich | Manage > manage-marketing | yes: back-button | one step back | one step back | rich-225-Manage-manage-marketing-back.png |
| rich | Manage > manage-places | yes: back-button | one step back | one step back | rich-213-Manage-manage-places-back.png |
| rich | Manage > manage-services | yes: back-button | one step back | one step back | rich-237-Manage-manage-services-back.png |
| rich | Manage > manage-suppliers | yes: back-button | one step back | one step back | rich-221-Manage-manage-suppliers-back.png |
| rich | Manage > manager-row | yes: back-button | one step back | one step back | rich-209-Manage-manager-row-back.png |
| rich | build-buy-plot | yes: back-button | one step back | one step back | rich-248-build-buy-plot-back.png |
| rich | build-buy-plot > land-city | yes: popup-close | one step back | one step back | rich-300-build-buy-plot-land-city-back.png |
| rich | build-city-rentals | yes: popup-close | one step back | one step back | rich-244-build-city-rentals-back.png |
| rich | build-events | yes: back-button | one step back | one step back | rich-272-build-events-back.png |
| rich | build-landmarks | yes: back-button | one step back | one step back | rich-268-build-landmarks-back.png |
| rich | build-landmarks > landmark-airport | yes: back-button | one step back | one step back | rich-322-build-landmarks-landmark-airport-back.png |
| rich | build-landmarks > landmark-bridge | yes: back-button | one step back | one step back | rich-318-build-landmarks-landmark-bridge-back.png |
| rich | build-my-home | yes: back-button | one step back | one step back | rich-264-build-my-home-back.png |
| rich | build-my-home > homes-build | yes: back-button | one step back | one step back | rich-296-build-my-home-homes-build-back.png |
| rich | build-rent-place | yes: back-button | one step back | one step back | rich-252-build-rent-place-back.png |
| rich | build-together | yes: shared-city-page | one step back | one step back | rich-260-build-together-back.png |
| rich | city-records-open | yes: back-button | one step back | one step back | rich-256-city-records-open-back.png |
| rich | city-records-open > city-records | yes: city-contest-page | one step back | one step back | rich-292-city-records-open-city-records-back.png |
| rich | company from Home | yes: back-button | one step back | one step back | rich-193-company-from-Home-back.png |
| rich | layer customers | yes: same button again | one step back | one step back | rich-276-layer-customers-back.png |
| rich | layer free | yes: same button again | one step back | one step back | rich-288-layer-free-back.png |
| rich | layer noise | yes: same button again | one step back | one step back | rich-284-layer-noise-back.png |
| rich | layer prices | yes: same button again | one step back | one step back | rich-280-layer-prices-back.png |
| rich | overview panel | yes: build-overview-close | one step back | one step back | rich-023-overview-panel-back.png |
| rich | phone AirStay | yes: back-button | one step back | one step back | rich-085-phone-AirStay-back.png |
| rich | phone Bank | yes: back-button | one step back | one step back | rich-003-phone-Bank-back.png |
| rich | phone Inbox | yes: back-button | one step back | one step back | rich-113-phone-Inbox-back.png |
| rich | phone Insurance | yes: back-button | one step back | one step back | rich-019-phone-Insurance-back.png |
| rich | phone Insurance > atlas-claims-open | yes: back-button | one step back | one step back | rich-031-phone-Insurance-atlas-claims-open-back.png |
| rich | phone Insurance > atlas-company | yes: back-button | one step back | one step back | rich-023-phone-Insurance-atlas-company-back.png |
| rich | phone Invest | yes: back-button | one step back | one step back | rich-035-phone-Invest-back.png |
| rich | phone Luxury | yes: back-button | one step back | one step back | rich-049-phone-Luxury-back.png |
| rich | phone Luxury > luxury-hero | yes: back-button | one step back | one step back | rich-053-phone-Luxury-luxury-hero-back.png |
| rich | phone Luxury > luxury-hero > luxury-confirm | yes: back-button | one step back | one step back | rich-057-phone-Luxury-luxury-hero-luxury-confirm-back.png |
| rich | phone Marketplace | yes: back-button | one step back | one step back | rich-069-phone-Marketplace-back.png |
| rich | phone Marketplace > mk-shop | yes: back-button | one step back | one step back | rich-077-phone-Marketplace-mk-shop-back.png |
| rich | phone Profile | yes: back-button | one step back | one step back | rich-129-phone-Profile-back.png |
| rich | phone Rankings | yes: back-button | one step back | one step back | rich-099-phone-Rankings-back.png |
| rich | phone Settings | yes: back-button | one step back | one step back | rich-140-phone-Settings-back.png |
| rich | phone Settings > settings-account | yes: back-button | one step back | one step back | rich-144-phone-Settings-settings-account-back.png |
| rich | phone Settings > settings-account > settings-profile | yes: back-button | one step back | one step back | rich-148-phone-Settings-settings-account-settings-profile-back.png |
| rich | phone Settings > settings-notifications | yes: back-button | one step back | one step back | rich-152-phone-Settings-settings-notifications-back.png |
| rich | see the place | yes: city-place-page | one step back | one step back | rich-011-see-the-place-back.png |

## Switching tabs and coming back

- rich, map list: kept
- rich, map records: kept
- rich, company Manage: kept
- rich, phone Bank: kept

## Next day from a company sub-page

- fresh, company-customise: no Next day button here
- fresh, company-settings: no Next day button here
- fresh, company-tab-dashboard: no Next day button here
- rich, company-customise: no Next day button here
- rich, company-settings: no Next day button here
- rich, company-tab-dashboard: no Next day button here
- fresh, company-customise: no Next day button here
- fresh, company-settings: no Next day button here
- fresh, company-tab-dashboard: no Next day button here
