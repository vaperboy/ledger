# My look and Company look

Branch `claude/w-m-looks`. The app is not compiled and no app or UI test has run (no Mac). Engine tests run on Linux: see the last section.

## Screens

| Picture | State |
|---|---|
| my-look/1 My look | Built (WardrobeView). Bare tiles, a tick on what is used, a price on what is not owned |
| my-look/2 Try on | The existing try-on page. Box chance line added under "how you get it" |
| my-look/3 Bank card | Card and Home show the tried card; the list stays the cards |
| my-look/4 Backdrop | The page wears the tried backdrop; Home shows the net worth card, Profile your card |
| my-look/5 Your look in the Store | Built by the store builder |
| my-look/6 Name, card and more | Built, with pictures on the rows |
| my-look/7a, 7b My things, Clothes | Built. Emblems and Card pictures are two rows |
| company-customize 1 (24 Dec) menu | Built, without the Colour tile (D121, D114): CompanyLookPage. The company name always stands under the title |
| company-customize 3, 4 Logo, Banner | Built: card, Company page and Block in Group, tabs, row; "Use it" top right |
| company-customize 5 Name and sign | Built: the inside of the shop with the sign over its lower edge, name row, Sign, Lettering, Save the sign, "Use it" top right once something changed |
| company-customize 6 to 9 Walls, Roof, Season, Styles | Built: one page per part, big building, tiles, Undo and Paint/Build/Get, "Use it" top right when what you picked is yours |
| company-customize 10 Where it shows | Built: building, "One look, everywhere", five rows |
| company-look (25 Dec) all logos, all banners, logo locked, banner buy, name wait, new name, switch | Built, for the states 24 Dec did not draw |
| company-look/start, start-shop, home-card, map | Other builders |

Second stage: no sheets for this part.

## One way in (docs/qa/ONE_WAY_IN.md, looks, with D123)

| Row | State |
|---|---|
| StatsPanel and the Records tab | Not done, on purpose: the owner's answer to Q2 is that Results and Records stay as they are |
| "My look" on Profile | Kept and now the only button there (Q3): full width under the companies. It holds try-on, clothes, hair and face, and behind "Name, card and more" name and emblem, card picture, bank card, backdrop and My things |
| YourCardView and Share in the header | Done. "Where players see it", badges and Share are on Name, card and more |
| Rename by tapping the name | Done. The "username is taken" warning has a button to Name and emblem |
| Group name row | Done, with one condition: it stays on the Profile until Group opens at level 7, because the name on Group is not reachable before that |
| Sign-in buttons on Profile | Done. Settings, Account offers every choice and names the friend code and the online world. A guest's Friends row opens Friends, which shows the sign-in there |
| Settings row on Profile | Done. Settings is on Phone, which is open from the start |
| Level bar opens nothing | Done. The level ladder is in Goals, Missions |
| Year trophy tiles open nothing | Done on Profile and Group. Trophies shows "Won N years" and the first date (the game keeps only the first) |
| "My look" and "Settings" on "Which company?" | Done |
| "Company logos and pictures" in My look | Done. The brush also stands on the page of a company being set up, where it was missing. "For your companies" in My things only counts, and says where the brush is |
| MyClothesPage and My things | Kept (Q9). "Sell it" goes to the item's own sale page; now also for bank cards, backdrops, card pictures and emblems that may be traded. What you wear says how to free it first. My things shows a picture per row |
| Prices in My look open StoreLookPage | Not done: Q9 keeps selling and buying on both sides, as drawn in my-look/2 |

Also removed, because they were second ways in: the Company look row on Growth, and the building look with part tabs behind "Improve this place" (its row "Walls, roof and season", and Improve on a place you own, open Company look), and the second page for a new company name. "Use it now" on something for a company opens that company's look.

Second reader, nothing-lost check:
- "Show me" on a company backdrop or company card from a box or a reward opened My look, which holds nothing for a company any more. It opens Company look now; without a company there is no button, only "Start a company to use it."
- "Walls, roof and season" on Improve this place opens Company look on top of that page itself, not through the tab's route, because the place page is reached outside that route.
- The Friends row of somebody who is offline or still connecting says "Shown once you are online" again; "Sign in to add friends" shows only to who can sign in.
- Open, money part: Group, More has a "Year trophies" row to the same Trophies page as the row on the Profile. The Group sheet of 25 December draws it.
- Architect styles can also be put on from the Style page of a building you own (Map). That is its own page, not a link to Company look.

Joined with next-build batch 42:
- "Change look" on Home is gone (home part).
- The Store's line about clothes and hair is words now, not a link.
- "Look" in company Settings shows only for a closed company, whose page has no brush. Company-pages-2 picture 21 draws it for an open one; D123 is newer and wins.

Left to other parts:
- The Profile row in Settings: phone part.
- "Name" in company Settings opens the same new-name page as Name and sign in Company look. One page, two ways to it: picture 21 draws the row, so it stands until the company part or the owner decides.

## What differs from the pictures
- The Logo, Banner and Name tabs are three, not four: no Colour (D121).
- The name is a row that opens New name, not a text field: a new name costs money and has a wait, so it is asked on its own page.
- The player card is the existing upright card, not the drawn wide one with company logos and badge.
- No "You paid N gold" line: the game does not keep what was paid.
- The Badges row has no destination: no page lists pass badges.
- "See the box" for a logo opens the Store front: no box gives logos yet (nothing calls `grantLogo`).
- The nine flat logos are not painted again (no picture tools in this task).
- "Use it" top right on Walls, Roof and Styles shows only for something you own; what costs money keeps its price on the bottom button.

## Older mockups (docs/qa/OLDER_MOCKUPS.md, looks)
- The pages where the 24 Dec picture counts are listed in the table above.
- The one gap is built: "Where players see it" lists each company you have for sale with its price, and each offer you sent that still runs. Without a sale or an offer those rows are not there. The offer row shows the amount, not how long ago it was sent: the server does not give that time.

## D114
- Logos: every company wears a drawn logo. An old save with a symbol mark or nothing gets a fitting free drawn logo by kind of business (`LogoCatalogue.fitting`). The old fields are kept in the save.
- Colours: from the banner worn; with no banner, from the kind of business. The Colour tab and the founding colour dots are gone.
- Removals are in `native/plans/REMOVALS.md`.
- `GameEngine.businessMark` now always returns nil. It is kept because other branches call it; remove it after the join.

## Faults (docs/qa/screens34/store-profile-look.md)
| Fault | State | Test |
|---|---|---|
| 53 logo tile does not match what is worn | Fixed by the rebuild | testEveryCompanyTileIsADrawnLogo |
| 54 logos named after trades | Fixed: no trade symbols are offered | testEveryCompanyTileIsADrawnLogo, testEveryCompanyWearsADrawnLogo |
| 55 rename warning | Fixed | testTheWaitForANewNameSaysWhenItCanChange |
| 154 half-cut row over the bar | Fixed: the pages scroll | FeatureToursWardrobe testT37c |
| 165, 174 "Trophy shelf" | Fixed: "Cards and collectibles", "No. 912 of 1,500" | testTheShelfIsNamedForWhatItHolds, testAPieceNumberReadsAsANumberWithAThousandsMark |
| 166 trophies listed twice | Fixed | FeatureToursWardrobe testT37c |
| 167 small cards with symbols | Fixed | testAPaintedCardWearsNoSymbolAndFillsItsNiche |
| 168 header over scrolled Profile | Fixed in code, no test: needs a picture | none |
| 175 thousands mark | Fixed | testAPieceNumberReadsAsANumberWithAThousandsMark (copy number only) |
| 176 "logo" and "icon" | Fixed by the rebuild | testTheCompanyMenuHasEightWaysInAndNoColourOne |
| 246 pills at largest text | Fixed | testTheGoldPillAndProfilePillGrowWithLargeText (profile pill only) |

The other faults in that file are Store, pass and money-pack faults and belong to the store builder. The app tests were written with the fix and have not run, so none was seen to fail first.

## CLICKER_DESIGNS "looks"
- One Company look page (company-look), with a confirm page before a new name.
- "Behind your pages. The Map and phone apps keep their own colours." and "Use it".
- Backdrop, Card picture, Banner; "City night" and "Evening city"; the starting card is "First card".
- Try-on of a box item: "Elite box, 260 gold: 15 in 100 win a Legendary, one of 6", counted from the box data.
- For the store builder: use the same names and sentence on store/card and store/backdrop, and using a bank card there should store it the same way.

## OWNER_SHOTS_LEFT
- 247 soft building pictures: a picture is shown at most 1.5 times its own size. Sharper tiles are listed in `docs/qa/ART_NEEDED.md`.

## Second reader round
Fixed: a bought card, backdrop, card picture or emblem is picked when "Use it now" opens its page; a bank card tried on Home stays on Home; a locked hair or face tried on is never worn with a later choice; the skip button names the price and the gold; the Card picture row reads painted cards too; logos keep their names and carry a tick; "No banner" says "Your own rooms"; building tiles say what is chosen; the rating says "of 5".

## Likely places for compile errors
- `Features/Wardrobe/CompanyLookPage.swift`, `CompanyLookModel.swift`, `MyLookPages.swift`, `WardrobeView.swift`.
- `LedgerTests/CompanyLookTests.swift`, `NavStoreTests.swift`; the edited UI tours.

## Joining with other branches
- `Features/Wardrobe/WardrobeBusinessPart.swift` and `WardrobeYouPart.swift` are deleted here; other branches that still edit them will conflict.
- `Features/Founding/FoundCompanySteps.swift`: the colour block is removed; the start builder rewrites the same step.

## Not checked
- The one-way-in changes and the reworked Name and sign and building pages: nothing compiled, no app test run.
- Anything that needs a picture: layout on iPhone 17e and 18 Pro Max, large text, the look of every page.

## Checks run
- One-way-in round, joined with next-build after batch 42: parse check, import check, design guard (0 findings), file map, keep guard. No compile, no app or UI test, no engine test (the engine is not changed).
- Engine tests on the joined tree (with claude/next-build batch 38): ItemModels, CosmeticCatalog, SupplierProfile, AuctionRules, CardCatalog, BankCardSkin, FoundingFacts, Golden, SaveVersion: 142 tests, 0 failures. The full engine suite was not run.
- `SupplierProfileTests.testTheProfileCarriesTheBackdropAndLogoTheOwnerPicked` failed because it looked for a company backdrop among the running season's rewards only; it now also looks among the gold ones.
- `SupplierProfileTests.testCheaperThanGovernmentFactNeedsALowerPrice` failed before the last join on "20 %" against "20%" (number style, not this part).
- Parse check of the changed app files, design guard, import check, keep guard, file map.
- Where it says "shared More line": the company look uses `MBMoreLine` and `MBFeedbackRow` like the other rebuilt pages.
- After that round claude/next-build batch 39 was joined without conflicts. Keep guard, design guard, import check and a parse of the look, founding and cosmetics files passed; engine tests were not run again.
