# Way-back walk

Build: origin/claude/next-build b789dc565, iOS 27 simulator. Test: `native/App/LedgerUITests/WayBackWalkTests.swift`. **Partial: the walk is still running** (rich company and parts of both maps are missing).

Pictures are on the test Mac only; they are not pushed.

## Confirmed from pictures

| Game | Door | What happens on Back |
|---|---|---|
| fresh | Manage > manage-customers | Home, not Manage |
| fresh | city picker | back button right, edge swipe does nothing |
| fresh | list row free place | the map, not the list |
| fresh | own place | the map, not the list |
| fresh | phone Bank > bank-tab-Tax | phone home screen, not the Bank |
| rich | city picker | back button right, edge swipe does nothing |
| rich | list row free place | the map, not the list |
| rich | own place | the map, not the list |
| rich | phone Bank > bank-tab-Tax | phone home screen, not the Bank |
| rich | phone Insurance > atlas-company > atlas-company-1016 | phone home screen, not the company list |

## Every door walked

"stayed" for a swipe on a popup is expected. Rows not listed above are the test's own reading and have not been checked by eye.

| Game | Door | Way back seen | Back lands | Swipe lands | Picture (back) |
|---|---|---|---|---|---|
| fresh | Manage > manage-customers | yes: back-button | somewhere else | somewhere else | fresh-043-Manage-manage-customers-back.png |
| fresh | city picker | yes: popup-close | one step back | stayed | fresh-019-city-picker-back.png |
| fresh | list row free place | yes: city-place-close | stayed | stayed | fresh-007-list-row-free-place-back.png |
| fresh | own place | yes: city-place-close | stayed | stayed | fresh-015-own-place-back.png |
| fresh | phone Bank > bank-tab-Tax | yes: back-button | somewhere else | somewhere else | fresh-066-phone-Bank-bank-tab-Tax-back.png |
| rich | city picker | yes: popup-close | one step back | stayed | rich-019-city-picker-back.png |
| rich | list row free place | yes: city-place-close | stayed | stayed | rich-007-list-row-free-place-back.png |
| rich | own place | yes: city-place-close | stayed | stayed | rich-015-own-place-back.png |
| rich | phone Bank > bank-tab-Tax | yes: back-button | somewhere else | somewhere else | rich-011-phone-Bank-bank-tab-Tax-back.png |
| rich | phone Insurance > atlas-company > atlas-company-1016 | yes: back-button | somewhere else | somewhere else | rich-027-phone-Insurance-atlas-company-atlas-company-1016-back.png |
| fresh | company Manage | yes: back-button | somewhere else | somewhere else | fresh-007-company-Manage-back.png |
| fresh | Manage > manage-growth | yes: popup-close | one step back | stayed | fresh-047-Manage-manage-growth-back.png |
| fresh | map list mode | yes: same button again | one step back | stayed | fresh-003-map-list-mode-back.png |
| fresh | phone Bank > bank-tab-Tax > header-menu | yes: popup-close | one step back | stayed | fresh-070-phone-Bank-bank-tab-Tax-header-menu-back.png |
| fresh | phone Bank > header-menu | yes: popup-close | one step back | stayed | fresh-062-phone-Bank-header-menu-back.png |
| fresh | phone Insurance > header-menu | yes: popup-close | one step back | stayed | fresh-082-phone-Insurance-header-menu-back.png |
| fresh | phone Invest > header-menu | yes: popup-close | one step back | stayed | fresh-090-phone-Invest-header-menu-back.png |
| rich | map list mode | yes: same button again | one step back | stayed | rich-003-map-list-mode-back.png |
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
| fresh | phone Bank | yes: back-button | one step back | one step back | fresh-058-phone-Bank-back.png |
| fresh | phone Insurance | yes: back-button | one step back | one step back | fresh-074-phone-Insurance-back.png |
| fresh | phone Insurance > atlas-claims-open | yes: back-button | one step back | one step back | fresh-078-phone-Insurance-atlas-claims-open-back.png |
| fresh | phone Invest | yes: back-button | one step back | one step back | fresh-086-phone-Invest-back.png |
| fresh | see the place | yes: city-place-page | one step back | one step back | fresh-011-see-the-place-back.png |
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
