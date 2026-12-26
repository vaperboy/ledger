# Build 79 page pictures

App: `claude/w-80-join` `22f596f00`, Debug build on the iOS 27 simulator. Saves: the showcase saves and tours already in the repository.

`CompanyPeopleActions.swift:108` does not compile at this commit (`MBPalette` has no `appLook`). For these pictures the line reads `palette.ground` in the build copy only; it is not pushed.

A file ending `-2`, `-3` is the same page scrolled further. `-small` is iPhone SE (375 wide) with large text.

| File | Page | State | Name in the tour |
|---|---|---|---|
| p22-today-second.jpg | p22 | today-second | second-company-overview |
| p22-today-self-2.jpg | p22 | today-self | company-overview |
| p22-today-self-v2.jpg | p22 | today-self | company-overview |
| p22-today-self.jpg | p22 | today-self | company-overview-lower |
| p23-manage-2.jpg | p23 | manage | company-manage |
| p23-manage-second-2.jpg | p23 | manage-second | second-company-manage |
| p23-manage-second.jpg | p23 | manage-second | second-company-manage |
| p23-manage-v2.jpg | p23 | manage | company-manage |
| p23-manage.jpg | p23 | manage | company-manage-lower |
| p24-results-2.jpg | p24 | results | company-results-lower |
| p24-results-2.jpg | p24 | results | company-results |
| p24-results-3.jpg | p24 | results | company-results |
| p24-results-v2.jpg | p24 | results | company-results |
| p24-results.jpg | p24 | results | company-results-lower |
| p26-selling-2.jpg | p26 | selling | company-sales |
| p26-selling-second-2.jpg | p26 | selling-second | second-company-sales |
| p26-selling-second.jpg | p26 | selling-second | second-company-sales |
| p26-selling-v2.jpg | p26 | selling | company-sales |
| p26-selling.jpg | p26 | selling | company-sales-lower |
| p27-price-2.jpg | p27 | price | company-sales-item |
| p27-price.jpg | p27 | price | company-sales-item |
| p29-marketing.jpg | p29 | marketing | company-marketing |
| p33-licences.jpg | p33 | licences | company-licences |
| p44-team-second.jpg | p44 | team-second | second-company-team |
| p44-team-v2.jpg | p44 | team | company-team |
| p44-team.jpg | p44 | team | company-team-lower |
| p45-hire.jpg | p45 | hire | company-hire |
| p46-worker-2.jpg | p46 | worker | company-worker |
| p46-worker.jpg | p46 | worker | company-worker |
| p50-perks-2.jpg | p50 | perks | company-perks |
| p50-perks.jpg | p50 | perks | company-perks |
| p64-equipment.jpg | p64 | equipment | company-equipment |
| p66-company-look.jpg | p66 | company-look | company-customise |
| p68-name-and-sign-2.jpg | p68 | name-and-sign | company-customise-name |
| p68-name-and-sign.jpg | p68 | name-and-sign | company-customise-name |

## Steps the tours could not reach

- normal, testC_Company: C20-company-customise-banner: tapping it did not open a page
- normal, testC_Company: C19-company-customise-logo: tapping it did not open a page
- normal, testC_Company: C17-company-partners: no partners card on the overview of this company
