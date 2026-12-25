# Sheets, popups and covers

There is no `.sheet`, `.confirmationDialog`, `.alert` or `presentationDetents` in the app. Every popup goes through `mbSheet`, `mbConfirm` or `mbPopup`.

Shapes: `.page` is a full page with a Back button. `.card` is a centred card. Only `.fit`, `.half` and `.full` rise from the bottom; the only ones left are the two debug gallery samples.

Colours: `MBPopupHost` gives every popup the equipped backdrop (`mbPlayerStyle`), or the phone app's own look inside a phone app. `MBSheet` paints from that palette.

## mbSheet (93)

| Where | For | Shape |
| --- | --- | --- |
| Design/Components/MBInfoButton.swift:19 | Info text | centred card |
| Design/Components/MBScreen.swift:94 | Header help text | centred card |
| Design/RewardThumb.swift:747 | Reward reveal | centred card |
| Features/Account/AccountSettingsGroup.swift:35 | Save lease conflict | centred card |
| Features/Account/SignInButtons.swift:117 | Confirm sign-in (card) or choose between two saved games (page) | card or page |
| Features/Build/BuildTabView.swift:69 | City picker, builder crew, rentals | full page |
| Features/Build/BuildWorthViews.swift:98 | Let out a place | full page |
| Features/Build/BuildWorthViews.swift:101 | Sell the building | full page |
| Features/Build/BuildingScreen.swift:79 | Building actions | full page |
| Features/Build/BuyLandScreen.swift:95 | Choose a city | full page |
| Features/Build/CityPlacePanel.swift:222 | Let out a place | full page |
| Features/Build/CityPlacePanel.swift:223 | Dress your plot | full page |
| Features/Build/FactoryScreen.swift:37 | Factory actions | full page |
| Features/Build/PlotScreen.swift:70 | Sell the plot | full page |
| Features/Build/PlotScreen.swift:73 | Dress your plot | full page |
| Features/Build/ProductionSection.swift:73 | Start a production line | full page |
| Features/Build/ProjectScreen.swift:40 | Builder crew | full page |
| Features/Build/RentBuildingScreen.swift:57 | Let out a place | full page |
| Features/Company/BusinessLocationsSection.swift:102 | One business location | full page |
| Features/Company/BusinessLocationsSection.swift:106 | Add a location | full page |
| Features/Company/CarDealerSection.swift:106 | Car detail, price and sale | full page |
| Features/Company/CompanyDetailView.swift:139 | Switch company | full page |
| Features/Company/CompanyEquipment.swift:202 | Sell spare equipment | full page |
| Features/Company/CompanyManagement.swift:27 | Management tasks | full page |
| Features/Company/CompanyRename.swift:21 | Company name | full page |
| Features/Company/CompanyRename.swift:22 | Not enough gold | centred card |
| Features/Company/CompanySetupScreen.swift:103 | Sign a setup document | full page |
| Features/Company/CompanySoftware.swift:150 | Kind of software | full page |
| Features/Company/DocumentSignSheet.swift:126 | Sign a licence or document | full page |
| Features/Company/EquipmentDetailScreen.swift:266 | Repair equipment | full page |
| Features/Company/ExpandAbroadView.swift:137 | Info on expanding abroad | centred card |
| Features/Company/GrowthBrandResearch.swift:66 | Growth research | full page |
| Features/Contracts/ContractAgreement.swift:205 | Change daily payment, pay part, loan detail | full page |
| Features/Contracts/ContractDiscussionView.swift:536 | Make a promise in a talk | full page |
| Features/Founding/FoundCompanyScreen.swift:56 | City | full page |
| Features/Founding/FoundCompanyScreen.swift:57 | Price details | full page |
| Features/Friends/FriendsScreen.swift:51 | Invite a friend | full page |
| Features/Friends/PlayerProfileView.swift:62 | Adding a friend | centred card |
| Features/Friends/PlayerProfileView.swift:66 | Challenge for a week | full page |
| Features/Friends/PlayerProfileView.swift:69 | Send a gift | full page |
| Features/Friends/PlayerProfileView.swift:72 | Invite a friend | full page |
| Features/Friends/PlayerProfileView.swift:73 | Report player | full page |
| Features/Friends/PlayerProfileView.swift:76 | Make an offer | full page |
| Features/Gallery/EventGallery.swift:92 | Debug gallery message | full page |
| Features/Gallery/GalleryPopups.swift:27 | Debug gallery sample | bottom drawer |
| Features/Gallery/GalleryPopups.swift:28 | Debug gallery sample | bottom drawer |
| Features/Goals/LevelLadder.swift:146 | Level map | full page |
| Features/Goals/MissionsPage.swift:28 | Level map | full page |
| Features/Group/GroupName.swift:58 | Change group name | full page |
| Features/Homes/HomeGaragePage.swift:79 | Car detail in the garage | full page |
| Features/Inbox/InboxView.swift:134 | Open inbox item | full page |
| Features/Inbox/InboxView.swift:135 | Inbox | full page |
| Features/Inbox/InboxView.swift:137 | Private offers | full page |
| Features/JointVentures/JointVenturePartners.swift:76 | How partners work | centred card |
| Features/JointVentures/JointVenturePartners.swift:88 | Offer for their shares | full page |
| Features/JointVentures/PartnersPage.swift:117 | How partners work | centred card |
| Features/Market/MarketCompanies.swift:51 | Ask the analyst for a free report | centred card |
| Features/News/NewsView.swift:179 | Read a story | full page |
| Features/Phone/BrandKit.swift:131 | Pick from a list | full page |
| Features/PlayerGroups/PlayerGroupPage.swift:41 | Confirm a group action and its consequences | centred card |
| Features/PlayerGroups/PlayerGroupsScreen.swift:225 | Pick a trade or region | full page |
| Features/Profile/ProfileBadge.swift:67 | Badge detail | centred card |
| Features/Profile/ProfileSettingsCard.swift:52 | Who can see my profile | full page |
| Features/Profile/UsernameChange.swift:20 | Username | full page |
| Features/Profile/UsernameChange.swift:21 | Not enough gold | centred card |
| Features/Root/RootView.swift:31 | Error: not saved or could not open | centred card |
| Features/Root/RootView.swift:35 | Reminders | centred card |
| Features/Season/BattlePassPage.swift:55 | Box odds | full page |
| Features/Season/BattlePassPage.swift:57 | Claim a season reward | centred card |
| Features/Settings/FeedbackEntry.swift:31 | Send feedback | full page |
| Features/Settings/SettingsHelp.swift:34 | Send feedback | full page |
| Features/Settings/SettingsHelp.swift:37 | Acknowledgements | full page |
| Features/Settings/SettingsView.swift:22 | What's new | full page |
| Features/Staff/CompanyLabourCard.swift:31 | Pay rules | centred card |
| Features/Staff/HireTalkView.swift:383 | Promises in a hiring talk | full page |
| Features/Start/FounderSetupScreen.swift:135 | Start failed | centred card |
| Features/Start/StartView.swift:207 | Settings | full page |
| Features/Start/StartView.swift:208 | What's new | full page |
| Features/Store/BoxHaul.swift:76 | Put a box item up for auction | full page |
| Features/Store/BoxStage.swift:464 | Not enough gold | centred card |
| Features/Store/BoxView.swift:102 | Odds and rules | full page |
| Features/Store/BoxView.swift:103 | Not enough gold | centred card |
| Features/Store/PurchaseUI.swift:136 | Purchase | centred card |
| Features/Store/PurchaseUI.swift:139 | Keep your purchases | centred card |
| Features/Store/StoreApp.swift:67 | Not enough gold | centred card |
| Features/Store/StoreApp.swift:73 | Odds and rules | full page |
| Features/Store/StoreApp.swift:85 | Free gold | full page |
| Features/Trophies/ProfileShelf.swift:117 | Item detail and collections | full page |
| Features/Trophies/ProfileShelf.swift:118 | Item detail and collections | full page |
| Features/Ventures/PitchPageView.swift:45 | Confirm withdrawing a pitch | centred card |
| Features/World/ElectionScreen.swift:524 | Choose a trade | full page |
| Features/World/PresidentScreen.swift:137 | Choose a trade | full page |
| Features/World/WorldCountries.swift:318 | Choose which company to open abroad | full page |

## mbConfirm

Centred confirmation card (`MBPopupLayer.detent` forces `.card` for confirmations). Used by the files that call `.mbConfirm($pending)`; each asks before one action.

## mbPopup

| Where | For |
| --- | --- |
| Features/Decisions/DecisionPopup.swift | A decision card from the game |
| Features/Gallery/GalleryPopups.swift | Debug gallery samples |

## fullScreenCover (full screen)

Box opening, purchase page, store offer, paywall, account page, cosmetic try-on, investor call, dividend call, joint venture vote and call.

## Changed to full pages in this pass

| What | Was |
| --- | --- |
| Franchise application | bottom drawer |
| Dress your plot (plot and place page) | 85% bottom drawer |
| Sell a company (marketplace deal) | signing card |
| Sell an item (marketplace deal) | signing card |
| AirStay rent actions | popup page, now a pushed page |
| Lend to a manager or star worker | popup page, now a pushed page |
