# Way-back walk

Build: origin/claude/mac-fixes 7bf0ed0a2 (batch 44), iOS 27 simulator. Test: `native/App/LedgerUITests/WayBackWalkTests.swift`. Partial: stopped to free the Mac. Phone apps (rich game) and company pages (fresh game) were walked.

Pictures are on the test Mac only. These are the test's own readings; the hand-checked faults are listed first. "stayed" for a swipe on a popup is expected.

## What changed since the older walk

Faults found on next-build b789dc565 that this walk no longer finds (the test's readings, not checked by eye):

- Company, Manage, Customers: Back now returns to Manage.
- Bank, Tax: Back now returns to the Bank.
- Insurance, a company: Back now returns to the list.

Still landing on the phone's home screen, and probably intended because these are tabs inside an app, not pages: Invest tab, Luxury showroom tab, Inbox filters. "Choose a city" still ignores the edge swipe.

The Map was not walked: its controls were redesigned and the test cannot find the old list button.

## Every door walked

| Game | Door | Way back seen | Back lands | Swipe lands | Picture (back) |
|---|---|---|---|---|---|
| fresh | company Manage | yes: back-button | somewhere else (-) | somewhere else (-) | fresh-007-company-Manage-back.png |
| rich | phone Inbox > inbox-filter-All | yes: back-button | somewhere else (Phone) | somewhere else (Phone) | rich-127-phone-Inbox-inbox-filter-All-back.png |
| rich | phone Inbox > inbox-filter-Needs you | yes: back-button | somewhere else (Phone) | somewhere else (Phone) | rich-133-phone-Inbox-inbox-filter-Needs-you-back.png |
| rich | phone Invest > market-tab-Invest | yes: back-button | somewhere else (Phone) | one step back | rich-051-phone-Invest-market-tab-Invest-back.png |
| rich | phone Luxury > luxury-tab-showroom | yes: back-button | somewhere else (Phone) | somewhere else (Phone) | rich-071-phone-Luxury-luxury-tab-showroom-back.png |
| fresh | phone Bank > header-menu | yes: popup-close | one step back | stayed | fresh-046-phone-Bank-header-menu-back.png |
| rich | city picker | yes: popup-close | one step back | stayed | rich-004-city-picker-back.png |
| rich | phone AirStay > header-menu | yes: popup-close | one step back | stayed | rich-099-phone-AirStay-header-menu-back.png |
| rich | phone Bank > bank-tab-Tax > header-menu | yes: popup-close | one step back | stayed | rich-023-phone-Bank-bank-tab-Tax-header-menu-back.png |
| rich | phone Bank > header-menu | yes: popup-close | one step back | stayed | rich-015-phone-Bank-header-menu-back.png |
| rich | phone Invest | yes: back-button | one step back | stayed | rich-043-phone-Invest-back.png |
| rich | phone Invest > header-menu | yes: popup-close | one step back | stayed | rich-047-phone-Invest-header-menu-back.png |
| rich | phone Invest > market-tab-Invest > header-menu | yes: popup-close | one step back | stayed | rich-055-phone-Invest-market-tab-Invest-header-menu-back.png |
| rich | phone Marketplace > header-menu | yes: popup-close | one step back | stayed | rich-083-phone-Marketplace-header-menu-back.png |
| rich | phone Marketplace > mk-shop > mk-buy | yes: popup-close | one step back | stayed | rich-091-phone-Marketplace-mk-shop-mk-buy-back.png |
| rich | phone Profile > header-menu | yes: popup-close | one step back | stayed | rich-143-phone-Profile-header-menu-back.png |
| rich | phone Rankings > header-menu | yes: popup-close | one step back | stayed | rich-113-phone-Rankings-header-menu-back.png |
| fresh | Manage > company-customise | yes: back-button | one step back | one step back | fresh-011-Manage-company-customise-back.png |
| fresh | Manage > company-settings | yes: back-button | one step back | one step back | fresh-035-Manage-company-settings-back.png |
| fresh | Manage > manage-customers | yes: back-button | one step back | one step back | fresh-031-Manage-manage-customers-back.png |
| fresh | Manage > manage-equipment | yes: back-button | one step back | one step back | fresh-019-Manage-manage-equipment-back.png |
| fresh | Manage > manage-marketing | yes: back-button | one step back | one step back | fresh-027-Manage-manage-marketing-back.png |
| fresh | Manage > manage-suppliers | yes: back-button | one step back | one step back | fresh-023-Manage-manage-suppliers-back.png |
| fresh | Manage > manager-row | yes: back-button | one step back | one step back | fresh-015-Manage-manager-row-back.png |
| fresh | company from Home | yes: back-button | one step back | one step back | fresh-003-company-from-Home-back.png |
| fresh | phone Bank | yes: back-button | one step back | one step back | fresh-042-phone-Bank-back.png |
| fresh | phone Bank > bank-tab-Tax | yes: back-button | one step back | one step back | fresh-050-phone-Bank-bank-tab-Tax-back.png |
| rich | phone AirStay | yes: back-button | one step back | one step back | rich-095-phone-AirStay-back.png |
| rich | phone Bank | yes: back-button | one step back | one step back | rich-011-phone-Bank-back.png |
| rich | phone Bank > bank-tab-Tax | yes: back-button | one step back | one step back | rich-019-phone-Bank-bank-tab-Tax-back.png |
| rich | phone Inbox | yes: back-button | one step back | one step back | rich-123-phone-Inbox-back.png |
| rich | phone Insurance | yes: back-button | one step back | one step back | rich-027-phone-Insurance-back.png |
| rich | phone Insurance > atlas-claims-open | yes: back-button | one step back | one step back | rich-039-phone-Insurance-atlas-claims-open-back.png |
| rich | phone Insurance > atlas-company | yes: back-button | one step back | one step back | rich-031-phone-Insurance-atlas-company-back.png |
| rich | phone Insurance > atlas-company > atlas-company-1016 | yes: back-button | one step back | one step back | rich-035-phone-Insurance-atlas-company-atlas-company-1016-back.png |
| rich | phone Luxury | yes: back-button | one step back | one step back | rich-059-phone-Luxury-back.png |
| rich | phone Luxury > luxury-hero | yes: back-button | one step back | one step back | rich-063-phone-Luxury-luxury-hero-back.png |
| rich | phone Luxury > luxury-hero > luxury-confirm | yes: back-button | one step back | one step back | rich-067-phone-Luxury-luxury-hero-luxury-confirm-back.png |
| rich | phone Luxury > luxury-tab-showroom > luxury-hero | yes: back-button | one step back | one step back | rich-075-phone-Luxury-luxury-tab-showroom-luxury-hero-back.png |
| rich | phone Marketplace | yes: back-button | one step back | one step back | rich-079-phone-Marketplace-back.png |
| rich | phone Marketplace > mk-shop | yes: back-button | one step back | one step back | rich-087-phone-Marketplace-mk-shop-back.png |
| rich | phone Profile | yes: back-button | one step back | one step back | rich-139-phone-Profile-back.png |
| rich | phone Profile > profile-company-1016 | yes: back-button | one step back | one step back | rich-147-phone-Profile-profile-company-1016-back.png |
| rich | phone Profile > profile-company-1016 > company-customise | yes: back-button | one step back | one step back | rich-151-phone-Profile-profile-company-1016-company-customise-back.png |
| rich | phone Rankings | yes: back-button | one step back | one step back | rich-109-phone-Rankings-back.png |
| rich | phone Rankings > board-find-friends | yes: back-button | one step back | one step back | rich-117-phone-Rankings-board-find-friends-back.png |
| rich | phone Settings | yes: back-button | one step back | one step back | rich-155-phone-Settings-back.png |
| rich | phone Settings > settings-account | yes: back-button | one step back | one step back | rich-159-phone-Settings-settings-account-back.png |
| rich | phone Settings > settings-notifications | yes: back-button | one step back | one step back | rich-165-phone-Settings-settings-notifications-back.png |

## Switching tabs and coming back

- rich, map list: 
- rich, map records: 
- rich, company Manage: kept
- rich, phone Bank: kept

## Next day from a company sub-page

- fresh, company-customise: no Next day button here
- fresh, company-tab-dashboard: no Next day button here
- fresh, company-tab-manage: no Next day button here
