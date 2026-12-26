# One page and one way in (D122)

Owner, 25 Dec 2026: "make sure there aren't duplicates screen and two ways into same features in other entrances".

Made from seven checked areas of the newest game code. Read from code and pictures only: nothing was built or run.
Paths are relative to `native/App/Ledger/Features` unless they start with `Core` or `Design`. Line numbers are from the reading copy of 25 Dec and can move.

How a conflict was settled:
1. D122: one page, one permanent way in.
2. D121: the 24 Dec picture beats the 25 Dec picture for a page drawn in both.
3. If the approved pictures themselves draw two ways and no rule picks one, it is an owner choice (part 4, Q1 to Q10). Those rows show the recommendation, and work on them waits for the answer.
4. A message, an alarm, a "needs doing" row, an empty page or the day report may point at the page, if it opens the same view.
5. One list row part used in two places, or a tap on the thing itself on the Map, is not a duplicate.

## 1. One row per feature

In short: 97 features. 34 have two pages for the same job, 76 have more than one permanent way in (28 of them have both), and 18 rows of dead code stand in part 3.

"Found" says what is wrong today: **two pages** = two pages do the same job, **extra ways** = more than one permanent way in, **both**, or **ok**.

### Home and results

| Feature | The one page | The one way in | May point at it | Found |
|---|---|---|---|---|
| Next day | the date animation (unchanged) | round button | first-steps button while that step is open; iPad dock is the same control | ok |
| Day report | DayReportStage | "Day report" on Home, Today | opens by itself after Next day | ok |
| The whole day | DayReportWholeDay | row "The whole day" in the day report | nothing else | extra ways |
| Results and Records | one Results page, with "All time" below (Q2) | profit line on Home (Q2) | day report | both |
| A question to answer (decision) | one answer page, DecisionPopupCard (Q6) | row in the Inbox | after the day report; bell | both |
| Day offer | DecisionPopupCard, offer page | row in the Inbox | after the day report; bell; company Today card while it runs | ok |
| Goals (Missions) | GoalsApp, Missions | Goals circle on Home | goal row when a reward is ready (Q10); push; day report | extra ways |
| Claiming a reward in Goals | Missions, each goal shown once | its own claim button | Home "Collect" when ready | extra ways |
| Battle Pass progress | GoalsApp, Battle Pass tab | that tab | season row when a step is ready (Q10); Store "Collect it" | extra ways |
| Level map | LevelLadderView | level strip in Goals | a locked page | extra ways |
| Start a business | founding flow `.newCompany` | see Q4 | first steps, free place on the Map, empty pages | extra ways |
| Your companies, full list | GroupCompaniesPage | Group > Companies | company More, "All N companies" | both |
| My look | WardrobeView | brush at the top of Home (Q3) | after winning or buying something to wear | extra ways |
| All apps | Phone | Phone in the bottom bar | nothing | extra ways |
| Feedback | FeedbackSheet | last line of a page's More, and Settings > Help | nothing | ok, see part 5 |

### A company

| Feature | The one page | The one way in | May point at it | Found |
|---|---|---|---|---|
| Run a company | CompanyDetailView (Today, Manage, Results) | its card on Home | "Run the company" in Group; alarms; Map | both |
| A company as an owner | GroupEntityPage (Overview, Boardroom, Owners) | tap the company in Group | "X in Group" in company More | ok once the running parts are gone |
| Company results | Results tab | that tab | alarms | extra ways |
| Company More | CompanySettingsScreen | tile "More" on Manage, as drawn 24 Dec | "N more things need you" | ok, keep one steady button |
| Sales and prices | CompanySales | tile on Manage | alarms | extra ways |
| Customers | CompanyCustomers | tile on Manage | alarms | extra ways |
| Customer reviews | CompanyReviewsPage | Customers > reviews row | a new-review message | both |
| Marketing | MarketingPage | tile on Manage | empty bids; money trouble | extra ways |
| Supplies | CompanySuppliers | tile on Manage | "Order" alarm; Home Today row | extra ways |
| Harbour warehouse | WarehouseScreen | Supplies > More | nothing | extra ways |
| Delivery speed | DeliverySpeedScreen | More of one supply | "Change" on a van tapped on the Map | extra ways |
| Team and hiring | CompanyTeam, then HireWorkersView | tile on Manage | Hire in Group > People when a place is empty; alarms | both |
| Manager | ManagerPage | manager row on Manage | the manager as a person in the Team list; an alarm | extra ways |
| Brand, research, grow | GrowthPage, with franchising in it | company More > Brand and research (Q5) | unlock message | both |
| Franchising (your own name) | FranchisingScreen | company Growth page | message about an applicant | extra ways |
| Take a franchise | FranchisesView | step in the founding flow | nothing | ok |
| Places, here and abroad | Places page; AbroadOptionsView behind it | company More > Places | "Ready to grow"; unlock message | both |
| Licences and papers | one Licences page | company More > Papers and licences | missing-licence alarm | both |
| Owners, dividends | Owners tab in Group | that tab (Q5) | franchising; messages | both |
| Boardroom | Boardroom tab in Group | that tab | gold vote bar | ok |
| Inviting a friend into a company | the Sell page, "A friend" (26 Dec) | Owners > Sell | empty Boardroom, partners card and Partners page still open the invite (JVInvitePage) | extra ways |
| Sell a company or a part of it | SellCompanyPage: how much, then to whom (26 Dec) | Group > the company > Owners > Sell | nothing | ok |
| Company look | CompanyLookPage | brush on the company page | building style on the Map | extra ways |
| Getting ready checklist | CompanySetupScreen as the company page | the company itself | nothing | two pages |

### Group and money

| Feature | The one page | The one way in | May point at it | Found |
|---|---|---|---|---|
| Group name | GroupNameButton | name with the pencil in Group | nothing | extra ways |
| Group people, work, brand, chain, office, goals, who owns what | GroupPageScreen | one row each in Group | messages | ok |
| Offers for a company, hosting | Owners tab | Owners tab | Group front page while an offer waits | extra ways |
| Partners | PartnersPage | Group > Partners | rows on Group while someone waits | both |
| Shares you hold in other players' companies | PartnersPage | Group > Partners | nothing | extra ways |
| Giving back | GivingView, Group version | Group > Giving back | nothing | both |
| Bank | BankApp | Bank circle on Home and icon on the Phone (Q1) | a bill that is due; loan prompts; tax mail | extra ways |
| Bank loans | Loans tab | "Loans" | money trouble; "Repay" when there is one loan | both |
| Bank statements | Statements tab | "Statements" | nothing | extra ways |
| Money trouble | MoneyTroublePage | none, only when short of money | debt card; Bank notice; push | ok |
| Invest | MarketApp | Invest circle on Home and icon on the Phone (Q1) | money trouble; day report | extra ways |
| Prices of raw materials | Invest > Prices tab | that tab | ticker, switches to the tab | both |
| Insurance | AtlasApp | Phone > Insurance | unlock message | ok |
| Building insurance | switch on the building page | that switch | Insurance only lists it | ok |
| Protect the place | CityMeasuresScreen | "Protect it" on the place | nothing | extra ways (one name, two pages) |

### Map, buildings and homes

| Feature | The one page | The one way in | May point at it | Found |
|---|---|---|---|---|
| City chooser | CitiesPage | the Map's title | step in founding | two pages |
| Places to rent | AirStay, Explore (Q7) | Phone > AirStay | "Rent a place" and "Find a place"; Map search "To rent" | both |
| Rent one place | its AirStay listing (Q7) | tap the place in the list | one Rent button on the Map place | extra ways |
| Buy land | the plot page on the Map | My places > Buy land, opens Map search "To buy" | build a home; production plan | both |
| Your plot | PlotScreen | tap it on the Map | My places | both |
| Your own building | BuildingFloorsPage | "Open the building" on its place | home page; contracts; My places | both |
| Let a building out | AirStay > Let out | Phone > AirStay | "Let it out in AirStay" on the place page, for that building | extra ways |
| My places and Your property | one list, My places (Q8) | My places on the Map | nothing | both |
| Change use; Who lives here | their pages | the place page | nothing | extra ways |
| A place's records and prices | the place page | "See the place" | nothing | extra ways |
| Contests, rare places | City records | City records | the place while one runs | ok |
| My home | HouseScreen | "Go inside" on the house | My places row | extra ways |
| Rooms and garage | room pages | room cards and garage row | nothing | extra ways |
| Homes for sale | Marketplace > Homes | Phone > Marketplace | "Browse homes"; "Find a run-down home"; rising street | both |
| A player's building or plot for sale | PlaceSalePage | Marketplace > Homes | asking price on the Map place | two pages |
| A friend's home | FriendHomesPage | friend's page | the door when you tap that house on the Map | ok, see part 5 |

### Phone, people and looks

| Feature | The one page | The one way in | May point at it | Found |
|---|---|---|---|---|
| Inbox | InboxView | bell on Home and icon on the Phone (Q1) | messages | extra ways |
| World economy and countries | WorldEconomyScreen, CountryPage | News > World economy and trade | Invest signal | extra ways |
| Friends | FriendsScreen | Profile > Friends | "Find friends" when none are there | extra ways |
| Friends' weekly race | Rankings > Friends | that row | Store free gold | both |
| Gift to a friend | GiftPickSheet | Gift on the friend's page | nothing | both |
| Race one friend | ChallengePickSheet | Race on the friend's page | nothing | extra ways |
| Invite someone to the game | FriendInviteSheet | Friends > Invite | nothing | extra ways |
| Sell something in Marketplace | MarketSellView | Sell button | nothing | both |
| Marketplace kinds | Filter page | Filter | chosen filters as chips with a cross | extra ways |
| Looks sold by players, and their auctions | one listing page | the two lists use the same row part | nothing | ok |
| Luxury | LuxuryView | Phone > Luxury | "Buy" for a nearly full collection | extra ways |
| Profile | ProfileView | face on Home and icon on the Phone (Q1) | nothing | extra ways |
| Name card and sharing it | MyCardPage | My look > Name, card and more | nothing | both |
| Username | Name and emblem | My look > Name, card and more | "Your username is taken" | extra ways |
| Trophies | TrophyShowcase | trophies row on Profile | nothing | extra ways |
| Settings | SettingsView | Phone > Settings | start menu, before play | extra ways |
| Account and sign-in | Settings > Account | that row | first shared action; Friends when signed out | extra ways |
| What's new | WhatsNewHistory | Settings > What's new | start menu tile, before play; shown once after an update | extra ways |

### Store

| Feature | The one page | The one way in | May point at it | Found |
|---|---|---|---|---|
| Gold | GoldPacksPage | gold amount at the top of the Store | "Not enough gold"; gold amount on other pages | extra ways |
| Season Pass, buying | StoreSeasonPassPage | Store > Plans and pass | "See premium" in Battle Pass while not owned | both |
| Plans | StorePlansPage and one page per plan | Store > Plans and pass | nothing | both |
| Manage or restore a plan | Store > More | Store > More | small print on pages that sell (normal for the App Store) | extra ways |
| One bank card or backdrop | StoreLookPage | tap it | My look price; box prize | two pages |
| Lists of bank cards and backdrops | Store sells, My look wears (Q9) | Store > Looks | My look, line "More in the Store" | two pages |
| Clothes you own | Clothes tab of My look (Q9) | My look | nothing | both |
| Box chances | one chances page per box | "Chances and rules" on the box | Battle Pass "Box odds" | two pages |
| All the rules | StoreRulesPage | Store > More | nothing | extra ways |

## 2. What each builder removes or moves

Rules for all: move first, delete after, in the same commit. List every deletion in `native/plans/REMOVALS.md` with its new home. Update GAME_MAP, run `file_map.py`, change the tests that tap the old button. "Qn" means wait for that answer. Group files belong to **money** here, because that builder has the group sheet.

### home

| Remove or move | Where | Must happen first |
|---|---|---|
| Merge Records into Results; keep `.homeResults` (Q2) | `Home/HomeResultsPage.swift:38`; from `Stats/StatsPanel.swift:6` | Take over: best day and week, worst week, biggest sale, companies sold, best and worst company, days in business, insight cards, tax, wages and dividends in all, short company rows that open that company's Results, empty state. From Group Results: bars per company, sales, share kept, change against last month, "Fix", value chart |
| Net worth tap and More > Records | `Home/HomeView.swift:86`, `Home/HomeCards.swift:236` | Results merge |
| Today's big figure becomes plain text; drop the unused trading case | `Home/HomeToday.swift:336`, `:416` | nothing |
| Bank card tap and money line become plain text; Home keeps only the circle | `Home/HomeView.swift:89`, `Home/HomeToday.swift:370` | nothing |
| Goal and season rows only when something can be collected (Q10) | `Home/HomeToday.swift:496`, `:521` | nothing |
| Gold amount leaves the Home header (24 Dec top has none) | `Home/HomeCards.swift:174` | gold must be easy to see in the Store |
| "All apps" | `Home/HomeCards.swift:243` | nothing |
| Brush in the header opens the My look page itself; "Change look" goes (Q3) | `Home/HomeCards.swift:232` | "Change look" lands on the backdrop part today, not the front of My look |
| "See all N businesses", HomeCompaniesRoute, `.allCompanies` | `Home/HomeCards.swift:411`, `Home/HomeView.swift:164`, `Group/CompaniesView.swift:180` | company cards must scroll sideways and hold every company, because Group opens at level 7 |
| "+ Start a business" shows only until Group is open (Q4) | `Home/HomeCards.swift:442` | a second company opens at level 5, Group at 7: levels 5 and 6 still need it, and so does a player with no company |
| "All N companies" button | `Reports/DayReportScreen.swift:214` | "The whole day" says all N companies are there |
| Unused `endLines` | `Reports/DayReportScreen.swift:102` | nothing |
| GoalsPassStrip | `Goals/MissionsPage.swift:20` | step, next reward and number ready stand on the Battle Pass page and tab |
| The goal shown on top is left out of the lists below | `Goals/MissionsPage.swift:18-22`, `:66` | the top card reports its own place for the claim animation; "Claim all" and the counts still include it |
| Second "next unlock" line (optional) | `Goals/MissionsPage.swift:50` | nothing |
| One answer page: add a way to reopen any open message (Q6) | `Decisions/DecisionPopup.swift:256` | it must also show fact lines with links, and messages already answered or expired |

### company

| Remove or move | Where | Must happen first |
|---|---|---|
| EntityExpansionView, GroupGrowScreen, old Growth wrapper (Q5) | `Company/EntityExpansion.swift`, `Group/GroupEntityPage.swift:307`, `Company/CompanySectionScreen.swift:53` | growth ladder, FranchisingEntry and FranchiseeCard into GrowthPage; EntityAbroadSection into Places. Then point `openCompany(.growth)` (`Core/GameStore.swift:983`) and the unlock messages (`Core/UnlockPrompt.swift:49`, `:76`; `Core/GameStore+Events.swift:46`) there |
| Marketing, Customers and Company look rows on Growth | `Company/GrowthBrandResearch.swift:184-188` | nothing |
| Marketing and "Outside help" rows in Sales > More | `Company/CompanySales.swift:258`, `:268` | Manage shows Supplies for service companies too |
| Prices and Supplies rows on Today | `Company/CompanyToday.swift:268-285` | Sales marks the best seller; the Supplies tile says "Enough for now" or the days left; check the Sales tile exists for farms and factories |
| Manager row on Today | `Company/CompanyToday.swift:167` | nothing |
| "Day by day" link | `Company/CompanyToday.swift:235` | Results shows came in, went out and today so far |
| Two manager rows in Settings become one on/off switch | `Company/CompanySettings.swift:112-114` | the manager row on Manage shows how much the manager may decide |
| CompanyDocumentsPage and the Licences page become one | `Company/CompanySettings.swift:186`, `Company/CompanyOperationsSheets.swift:35`; drop `manage-licences` in `Company/CompanyManageTiles.swift:25` | documents list, held count and the missing-licence warning on the row |
| CompanyOwnersPage and its row (Q5) | `Company/CompanySettings.swift:83`, `:222` | Owners tab always has dividends for listed and shared companies. Below level 7 the row stays and opens the Owners tab: a plain link into Group is refused there, so it must be opened "here" |
| Partner card in More | `Company/CompanySettingsScreen.swift:122` | money's Owners tab holds partner rows, buy back, withdraw, sent invitations, how it works |
| "All N companies" opens the companies list | `Company/CompanySettingsScreen.swift:58` | nothing |
| Second Getting ready page | `Company/CompanySectionScreen.swift:48`, `Company/CompanySettingsScreen.swift:137` | old saved links open the company |
| Unused `.growth` and `.services` cases | `Company/CompanyDetailView.swift:394-395` | nothing |
| One steady More: the tile, not also the bottom line | `Company/CompanyDetailView.swift:161` | More stays reachable from a closed or sold company |
| Reviews: CompanyReviewsPage takes over | `Company/CompanyCustomers.swift:173` | star bars, new-review dot, all kept reviews, and the note for trades without reviews |

### people

| Remove or move | Where | Must happen first |
|---|---|---|
| Take in what only the Group page has | from `Company/CompanyManagement.swift:31`, `:129`, `Group/GroupEntityManagement.swift:61` | this comes before money's deletion: assistant manager, "Works here" switch, applicants waiting, who approves hiring |
| Extra manager row above the team | `Staff/CompanyTeam.swift:33` | the manager stands first in the people list, also when the post is empty |
| Unused TeamAction | `Staff/TeamRosterParts.swift:126` | nothing |

### money (Bank, Invest, Group)

| Remove or move | Where | Must happen first |
|---|---|---|
| Places and management blocks on the company's Group page, then GroupEntityManagement and the CompanyManagement list | `Group/GroupEntityPage.swift:154-155` | people's row above. "Run the company" asks which one when a group part has several companies |
| Grow row (Q5) | `Group/GroupEntityPage.swift:291` | company's Growth and Places are ready |
| GroupEntityOwnersScreen and `.entityOwners` | `Group/GroupView.swift:99`; callers `Franchise/CompanyFranchise.swift:566`, `Design/Chat/MBTalk.swift:202` | back returns to franchising or the message; old saved links still open |
| Sale block on Owners | `Group/GroupEntityDeals.swift:50` | your part's worth stands on CompanySalePage |
| Franchising row on Owners and Brand | `Group/GroupEntityDeals.swift:77`, `Group/GroupHome.swift:549` | the row is on the company Growth page |
| Offers and hosting on Brand | `Group/GroupHome.swift:553` and HostingSection below it | the Group front page says which company has an offer |
| GroupResultsPage and its row (Q2) | `Group/GroupHome.swift:206`, `:314` | Results merge by home |
| Partner card in the Boardroom moves to Owners | `Group/GroupBoardroom.swift:46` | the empty Boardroom keeps a button to the same invite page |
| PartnerCompanyPage and PartnerInvitePage | `JointVentures/PartnersPage.swift:323`, `:336` | rows open the Owners tab and JVInvitePage |
| Own copy of Partners behind the plus | `Group/GroupAddMenu.swift:42-47` | the tile "Open with a friend" starts the invitation itself; "Start one with a friend" on Partners shows only while there are none |
| Shares held, in Invest | `Market/MarketInvest.swift:142` | each Partners row shows what your part is worth; Invest totals still count it |
| Giving back in Bank and its second version | `Bank/BankStatementsTab.swift:116`, `Bank/BankAccountView.swift:49`, `Group/GroupView.swift:75` | decide what a player below level 7 does: Group is closed there, so giving would open at level 7 |
| Invest row in Bank | `Bank/BankAccountView.swift:129` | keep the "what you hold" figures |
| "See all" in the recent list | `Bank/BankAccountView.swift:120`, `Bank/BankStatementsTab.swift:291` | nothing |
| "Repay" shows only with exactly one loan to repay | `Bank/BankAccountView.swift:166` | nothing |
| BankLoansPage | `Bank/MoneyTroublePage.swift:33`, `:190` | back from Loans must still land on money trouble; two checks in NavigationBackPhoneTests |
| Research row and "Raw materials and energy" in Invest | `Market/MarketCompanies.swift:43-44`, then `.prices` in `Market/MarketApp.swift:114` | the Brand and research row says when a report is on its way |

### phone

| Remove or move | Where | Must happen first |
|---|---|---|
| Three widgets become the drawn money row that opens in place | `Phone/PhoneHome.swift:294`, `:314`, `:331` | "No bills due" is plain text |
| Second answer card in the Inbox (Q6) | `Inbox/InboxMessageView.swift:12`, `Decisions/DecisionPanel.swift:5`, `Design/Components/MBDecisionCard.swift` | home's answer page is ready |
| Race on Friends | `Friends/FriendPlayViews.swift:65-85` | Rankings > Friends shows "Claim N gold", live updates and the "too few racers" text, and opens below level 9. Friends has no level lock; Rankings opens at 9 |
| Reviews tab in Rankings | `Rankings/CompetitionReviews.swift:8`, `Rankings/RankHeader.swift:32-40` | company's page is ready; change the old link "competition" and the level 9 text in `Engine/Sources/Businesses/Unlocks.swift:42` |
| Your country's economy | `News/NewsView.swift:177`, `:295` | nothing |
| "Open a company here" on a country page | `World/WorldCountries.swift:521` and the abroad case beside it | the Places page can start in a chosen country |
| Gift and Race in the chat | `Friends/FriendsScreen.swift:23`, `:276` | keep the flying gift on the friend's page, or list it as dropped |
| "Invite friends" on another player's page | `Friends/PlayerProfileView.swift:306` | nothing |
| Profile row in Settings | `Settings/SettingsPages.swift:82` | nothing |
| Plan card: Manage, Restore, See plans | `Settings/SettingsPlanCard.swift:20`, `:42`, `:46` | the Store shows the renewal date and the result of Restore |
| What's new row hidden only in the start menu's Settings | `Settings/SettingsView.swift:95` | nothing. The row stays in the game: a running game has no way back to the start menu |

### looks (Profile, My look, company look)

| Remove or move | Where | Must happen first |
|---|---|---|
| StatsPanel and the Records tab (Q2) | `Profile/ProfileView.swift:37`, `Stats/StatsPanel.swift:6` | Results merge by home; `.stats` requests go to Results |
| "My look" on Profile (Q3) | `Profile/ProfileView.swift:91` | the brush on Home is there |
| YourCardView and Share in the header | `Profile/YourCardView.swift:5`, `Profile/ProfileView.swift:97`, `Profile/ProfileHeader.swift:24` | "Where players see it" and the badges go to MyCardPage |
| Rename by tapping the name | `Profile/ProfileView.swift:76` | the "username is taken" warning gets a button to Name and emblem |
| Group name row | `Profile/ProfileView.swift:108` | nothing |
| Sign-in buttons on Profile | `Profile/ProfileAccountCard.swift` | Settings offers every sign-in choice Profile has, and says what an account gives |
| Settings row on Profile | `Profile/ProfileSettingsCard.swift:36` | nothing |
| Level bar opens nothing | `Profile/ProfileBento.swift:17`, `Profile/ProfileView.swift:40` | change the tests using `profile-level` |
| Year trophy tiles open nothing, on Profile and on Group | `Trophies/TrophyShowcase.swift:141` | Trophies shows the years won and the date |
| "My look" and "Settings" on "Which company?" | `Wardrobe/CompanyLookPages.swift:90-104` | nothing |
| "Company logos and pictures" in My look | `Wardrobe/MyLookPages.swift:71` | the brush on the company page opens it. A sold company has no look to change |
| MyClothesPage and My things (Q9) | `Wardrobe/MyLookPages.swift:314`, `:401` | "Sell it", "Take it off first", counts per kind, earned badges. "Sell it" (`:426`) must open that item's own sale page in every case |
| Prices in My look open StoreLookPage | `Wardrobe/MyLookPages.swift:275` | store's row below |

### store

| Remove or move | Where | Must happen first |
|---|---|---|
| PremiumPassPage | `Season/PremiumPassPage.swift`, `Goals/GoalsApp.swift:74` | what premium opens at once, what the 10 steps give, "Premium is yours", the waiting note, the Plus line, tap a reward to see it |
| PaywallView and its host | `Paywall/PaywallView.swift:5` | "No ads for a day: watch an ad" moves to Plans; keep the legal links and the starter offer from the same file; WhatsNewStage and a test hook read its state |
| Buying a bank card or backdrop in CosmeticTryOn | `Cosmetics/CosmeticTryOn.swift:115`, callers in `Store/BoxView.swift:96` | StoreLookPage shows the box chance and more looks. "See it on" is a preview without Buy |
| StoreBeyond shelf | `Store/StoreBeyond.swift`, `Store/StorePages.swift:394` | nothing |
| "Clothes and hair are in My look" stays as words, not a link (Q3) | `Store/StorePages.swift:102` | nothing |
| Free gold race row opens Rankings > Friends | `Store/StorePages.swift:207` | phone's race page is ready and open at that level |
| Gold door on the front | `Store/StoreApp.swift:85` | the 24 Dec front shows gold packs to buy there; the amount on top opens the Gold page |
| Gold amount opens the Gold page everywhere | `Design/Components/MBGoldPill.swift` | nothing |
| Supporter club row | `Store/ProPlans.swift:27` | this and next month's flair stand on the Plus page |
| Second link to Battle Pass on the Season Pass page | `Store/StorePassShelf.swift:26`, `:53` | tapping the prize shows the prize |
| LootBoxInfoSheet | `Store/BoxView.swift:108`, `Season/BattlePassPage.swift:56` | one chances page per box with the full table, "Only in this box", worth and the guarantee counter |
| "The chances of all boxes" goes back, not deeper | `Store/StoreRulesPage.swift:27` | nothing |

### map

| Remove or move | Where | Must happen first |
|---|---|---|
| City offers | `Build/CityMorePage.swift:61`, `:118` | AirStay gets a city filter and a "from the city" filter |
| RentPlacesScreen and `.rentPlaces` (Q7) | `Build/RentPlacesScreen.swift:6`, `Build/CityMyPlaces.swift:129` | AirStay shows how many fit and why one does not, and opens with the company filled in |
| Your property (Q8) | `Build/BuildTabView.swift:209`, `:324`, `Build/CityMorePage.swift:109` | My places gets: other cities, building sites, worth and rent, filters, builder crew. The page for a town that is not open yet needs the same list |
| Who lives here, Change use, Records, Prices nearby, What fits here on the card | `Build/CityPlaceCard.swift:455`, `:458`, `:460-462` | all records are on the place page. Keep "See the place" on the home card |
| "See homes for sale" opens AirStay by mistake | `Build/CityAreaCards.swift:225` | nothing, open Marketplace > Homes |

### places

| Remove or move | Where | Must happen first |
|---|---|---|
| BuildingScreen and the premises page in it | `Build/BuildingScreen.swift:51`, `Build/CityPlacePanel.swift:517` | Into BuildingFloorsPage: town rent, use in a business, extend and see the work, sell, insurance, contracts, frozen notice, worth, production and stock. Into the place page: sale, lease, listing states. A building without a place on the city map must open there too. This is the largest job |
| PropertyPage of a rent company | `Company/CompanyProperties.swift:196` | Later, not with the first merge: renovate, tenant offers, quick sale and mortgage exist only there. Until then every list opens PropertyPage for those buildings |
| Letting on the place page and premises page | `Build/CityPlacePanel.swift:606`, `Build/BuildingScreen.swift:381`, whole-building half of `Build/RentBuildingScreen.swift` | AirStay > Let out can change, stop and end a whole-building letting and open at one building. Unit-by-unit town rent goes to the floors page |
| Two rent buttons become one (Q7) | `Build/CityPlacePanel.swift:638`, `:655` | the listing opens with the company filled in. "Buy for X" stays, only this page has it |
| Second "Go inside" and "Open the property" for a home | `Build/CityPlacePanel.swift:387`, `:602` | keep "Go inside" when the home part does not show |
| "Extend it" and "Sell it" after moving a business in | `Build/BuildingUseSheets.swift:138`, `:143` | nothing |
| Tags on the home photo are labels | `Homes/HomePages.swift:241` | nothing, low priority |
| "Protect it" opens Protect the place only | `Company/BusinessPlacePage.swift:150` | hide it when there is no city place or the place is not yours |

### build

| Remove or move | Where | Must happen first |
|---|---|---|
| BuyLandScreen, LandPlotScreen, BuildCityPicker | `Build/BuyLandScreen.swift:66`, `:102`, `Build/LandPlotScreen.swift` | Map search and plot page get: what should fit, floor range, what you could build with cost and payback, rent value, price per m2, land left. Check paying over time (the shared city takes one payment) and towns without an open map. Then change six callers: `Build/CityMyPlaces.swift:130`, `Build/CityMorePage.swift:110`, `Company/BusinessPlacePage.swift:222`, `Homes/HouseScreen.swift:621`, `Build/ProductionPlanScreen.swift:118`, `Core/GameStore.swift:1292`, and Marketplace > Homes > Plots |
| Rent, Sell and Dress rows in the plot's More | `Build/PlotScreen.swift:332-337` | Dress and "See the letting" stay on the first page while paying, building or letting |
| "Everything about this place" for a plot | `Build/PlotScreen.swift:372`; second Dress, Protect and funding at `Build/CityPlacePanel.swift:397-439` | ground survey, what is allowed, name in the city, party and bids, area prices, starter-place rule |
| HomesForSalePage and `.homesForSale` | `Homes/HouseScreen.swift:225`, `:366`, `Homes/HomeRepairsPage.swift:36-37` | Marketplace > Homes can open on "Run-down"; back returns to Repairs; NavigationBackPhoneTests line 77 |
| Places kind in Marketplace | `Marketplace/MarketItems.swift:91` | Homes also shows the game's own sellers, sorting, and is found by search. Places also holds buildings and plots to rent: those go to AirStay |

### supplies

| Remove or move | Where | Must happen first |
|---|---|---|
| "What do you want to sell?" as a second start | `Marketplace/MarketplaceApp.swift:319`, `Marketplace/MarketMyListings.swift:62` | that page becomes the step behind the rows on Sell, with leased machines and the reasons something cannot be sold |
| Kind chips on Browse | `Marketplace/MarketplaceApp.swift:396`, `:468` | chosen filters show as chips; links straight to Homes and Looks still work |
| Delivery speed on the seller's page | `Suppliers/SupplierProfileScreen.swift:66` | the arrival time stays there as text |
| Harbour warehouse under one supply | `Suppliers/SupplierMoreScreen.swift:49` | nothing |

### Order between builders

1. people and company move things in, then money cleans the Group page.
2. home merges Results, then looks and money delete their pages.
3. home finishes the answer page, then phone deletes the second one.
4. phone finishes the race and its level, then store changes its row.
5. store finishes StoreLookPage, then looks points at it.
6. places finishes the building page before map or build delete a link to the old one.

## 3. Dead old screens and code

Most of this is leftover code that a player never sees. "No use found" means a name search in the app and its tests, not a compile.

| What | Where | Note | Builder |
|---|---|---|---|
| Second Getting ready page | `Company/CompanySectionScreen.swift:48` | only an old saved link could reach it | company |
| Old Growth wrapper | `Company/CompanySectionScreen.swift:53` | only a message link could reach it | company |
| Growth and services cases | `Company/CompanyDetailView.swift:394-395` | can never run | company |
| Lock path into PaywallView | `Core/Entitlements/Entitlements.swift:95` | nothing calls it | store |
| Decision card "open inbox" path | `Decisions/DecisionPanel.swift:8`, `:18-22`, `:56-60` | never used | phone |
| Trading row on Today | `Home/HomeToday.swift:416` | never drawn as a row (checked: it is kept apart from the rows) | home |
| `endLines` | `Reports/DayReportScreen.swift:102` | no use found | home |
| Route `.dealChat` | `Root/CompanyRouteDestinations.swift:71` | DealScreen opens the chat itself | phone |
| Routes `.franchises`, `.market` | `Root/CompanyRouteDestinations.swift:75`, `:49` | only test hooks; change `Core/TestHookRunner.swift:184`, `:200` first; saved paths must still load | start, phone |
| PhoneTabBar; BrandPayerMenu, BrandPhotoCard | `Phone/PhoneTabHost.swift:88`; `Phone/BrandKit.swift:107`, `:260` | no use found | phone |
| BuildWayRow; PlotFigures | `Build/BuildKit.swift:420`; `Build/PlotCards.swift:13` | keep PlotFigure, it is used | build |
| PieceGrid; ArtifactRow; featuredMiddle, backgroundsHeading; three unused StoreRow targets | `Store/PieceGrid.swift:4`; `Store/StoreParts.swift:34`; `Store/StoreLookShelf.swift:18`, `:39`; `Store/StoreLook.swift:5` | StoreShelfTests line 89 uses one | store |
| RarityTag | `Design/Cosmetics/RarityFrame.swift:54` | no use found | store |
| GoalRowFrame | `Goals/GoalsRows.swift:5` | no use found | home |
| TeamAction | `Staff/TeamRosterParts.swift:126` | no use found | people |
| OwnerStakes, OwnerRow | `Group/OwnerStakes.swift:37`, `:77` | only two tests; keep the other parts of the file | money |
| EmpireSeenStore; BankFmt | `Group/EmpireKit.swift:142`; `Bank/BankApp.swift:16`, `:58` | keep BankGlyph, it is used (`Bank/BankTransactions.swift:10`) | money |
| MBShortcutRow, MBSearchField, MBStatusDot, MBLevelAvatar, MBPopupStack, MBGlassGroup | `Design/Components/MBDashboard.swift:10`, `:85`; `MBFigureGrid.swift:92`; `MBLevelAvatar.swift:3`; `MBPopupHost.swift:435`; `Design/Surfaces/MBLiquidGlass.swift:32` | no use found | company |

Not dead, although one reader said so: the Prices page in Invest. "Raw materials and energy" opens it (`Market/MarketCompanies.swift:43`). It is a duplicate and is in the table.

## 3b. The owner's answers (D123). They win over every "recommended" word in this file

| | Answer |
|---|---|
| Q1 | Keep both: Bank, Invest, Inbox, Profile on Home and on the Phone, same page |
| Q2 | Keep as it is: Results from Home, Results in Group, Records on the Profile all stay. Same figures from the same source |
| Q3 | My look opens from the Profile only. No brush and no More circle on Home. Feedback at the bottom of Home |
| Q4 | Both: Start a business on Home and behind the plus in Group |
| Q5 | Company pages, opened from Home, hold everything a manager could do. Group holds what only an owner decides: owners, votes, dividends, board, new stores and countries, franchising out, buying, selling, closing for good, the manager's authority. Until Group opens for the player, the company page shows these owner rows itself, so nothing is out of reach; once Group is open they are only there |
| Q6 | One page: the same one as after the day report (settled by D122) |
| Q7 | One list and one signing page in AirStay; the Map's buttons open it (settled by D122) |
| Q8 | One list, My places, with everything Your property had (settled by D122) |
| Q9 | Keep both as drawn: Store and My look both sell and put on |
| Q10 | No goal row and no season row on Home. Only the Goals button; a waiting reward shows as its badge |

## 4. Choices only the owner can make

| | Question | Choices | Recommended |
|---|---|---|---|
| Q1 | Bank, Invest, Inbox and Profile open from Home and are also apps on the Phone. Your pictures draw both. | A. Keep both, as the only exception. B. Only on Home. C. Only on the Phone. | **A.** You chose the four circles on Home and asked for the app icons back. Each opens the same page, and every other extra button to them goes. |
| Q2 | Today there are three pages about how you are doing: Results from Home, Results in Group, and Records on Profile. Where should the one page open? | A. From the profit line on Home. B. From Group. | **A.** It works from day one; Group opens at level 7. It takes the look of your Group picture, with 7 days, month and year, and your records below. |
| Q3 | Which one button opens My look? If the doubles go, More on Home has only Feedback left. | A. The brush at the top of Home, and the More circle goes. B. More on Home, and no brush. C. Profile, and no brush. | **A.** The brush is in the Home you picked. Feedback moves to the bottom of Home. This leaves three circles instead of four. |
| Q4 | Start a business is on Home and behind the plus in Group. Which stays? | A. The plus in Group, with a button on Home only until Group opens. B. Home only. | **A.** The plus also has Buy a company and Open with a friend, and the Home you picked does not have the button. |
| Q5 | Some things about one company are both on its own page and in Group. Split them like this? | A. Grow and Sell on the company's page; Owners and votes in Group. B. All of it in Group. C. All of it on the company's page. | **A.** The company's page is for running it, Group is for owning it. |
| Q6 | When a question waits in the Inbox, what happens when you tap it? | A. It opens the same page you see after the day report. B. You answer it inside the Inbox. | **A.** One page, and it looks the same every time. |
| Q7 | Places to rent are listed in AirStay and on the Map's own "Rent a place" page. One list? | A. One list and one signing page in AirStay; the Map's buttons open it. B. Keep the Map's own page and its own Rent button. | **A.** They are the same places. The Map still shows them when you search "To rent". |
| Q8 | The Map has My places (short) and Your property (full, with worth and rent). One list? | A. One list, My places, with everything in it. B. Keep both. | **A.** Two taps apart, they list the same things. |
| Q9 | Bank cards, backdrops and clothes can be bought and put on in both the Store and My look. Split them? | A. The Store sells cards and backdrops; My look shows what you own, puts it on and sells it, and the separate My things page goes. B. Keep both as drawn. | **A.** Clothes and hair stay in My look, as drawn. A price in My look opens the Store's page for that item. |
| Q10 | Home has the Goals circle and also a goal row and a season row further down. | A. The rows show only when there is something to collect. B. Always, as drawn. | **A.** Then they are a message, not a second button. |

## 5. Settled by a rule, although a picture draws more than one

Not asked, to keep the list short. The coordinator can turn any of these into a question.

| What | Settled as | Why |
|---|---|---|
| All apps under More on Home | goes | the Phone button is always on screen |
| Gold amount on Home | goes | the 24 Dec Home does not have it (D121) |
| Gold door in the Store | goes | the 24 Dec front has a gold part with prices instead |
| Reviews row in Rankings | goes | the 24 Dec company picture is the page (D121) |
| Giving back in Bank | goes | the 24 Dec Group picture is newer than the 22 Dec Bank picture |
| Franchising row on Owners | goes to Growth | not in the 24 Dec Owners picture; GAME_MAP says Growth |
| Invite a friend | Owners tab | drawn there on 24 Dec; the empty Boardroom may point at it |
| Manager in three places | row on Manage | in the Team list the manager is a person; in Settings it is a switch |
| Company look in My look and in company Settings | only the brush on the company page | one way in |
| Harbour warehouse under each supply | only Supplies > More | it serves all companies |
| Who lives here, Change use on the Map card | only the place page | one tap further, same page |
| "List something" beside "Sell" | goes | same page |
| "Open a company here" on a country page | goes | founding and Places already do it |
| "My look" and "Settings" on "Which company?" | go | the page is for picking a company |
| Friend's home from the friend's page and from their house | both stay | tapping the house is the thing itself, and it shows only that home. If the owner wants one, keep the friend's page |
| Feedback on many pages | stays | it sends the page you are on; never twice on one page |
| My look line in the Store | plain words | one way in |

## 6. Where the checks disagreed, and what the code says

| Point | Answer |
|---|---|
| Is Records its own page? | No. Both show profit over time and the best day or week. Its lifetime figures move into Results. |
| Where does franchising open? | Three checks named three places. Growth: only the company page is open before Group, and the 24 Dec Owners picture has no such row. |
| Can a player get back to the start menu? | No. Only a test hook does it. So What's new must stay in Settings. |
| Can Owners live only in Group? | Yes, but Group is locked below level 7 and a normal link into it is refused there. The builder must open it in place. |
| Is the Prices page in Invest dead? | No, one button opens it. |
| Is the trading row on Today alive? | No, the figure is alive and the row never appears. |
| Keep PropertyPage for rent companies? | For now. It is a real second page, but four functions exist only there. |

## 7. Not checked

No finding is missing a verdict: all of them were checked a second time.

These areas were only looked at lightly, so a duplicate there could have been missed:
1. Town tools and everything in Admin.
2. Reminders and alerts, and the account gates.
3. Ads, crash and full-screen states.
4. Late game: museum, sponsors, hosted events, landmarks, founders wall.
5. Roads and court cases.
6. Rules for boxes and look trading per country.

Nothing here was compiled, run or seen on a phone. Every "must happen first" is from reading code.
