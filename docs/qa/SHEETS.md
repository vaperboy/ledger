# Sheets, popups and covers

There is no `.sheet`, `.confirmationDialog`, `.alert` or `presentationDetents` in the app. Every popup goes through `mbSheet`, `mbConfirm` or `mbPopup`.

Shapes: `.page` is a full page with a Back button. `.card` is a centred card. Only `.fit`, `.half` and `.full` rise from the bottom; the only ones left are the two debug gallery samples.

Colours: `MBPopupHost` gives every popup the equipped backdrop (`mbPlayerStyle`), or the phone app's own look inside a phone app. `MBSheet` paints from that palette.

## mbSheet (95)

| Where | For | Shape now | What happened |
| --- | --- | --- | --- |
| Design/Components/MBInfoButton.swift:19 | Info text | centred card | stays: small picker, notice or confirmation |
| Design/Components/MBScreen.swift:94 | Header help text | centred card | stays: small picker, notice or confirmation |
| Design/RewardThumb.swift:747 | Reward reveal | centred card | stays: small picker, notice or confirmation |
| Features/Account/AccountSettingsGroup.swift:35 | Save lease conflict | full page | was a card, now a full page |
| Features/Account/SignInButtons.swift:117 | Confirm sign-in (card) or choose between two saved games (page) | card or full page | already full |
| Features/Build/BuildTabView.swift:70 | City picker, builder crew, rentals | full page | already full |
| Features/Build/BuildWorthViews.swift:98 | Let out a place | full page | already full |
| Features/Build/BuildWorthViews.swift:101 | Sell the building | full page | already full |
| Features/Build/BuildingScreen.swift:79 | Building actions | full page | already full |
| Features/Build/BuyLandScreen.swift:95 | Choose a city | full page | already full |
| Features/Build/CityPlacePanel.swift:229 | Let out a place | full page | already full |
| Features/Build/CityPlacePanel.swift:230 | Dress your plot | full page | already full |
| Features/Build/FactoryScreen.swift:37 | Factory actions | full page | already full |
| Features/Build/PlotScreen.swift:70 | Sell the plot | full page | already full |
| Features/Build/PlotScreen.swift:73 | Dress your plot | full page | already full |
| Features/Build/ProductionSection.swift:73 | Start a production line | full page | already full |
| Features/Build/ProjectScreen.swift:40 | Builder crew | full page | already full |
| Features/Build/RentBuildingScreen.swift:57 | Let out a place | full page | already full |
| Features/Company/BusinessLocationsSection.swift:102 | One business location | full page | already full |
| Features/Company/BusinessLocationsSection.swift:106 | Add a location | full page | already full |
| Features/Company/CarDealerSection.swift:106 | Car detail, price and sale | full page | already full |
| Features/Company/CompanyDetailView.swift:139 | Switch company | full page | already full |
| Features/Company/CompanyEquipment.swift:202 | Sell spare equipment | full page | already full |
| Features/Company/CompanyManagement.swift:27 | Management tasks | full page | already full |
| Features/Company/CompanyRename.swift:21 | Company name | full page | already full |
| Features/Company/CompanyRename.swift:22 | Not enough gold | full page | was a card, now a full page |
| Features/Company/CompanySaleSection.swift:305 | Sign to buy a company | full page | was a card, now a full page on contract paper |
| Features/Company/CompanySetupScreen.swift:103 | Sign a setup document | full page | already full |
| Features/Company/CompanySoftware.swift:150 | Kind of software | full page | already full |
| Features/Company/DocumentSignSheet.swift:126 | Sign a licence or document | full page | already full |
| Features/Company/EquipmentDetailScreen.swift:266 | Repair equipment | full page | already full |
| Features/Company/ExpandAbroadView.swift:137 | Info on expanding abroad | centred card | stays: small picker, notice or confirmation |
| Features/Company/GrowthBrandResearch.swift:66 | Growth research | full page | already full |
| Features/Contracts/ContractAgreement.swift:205 | Change daily payment, pay part, loan detail | full page | full page, now on contract paper |
| Features/Contracts/ContractDiscussionView.swift:536 | Make a promise in a talk | full page | already full |
| Features/Founding/FoundCompanyScreen.swift:56 | City | full page | already full |
| Features/Founding/FoundCompanyScreen.swift:57 | Price details | full page | already full |
| Features/Friends/FriendsScreen.swift:51 | Invite a friend | full page | already full |
| Features/Friends/PlayerProfileView.swift:62 | Adding a friend | centred card | stays: small picker, notice or confirmation |
| Features/Friends/PlayerProfileView.swift:66 | Challenge for a week | full page | already full |
| Features/Friends/PlayerProfileView.swift:69 | Send a gift | full page | already full |
| Features/Friends/PlayerProfileView.swift:72 | Invite a friend | full page | already full |
| Features/Friends/PlayerProfileView.swift:73 | Report player | full page | already full |
| Features/Friends/PlayerProfileView.swift:76 | Make an offer | full page | already full |
| Features/Gallery/EventGallery.swift:92 | Debug gallery message | full page | already full |
| Features/Gallery/GalleryPopups.swift:27 | Debug gallery sample | bottom drawer | stays: debug gallery only |
| Features/Gallery/GalleryPopups.swift:28 | Debug gallery sample | bottom drawer | stays: debug gallery only |
| Features/Goals/LevelLadder.swift:146 | Level map | full page | already full |
| Features/Goals/MissionsPage.swift:28 | Level map | full page | already full |
| Features/Group/GroupName.swift:58 | Change group name | full page | already full |
| Features/Homes/HomeGaragePage.swift:79 | Car detail in the garage | full page | already full |
| Features/Inbox/InboxView.swift:134 | Open inbox item | full page | already full |
| Features/Inbox/InboxView.swift:135 | Inbox | full page | already full |
| Features/Inbox/InboxView.swift:137 | Private offers | full page | already full |
| Features/JointVentures/JointVenturePartners.swift:76 | How partners work | centred card | stays: small picker, notice or confirmation |
| Features/JointVentures/JointVenturePartners.swift:88 | Offer for their shares | full page | already full |
| Features/JointVentures/PartnersPage.swift:117 | How partners work | centred card | stays: small picker, notice or confirmation |
| Features/Market/MarketCompanies.swift:51 | Ask the analyst for a free report | centred card | stays: small picker, notice or confirmation |
| Features/News/NewsView.swift:179 | Read a story | full page | already full |
| Features/Phone/BrandKit.swift:131 | Pick from a list | full page | already full |
| Features/PlayerGroups/PlayerGroupPage.swift:41 | Confirm a group action and its consequences | full page | was a card, now a full page |
| Features/PlayerGroups/PlayerGroupsScreen.swift:225 | Pick a trade or region | full page | already full |
| Features/Profile/ProfileBadge.swift:67 | Badge detail | centred card | stays: small picker, notice or confirmation |
| Features/Profile/ProfileSettingsCard.swift:52 | Who can see my profile | full page | already full |
| Features/Profile/UsernameChange.swift:20 | Username | full page | already full |
| Features/Profile/UsernameChange.swift:21 | Not enough gold | full page | was a card, now a full page |
| Features/Root/RootView.swift:31 | Error: not saved or could not open | centred card | stays: small picker, notice or confirmation |
| Features/Root/RootView.swift:35 | Reminders | centred card | stays: small picker, notice or confirmation |
| Features/Season/BattlePassPage.swift:55 | Box odds | full page | already full |
| Features/Season/BattlePassPage.swift:57 | Claim a season reward | centred card | stays: small picker, notice or confirmation |
| Features/Settings/FeedbackEntry.swift:31 | Send feedback | full page | already full |
| Features/Settings/SettingsHelp.swift:34 | Send feedback | full page | already full |
| Features/Settings/SettingsHelp.swift:37 | Acknowledgements | full page | already full |
| Features/Settings/SettingsView.swift:23 | What's new | full page | already full |
| Features/Staff/CompanyLabourCard.swift:31 | Pay rules | centred card | stays: small picker, notice or confirmation |
| Features/Staff/HireTalkView.swift:401 | Promises | full page | already full |
| Features/Staff/HireTalkView.swift:410 | Your offer (staff flat) | full page | already full |
| Features/Start/FounderSetupScreen.swift:135 | Start failed | centred card | stays: small picker, notice or confirmation |
| Features/Start/StartView.swift:207 | Settings | full page | already full |
| Features/Start/StartView.swift:208 | What's new | full page | already full |
| Features/Store/BoxHaul.swift:76 | Put a box item up for auction | full page | already full |
| Features/Store/BoxStage.swift:464 | Not enough gold | full page | was a card, now a full page |
| Features/Store/BoxView.swift:108 | Odds and rules | full page | already full |
| Features/Store/BoxView.swift:109 | Not enough gold | full page | was a card, now a full page |
| Features/Store/PurchaseUI.swift:136 | Purchase | centred card | stays: small picker, notice or confirmation |
| Features/Store/PurchaseUI.swift:139 | Keep your purchases | centred card | stays: small picker, notice or confirmation |
| Features/Store/StoreApp.swift:67 | Not enough gold | full page | was a card, now a full page |
| Features/Store/StoreApp.swift:73 | Odds and rules | full page | already full |
| Features/Store/StoreApp.swift:85 | Free gold | full page | already full |
| Features/Trophies/ProfileShelf.swift:118 | Item detail and collections | full page | already full |
| Features/Trophies/ProfileShelf.swift:119 | Item detail and collections | full page | already full |
| Features/Ventures/PitchPageView.swift:45 | Confirm withdrawing a pitch | centred card | stays: small picker, notice or confirmation |
| Features/World/ElectionScreen.swift:524 | Choose a trade | full page | already full |
| Features/World/PresidentScreen.swift:137 | Choose a trade | full page | already full |
| Features/World/WorldCountries.swift:331 | Choose which company to open abroad | full page | already full |

## mbConfirm

Centred confirmation card (`MBPopupLayer.detent` forces `.card` for confirmations). Used by the files that call `.mbConfirm($pending)`; each asks before one action.

## mbPopup

| Where | For |
| --- | --- |
| Features/Decisions/DecisionPopup.swift | A decision card from the game |
| Features/Company/CompanyCloseForGood.swift (MBPopupModifier) | Close a company for good: was a card, now a full page |
| Features/Stats/GroupReviewPopup.swift (MBPopupModifier) | Quarterly group review: full page |
| Features/Gallery/GalleryPopups.swift | Debug gallery samples |

## fullScreenCover (full screen)

Box opening, purchase page, store offer, paywall, account page, cosmetic try-on, investor call, dividend call, joint venture vote and call.

## Changed earlier to pushed pages or full pages

| What | Was |
| --- | --- |
| Franchise application | bottom drawer |
| Dress your plot (plot and place page) | 85% bottom drawer |
| Sell a company (marketplace deal) | signing card |
| Sell an item (marketplace deal) | signing card |
| AirStay rent actions | popup page |
| Lend to a manager or star worker | popup page |

## Guard

`MarketPagesTests.testOnlySmallPickersAndConfirmationsStayAsCards` fails on a new `.card` sheet or a hand-built popup that is not a full page. A new small card has to be added to its list on purpose.
