# Map: shell-start-home

Read-only map of the app shell, start flow, Home, Inbox, tutorial, paywall, settings and saves.
Paths are relative to `native/App/Ledger` unless they start with `/`. Nothing here was run: the app does not compile on Linux, so every statement is from reading the code.

Files read in full: `LedgerApp.swift`, `Features/Start/*` (3), `Features/Home/*` (9), `Features/Inbox/*` (2), `Core/FirstRunTutorial.swift`, `Core/RatingRequest.swift`, `Features/Paywall/*` (3), `Features/Phone/SaveSlotsView.swift`, `Features/Phone/SettingsView.swift`, `Features/Online/TermsView.swift`, `Features/Online/AccountSettingsGroup.swift`, `Features/Online/SignInButtons.swift`, `Design/AppLaunchSplash.swift`, `Design/CoachMarks.swift`, `Design/GuideMarks.swift`. Context read outside the slice to trace the journey: `Features/Root/RootView.swift`, `Features/Companies/CompaniesView.swift`, `Design/Motion.swift`, `Design/MotionFinance.swift`, `Design/Haptics.swift`, `Design/SoundCues.swift`, `Design/HeldValue.swift`, `Design/LiveSparkline.swift`, `Design/CenterSheet.swift`, `Design/PopupEntrance.swift`, `Design/ButtonSystem.swift`, `Features/Profile/HomeProfileControls.swift`, `Features/Goals/HomeGoalStrip.swift`, `Features/Phone/PhoneAppScreen.swift`, parts of `Core/GameStore.swift`.

## Overview

This slice is everything a player meets before the game proper and the screen they return to between every day: launch, the legal gate, the start menu, the five-step new-game form, the Home tab, the Inbox, the tutorial overlays, the paywall card, Settings and save slots.

How it feels today, stated plainly:

- There is no cold-launch moment. The system launch screen is a flat colour (`project.yml:115-116`, `LaunchBackground` = #0F1011). The first frame is either a legal page with a text field (first install) or a stock gold `ProgressView` spinner (returning player, `Features/Root/RootView.swift:21`). `AppLaunchSplash` is not a launch splash: it is the 0.5 s icon card shown when a phone app opens inside the game (`Features/Phone/PhoneAppScreen.swift:51`).
- Every top-level change is a hard cut: Terms to Start, Start to setup, each setup step to the next, setup to Home (`Features/Root/RootView.swift:17-25`, `Features/Start/StartView.swift:39-45`, `Features/Start/NewPlayerSetup.swift:52-58`). None has a transition, sound or haptic of its own.
- The whole slice (about 3,900 lines) has 14 animation call sites. Every one is an opacity fade, a 0.22 s ease or a trim. There are 41 haptic call sites; 36 are the same soft tap. There is no sound call in the slice. Sounds are off by default and are stock iOS system sound IDs (`Design/SoundCues.swift:9-15`, `:23`); the bundle holds no audio file.
- Screens are single columns of text rows split by hairlines with chevrons, on a pre-blurred photo (`HomeBackdrop` is one 268×479 JPEG stretched to the full screen, `Design/Components.swift:203-220`). Art that exists in the asset catalogue (trade pictures, faces, avatars, backdrops) is almost unused here: Home shows a 36 pt avatar, a 28 pt company thumb and a 44 pt reward thumb.
- The founding of the player's first company, the day turning over, the daily login reward and the end of the tutorial are the four biggest emotional beats in the first five minutes. Today they are, in order: a synchronous main-thread load followed by a hard cut; a 3 pt ring around a pill; a text popup with a "Done" button; and nothing at all.

## The first five minutes, step by step

1. **Icon tap.** System launch screen: flat #0F1011. No logo, no wordmark.
2. **First frame, first install.** `RootView` checks `termsAccepted` first (`Features/Root/RootView.swift:18`), so the first thing the player ever sees is `TermsView`. Its palette is `passport` (`Features/Online/TermsView.swift:24`): purple-black ground #15121A with a peach accent #EDA98A (`Design/AccountPalettes.swift:4-9`), which is not the charcoal and gold of the game that follows. Content: a 44 pt ring with a serif "L", "Terms and conditions", a card with five legal paragraphs, two web links, then pinned at the bottom a "Choose a username" text field, two caption lines and an "Accept and continue" button at 50% opacity until the name is valid. The player's first action in the game is typing into a form under legal text.
3. **Accept.** `Haptics.tap` (`TermsView.swift:73`), the flag flips, hard cut to `StartView`. The ground colour jumps from purple-black to charcoal.
4. **Start screen.** Top-right settings glyph, "Ledger" in a 44 pt system serif, the line "A business tycoon game, played one day at a time." (`StartView.swift:65-67`). Below it, because the four onboarding JPEGs exist (`Assets.xcassets/Onboarding`), a page-style `TabView` with system page dots shows four pictures with captions "Open a business", "Hire your people", "Grow it, keep the books", "Top the rich list" (`StartView.swift:167-211`). A "Start" button is pinned to the bottom on an opaque bar. Nothing moves unless the player swipes the pictures.
5. **Start.** `Haptics.tap`, `settingUp = true`, hard cut to `NewPlayerSetup` (`StartView.swift:99`, `:39-45`).
6. **Avatar step** (shown as an overlay because there is no avatar yet, `NewPlayerSetup.swift:65`). "Create your look / Before your first company". A 170 pt portrait on a grey card, a Face / Hair / Outfit segment, a grid of 76 pt tiles, then a "Username" field prefilled with the name typed on the Terms page: the player is asked for a username twice within a minute (`TermsView.swift:62`, `AvatarSetupStep.swift:51`, `:93`). "Continue" removes the overlay with no transition.
7. **Step 1 "Where do you live?"** A search field, six country rows (emoji flag, name, chevron) and a "Previous · 1 of N · Next" pager (`NewPlayerSetup.swift:93-136`). Tap a row: selection haptic, hard cut.
8. **Step 2 "What do you open?"** A spinner "Pricing the trades" over five redacted rows while a preview game is built off the main thread (`:151`, `:173-180`), then a two-column text table "Trade | Start-up", five rows per page with the same pager. No trade art.
9. **Step 3, the trade.** Its one-line pitch, a "Start-up cost" row, a caption about the bank loan once it resolves, and "Open {trade}", disabled without a spinner until the terms arrive (`:212-241`).
10. **Step 4 "Name your company".** A text field over a hairline, prefilled; the keyboard opens by itself (`:266`). The header can now read "Step 4 of 4" after reading "of 5" on the three steps before (`:71`).
11. **Step 5 "How you play"** only when the trade has two sales channels: choice cards and "Start" (`:269-276`).
12. **Start.** `store.newGame` builds the world synchronously on the main thread (`Core/GameStore.swift:402-413`; `GameEngine.newGame` decodes every resource file) with no loading state. Then `engine` is set and `RootView` swaps to `GameShell`: a hard cut to Home. The founding of the company has no beat at all.
13. **First Home.** Avatar with level badge, flag and date, player name, gold chip, Inbox button; "Net worth" with a 42 pt serif figure, "No change yet: play a day to see it move", three columns of which two read "–"; no sparkline yet; a "Next goal" row; a Battle Pass row with a "Get the pass" button; a "World · Live" row saying "Looking around"; one company row; a Store button and a "Next day" pill bottom-right; the pill tab bar.
14. **Within the first second** `HomeSummary.task` pays the login streak and raises a compact popup: "Daily streak / Day 1: +1 gold / Done" (`HomeView.swift:45-48`). The tutorial waits while any popup is open (`CoachTourHost.swift:27-29`), so the player's first event on Home is a text popup.
15. **Tutorial, 1 of 6.** 0.3 s after the popup closes a note card appears with no transition on the far side of the screen from the control: "Tap your company to open it. · 1 of 6 · Skip" (`GuideMarks.swift:29-51`). Nothing marks the row for five seconds (`GuideTiming.idleNanos`); then a 3 pt accent rectangle pulses around it with an SF Symbol hand bobbing (`:55-84`).
16. **Steps 2 to 6** use the same note: pick a product and set a price in the company, tap Next day, open the Inbox from the Phone tab, read a message marked "Read next", claim a goal on Home. Next day draws a ring round the pill, fires a light impact and (if sounds are on) a system tick, opens the daily report, and afterwards the net-worth digits roll and flash. Claiming shows "Rewards claimed" for 1.3 s; its `goldPulse` is an empty modifier (`Design/MotionFinance.swift:27-30`).
17. **Tutorial ends.** The note disappears. No message, no sound, no reward screen. `firstRun.tour` is written and never read (`Core/FirstRunTutorial.swift:42`).
18. **Returning player.** Launch colour, gold spinner, Home. `StartView` is never seen again unless the player leaves through Settings or parks a career, so the game has no title screen for the people who play it most.

---

## Surfaces

Each section: reach, look, motion and feedback, states, why it reads as a page, signature moment, performance, effort.

### 1. LedgerApp (app shell and cold launch)
`LedgerApp.swift:5` · component

- **Reach / do.** App entry. Builds the store, entitlements, purchases, ads and the online session, sets UIKit appearances, mounts `RootView`.
- **Look.** Nothing of its own. Launch screen is a flat colour. While a save loads, `RootView.swift:21` shows a centred stock `ProgressView` tinted gold.
- **Motion / feedback.** None. No transition between launch screen, spinner and game. `scenePhase` handling at `:68-71` saves on background and calls `showReturnRecap` on active.
- **States.** Loading: bare spinner. Load failure: falls to `StartView` with a problem card. First install: straight to `TermsView`. Debug: `-popupGallery` (`:45-46`).
- **Why it reads as an app.** A premium title has a logo sting and a title screen that covers loading. Here the loading indicator is the system one and the first screen is either a form or the game with no arrival.
- **Signature moment.** The ledger opens: a closed leather ledger with a gold "L" seal on the launch colour, the seal is pressed (one firm haptic, one custom sound), the cover lifts and its first page becomes the start screen or, for a returning player, turns straight into Home. The save loads under the cover so no spinner is ever seen.
- **Performance.** `:22-31` configures `UITabBarAppearance` though the phone uses the custom `PillTabBar` and the iPad a sidebar; `:40` sets `UITableViewCell.appearance()`, which SwiftUI lists no longer use. Both look dead. Three `.task` blocks plus two keyed tasks start at once on the first frame (`:54-60`).
- **Looks broken.** The "since you left" recap is only requested when the scene turns active (`:70`). On a cold launch that normally happens before the save has loaded, the guard at `Core/GameStore.swift:181` fails, and nothing asks again after `loadInitialSave` finishes, so the recap waits for the next background and foreground cycle. The comment at `GameStore.swift:180` says the opposite is intended.
- **Effort.** M.

### 2. AppLaunchSplash
`Design/AppLaunchSplash.swift:3` · overlay

- **Reach / do.** Wraps every phone app except Profile (`Features/Phone/PhoneAppScreen.swift:48-52`), so it covers Inbox and Settings in this slice. Tap anywhere to skip.
- **Look.** A 128 pt flat icon tile, the app name in 30 pt serif, on a vertical gradient from the app tint at 30% to near black.
- **Motion / feedback.** Icon scales 0.86 to 1 over 0.22 s (`:23`, `:35`), waits 0.5 s (`:36`), fades out 0.22 s (`:17`, `:62`). No haptic, no sound.
- **States.** Reduce Motion: no scale. `-showcase`: hidden. No per-app variation beyond tint.
- **Why it reads as an app.** It is a fixed delay in front of content that is already loaded. It appears after a stock navigation push, so the icon does not come from where the player tapped.
- **Signature moment.** The icon the player tapped lifts off the phone grid, grows to the centre and unfolds into that app's header, with one flourish per app: the Bank's vault dial clicks a quarter turn, the Inbox's envelope flap opens, News prints its masthead.
- **Performance.** The overlay sits on top of content that is built underneath at the same time, so the 0.5 s hides no work. Half a second of added delay on every app open.
- **Effort.** S for the splash itself; the icon-to-header continuity belongs with the navigation work.

### 3. TermsView
`Features/Online/TermsView.swift:20` · screen

- **Reach / do.** First install only, before anything else (`RootView.swift:18-19`). Read, type a username, accept.
- **Look.** Passport palette. Seal ring, serif heading, one card with five paragraphs, "Full terms" and "Privacy" links that leave the app, then a pinned footer: text field, validation caption, age line, full-width button.
- **Motion / feedback.** `Haptics.tap` on accept (`:73`). No animation of any kind. The button toggles between 50% and 100% opacity without animation (`:84`).
- **States.** Invalid name: red caption (`:69`). Empty name: grey rule text. No server uniqueness check here, although the caption says "Usernames are unique" (`:70`); the check only happens on the avatar step.
- **Why it reads as a page.** It is a terms page with a form field. It is also the opening shot of the game.
- **Signature moment.** A founding contract on paper: the player signs by typing, the name is inked on the signature line as they type, and "Accept" presses the gold seal into the page with a thud.
- **Performance.** None of note.
- **Effort.** S. Larger question for the plan: whether this screen should come first at all, or after a title screen.

### 4. StartView (start menu)
`Features/Start/StartView.swift:10` · screen

- **Reach / do.** After Terms on first install; after "Back to the start menu" in Settings (`SettingsView.swift:160`); after "Start a new career" (`SaveSlotsView.swift:103`); after a failed load. Start, Continue or New game; open Settings.
- **Look.** Photo backdrop under gradients. Settings glyph top-right. "Ledger" 44 pt serif and a one-line tagline, left aligned. Then one of four bodies (`:71-79`): the problem card, the save summary, the picture carousel, or a three-row list. Buttons pinned at the bottom on an opaque `Theme.page` bar (`:107`), which cuts a hard edge across the photo.
- **Save summary** (`:126-147`): the label "Your game", the player name, flag and country and date, and three figures: Week, Companies, Saved. No company name, no trade picture, no net worth, no avatar.
- **Fallback list** (`:110-124`): three `LedgerRow`s whose subtitles are empty strings; shown only if the onboarding images are missing.
- **Motion / feedback.** `Haptics.tap` on Settings, Continue, New game, Start, Try again (`:57`, `:92`, `:95`, `:99`, `:156`). No animation. Swap to setup is a hard cut (`:39-45`). Continue calls `store.loadCurrent()` synchronously with no loading state (`:92`, `Core/GameStore.swift:304-309`). Starting over an existing save asks through the shared confirm popup (`:25-29`) and ends with a success haptic.
- **States.** Problem: grey card with warning glyph, the error text, "Try again". Saved game with unreadable summary: "A saved game is waiting." No loading state for Continue. No state for a signed-in player whose account has a game but this phone does not (that is handled later by a system action sheet, section 29).
- **Why it reads as a page.** It is a heading, a paragraph, a carousel and a button. There is no world, no light, no sound, no sense of a place the player is about to enter, and the returning player's own business is three numbers.
- **Signature moment.** The title screen is the player's own shopfront at night: the first company's sign, lit, on a street, with the week and net worth on a brass plate; "Continue" opens the door and the camera pushes through into Home. With no save, the unit is empty with a "To let" board.
- **Performance.** `:18` is a stored property that decodes `countries.json` (112 KB) and `city_market.json` (35 KB) on the main thread every time `StartView()` is constructed, and `RootView` constructs it on every body pass while no game is loaded. It is used for one flag lookup (`:130`). `StartPictures.ready` (`:175`) resolves four images on each body pass.
- **Effort.** L.

### 5. StartPictures
`Features/Start/StartView.swift:167` · component

- **Reach / do.** Shown on the start screen when there is no save and no load problem. Swipe through four pictures.
- **Look.** Page-style `TabView` with system page dots (`:198`), 1170:1600 aspect, at most 420 pt wide, a black gradient and a white bold caption bottom-left. The system page dots sit on the picture under the caption.
- **Motion / feedback.** System paging only. No auto-advance, no parallax, no caption animation, no haptic.
- **States.** Missing images: the component is replaced by the text list.
- **Why it reads as a page.** It is an app-store screenshot carousel placed inside the app.
- **Signature moment.** Each picture is a slow push-in on a scene from the game with its caption written in as a ledger entry, advancing on its own, the last one handing over to the Start button.
- **Performance.** Four 1170×1600 JPEGs decoded at full size (about 7 MB each in memory) for a view at most 420 pt wide.
- **Effort.** M (replaced outright if the title screen becomes a scene).

### 6. NewPlayerSetup (container)
`Features/Start/NewPlayerSetup.swift:8` · screen

- **Reach / do.** Start or New game. Holds the header and switches five steps (`:52-58`).
- **Look.** `AppHeader`: back arrow, a title, "Step n of 5" as caption text (`:79`). No progress bar, no preview of what is being built. Content is left aligned in a 560 pt column with fixed paddings.
- **Motion / feedback.** None on step change, forward or back. Back is the arrow only.
- **States.** Step count flips from "of 5" to "of 4" on step 4 when the trade has one sales channel (`:71`). The avatar step is not counted.
- **Why it reads as a form.** It is a wizard: one question per page, a step counter, a Next button. Nothing accumulates on screen, so the player never sees the company taking shape.
- **Signature moment.** One continuous scene instead of five pages: an empty shop unit that fills in as the player answers. The street and currency change with the country, the trade dresses the window, the cost is counted out on the counter, the name is painted on the sign, and "Start" flips the door sign to Open and walks the camera inside to Home.
- **Performance.** `currency` (`:47`) rebuilds `Currency` and `ExchangeRates` on every access and is read once per trade row.
- **Effort.** L.

### 7. AvatarSetupStep
`Features/Start/AvatarSetupStep.swift:4` · flow-step

- **Reach / do.** Overlay on setup when the profile has no avatar (`NewPlayerSetup.swift:65`). Pick face, hair, outfit; confirm a username.
- **Look.** Header, a 170 pt half-body portrait on a grey rounded card, a three-way segment, a grid of pick tiles (owned first, locked ones greyed with a lock), the username field with a status line and a rule caption, "Continue" pinned.
- **Motion / feedback.** `Haptics.tap` on Continue (`:41`); selection haptics inside the pickers. The portrait changes instantly when a part is picked; no cross-fade. Tapping a locked item prints an accent caption "Title: how to get it." (`:34`, `:87`).
- **States.** Name taken or invalid: status line and a disabled button. Checking: a status line only. A random "Trader1234" is suggested when no name exists (`:58-64`). Back closes the whole setup (`:27`).
- **Why it reads as a form.** A preview box above a tabbed option grid above a text field. Locked items are shown to a brand-new player who cannot own anything yet, so part of the first creative choice is a list of things they may not have.
- **Signature moment.** The portrait sits in the photo window of a founder's ID card; the username is embossed on the card as it is typed, and an "Available" stamp lands when the server confirms it.
- **Performance.** Each tile renders a full layered avatar (`AvatarHead` over `HalfBodyAvatar`) per option; the grid is lazy.
- **Effort.** M.

### 8. Country step
`Features/Start/NewPlayerSetup.swift:93` · flow-step

- **Reach / do.** Step 1. Search or page through countries, tap one.
- **Look.** Search field, six rows of emoji flag + name + "Your region" + chevron at 52 pt, and a Previous / "1 of N" / Next pager (`:124-136`).
- **Motion / feedback.** `Haptics.choose` on pick (`:139`), `Haptics.tap` on pager buttons (`:127`, `:132`). No animation when the page changes.
- **States.** No match: `EmptyState` with a globe glyph (`:103`). Device region is listed first.
- **Why it reads as a form.** Paging through a list six at a time with Previous and Next is a web table pattern; a phone list scrolls.
- **Signature moment.** A globe turns to the chosen country, a pin drops, and every price on the following steps is shown changing into that country's currency.
- **Performance.** The whole list is filtered on each keystroke (small).
- **Effort.** M.

### 9. Trade step
`Features/Start/NewPlayerSetup.swift:146` · flow-step

- **Reach / do.** Step 2. Choose the first business.
- **Look.** Column labels "Trade" and "Start-up", five text rows per page (name, pitch, cost, chevron), the pager, and a caption "Bigger trades open as you level up."
- **Motion / feedback.** `Haptics.choose` on pick (`:205`). Rows appear all at once when loading ends.
- **States.** Loading: spinner with "Pricing the trades" and five redacted placeholder rows (`:151`). A trade with no cost shows "n/a" (`:200`). No empty or error state if the list comes back empty: the step is blank.
- **Why it reads as a form.** The single most important choice of the game is a price list. The asset catalogue has `Art/Trades`; none is shown.
- **Signature moment.** Trades as shopfronts on a street the player walks along: each has its window art, a price tag for the start-up cost, and lights up when chosen.
- **Performance.** Builds a full preview game per country to price the trades (off the main thread).
- **Effort.** M.

### 10. Trade detail step
`Features/Start/NewPlayerSetup.swift:212` · flow-step

- **Reach / do.** Step 3. Read the cost, tap "Open {trade}".
- **Look.** The pitch line again, one label-value row, one caption, one button.
- **Motion / feedback.** `Haptics.tap` (`:226`). The cost can change value silently when the exact terms replace the estimate (`:217`).
- **States.** Waiting for terms: button disabled, no indicator (`:228`). If the terms call returns nil the button stays disabled for good and nothing says why.
- **Why it reads as a form.** A confirmation page with one number.
- **Signature moment.** The cashier's count: savings laid out as notes, the start-up cost taken away, the bank's loan slip sliding in to cover the gap, and what is left pushed across the counter.
- **Performance.** Builds another full preview game off the main thread (`:233`). `open` then calls `GameEngine.suggestedCompanyName`, which decodes all game data on the main thread at the tap (`:245`).
- **Effort.** S.

### 11. Company name step
`Features/Start/NewPlayerSetup.swift:251` · flow-step

- **Reach / do.** Step 4. Accept or change the suggested name.
- **Look.** A text field in the figure style over a hairline, the caption "Tap the name to change it." (shown while the field is already focused), and Next or Start.
- **Motion / feedback.** `Haptics.tap` (`:262`). Keyboard opens on appear.
- **States.** Empty name falls back to the suggestion (`:282`). No validation message, no length limit shown.
- **Why it reads as a form.** A single input and a submit button.
- **Signature moment.** A signwriter paints each letter onto the shop sign above the window as the player types.
- **Performance.** None.
- **Effort.** S.

### 12. Sales channel step
`Features/Start/NewPlayerSetup.swift:269` · flow-step

- **Reach / do.** Step 5, only for trades with more than one channel. Choose consumers or businesses, Start.
- **Look.** A card section "How you sell" with a caption that the choice is permanent and two or more choice cards, then "Start". The header title is "How you play" (`:77`) while the card says "How you sell".
- **Motion / feedback.** `Haptics.tap` on Start (`:272`).
- **States.** Skipped silently for single-channel trades.
- **Why it reads as a form.** Radio cards and a submit button; a permanent decision with no picture of the difference.
- **Signature moment.** Two doors: a shop counter with people queuing, or a loading bay with a delivery van; the chosen one opens.
- **Performance.** None.
- **Effort.** S.

### 13. HomeSummary (the Home tab body)
`Features/Home/HomeView.swift:7` · tab

- **Reach / do.** Launch tab; hosted by `CompaniesView` (`Features/Companies/CompaniesView.swift:88`), which adds the company list, the dock and the ad bubble. Read the position, open a company, play the next day.
- **Look.** One left-aligned column: top line, optional "Cash is tight" caption with a 6 pt dot, optional "Plus has ended" caption, net-worth block, then goal, Battle Pass and World rows drawn as hairline rows (`homeRow`, `:280-287`), then companies. Background: a 16 KB pre-blurred photo under gradients.
- **Motion / feedback.** None of its own. Children animate figures. The streak reward arrives as a plain notice popup (`:45-48`).
- **States.** New game: mostly dashes and "No change yet". Cash tight: a static caption, no pulse (`:58-66`). No companies: an `EmptyState` with "Choose a trade" (in `CompaniesView`). Game over is a separate screen.
- **Why it reads as a page.** It is a dashboard: label, big number, sub-numbers, list rows with chevrons. Nothing shows the business as a place or the day as a time; the screen looks the same on day 1 and week 200 apart from the digits. In the first seconds the Battle Pass row and the Store button are as prominent as the player's own company.
- **Signature moment.** The day itself: Home carries the time of the game week as light, a seven-day arc from Monday morning to Sunday night, and when a day is played the light sweeps to the next position as the figures settle.
- **Performance.** `.task` at `:45` runs each time the tab is rebuilt (`TabPager` rebuilds on every tab switch) and, when server-backed, makes a login-claim request each time (`Core/ProfileStreak.swift:23-37`, `Core/Online/StoreSession.swift:530-537`; no guard for "already claimed today" before the call). All children observe the whole `GameStore`, so any publish re-evaluates the column. `store.homeEvents` is filled every day with up to 12 "what happened" lines (`Core/GameStore.swift:516-521`) and no view reads it.
- **Effort.** L.

### 14. HomeTopLine
`Features/Home/HomeView.swift:69` · component

- **Reach / do.** Top of Home. Profile, gold (opens Store), Inbox.
- **Look.** 36 pt profile picture with a gold level capsule and a 3 pt XP line, the date with flag, the name as title, a gold chip "● 1,234 +", a 40 pt glass circle with the inbox glyph and a red bubble.
- **Motion / feedback.** `Haptics.tap` on all three. XP line animates width through `ProgressLine`. The gold number has no content transition, so gold changes snap. The red badge appears and disappears without animation.
- **States.** Empty name falls back to "there" (`:55`).
- **Why it reads as a page.** A standard app header: avatar, title, two icon buttons.
- **Signature moment.** The level ring around the portrait fills and, on a level-up, flashes and bumps the number; gold arriving flips the coin and counts up.
- **Performance.** The gold chip starts `session.load()` on every appearance (`Features/Profile/HomeProfileControls.swift:54`).
- **Effort.** S.

### 15. NetWorthCard
`Features/Home/HomeView.swift:96` · component

- **Reach / do.** Centre of Home. Shows net worth; tap opens Insights.
- **Look.** "Net worth" label and an "Insights" link with a lock for non-Pro; the figure at 42 pt serif; a change line ("+X profit today · +Y this week"); three columns "Your account", "A week ago", "A month ago" with ▲/▼ text deltas; a sparkline 32 pt tall (64 on iPad).
- **Motion / feedback.** This is the only place in the slice with real figure motion. `RollingMoney` rolls digits over 0.7 s and flashes a green or red overlay that fades over 1.6 s (`Design/HeldValue.swift:53-65`); `HeldValue` holds the old figure while the day report is open so the roll plays after it closes (`HeldValue.swift:21-29`); `LiveSparkline` grows or slides its last point over 0.7 s (`Design/LiveSparkline.swift:108-119`); `drawsItself` wipes the line in once over 0.6 s (`:159`). `Haptics.tap` on tap (`:136`). No haptic or sound tied to the figure changing.
- **States.** New game: "No change yet: play a day to see it move" and two "–" columns (`:182`, `:233`); no chart under two points. Negative: figure in loss colour.
- **Why it reads as a page.** A KPI tile. The whole card is one button, so the hero number of the game is a link to an upsell for most players. The week and month columns restate what the change line already says.
- **Signature moment.** The day's result is paid in: when the daily report closes, the profit flies from where the report was into the figure, the digits roll with a short coin tick per digit place, and the chart draws the new day with a lit head that settles.
- **Performance.** Body reads memoised store values, then builds three derived values and a snapshot struct on each pass (`:126-135`); three `onChange` handlers re-snapshot. Acceptable; the cost is that every store publish re-runs it.
- **Leftover.** `.coachAnchor(.happened)` at `:172` has no coach mark that uses it.
- **Effort.** M.

### 16. HomeGoalStrip (context, defined outside the slice)
`Features/Goals/HomeGoalStrip.swift:6` · component

- Listed because it is the third thing on Home and the last tutorial step. "Rewards ready (n)" with a Claim capsule, or "Next goal" with a chevron. Claim fires `Haptics.success` (in the store) and swaps to "Rewards claimed" for 1.3 s with no transition; `goldPulse` on the check mark does nothing (`Design/MotionFinance.swift:27-30`). Body rebuilds all mission entries on every pass (`:13`). It belongs to the Goals slice; the reward claim on Home needs to be decided with it.

### 17. HomePassCard
`Features/Home/HomePassCard.swift:5` · component

- **Reach / do.** Home row. The reward thumb opens its preview, the text opens the pass, "Get the pass" opens the Store.
- **Look.** A 44 pt reward thumb, a caps label "Battle Pass · tier n of N" or "n rewards ready", "Next: {reward}", a 5 pt gold bar, and either a chevron or a filled accent capsule "Get the pass".
- **Motion / feedback.** `Haptics.tap` (`:21`, `:37`). The bar is a private `HomePassBar` (`:61-73`) with no animation, unlike the shared `ProgressLine`. The switch to "rewards ready" only changes the label colour.
- **States.** Complete: "Every reward is within reach" and a trophy glyph. Premium closed: the next premium reward is shown as the lure. The lock label says "Reach level n" for a tier (`:20`).
- **Why it reads as a page.** A list row with an inline call-to-action button; the same shape as an in-app banner.
- **Signature moment.** The next reward sits in a small display case: the bar fills toward it with a gold run of light, and when a tier is reached the case opens and the item lifts out.
- **Performance.** `GeometryReader` for a bar that could be a scaled shape.
- **Effort.** S.

### 18. HomeWorldStrip
`Features/Home/HomeWorldStrip.swift:7` · component

- **Reach / do.** Home row. Tap a chip to go to player news, Market, Invest, Auctions or Group.
- **Look.** "World", a 6 pt green dot, "Live", an "All" link; a horizontal scroll of 210 pt glass cards with a glyph, two lines of text and a tag.
- **Motion / feedback.** `Haptics.tap` on every chip (`:38`, `:66`, `:81-89`). The "Live" dot is static. Chips are replaced in one step when a load finishes; no insertion animation, no auto-scroll.
- **States.** Loading: "Looking around". Empty: "Quiet for now. Other players' news, auctions and offers show here." No error or offline state: a failed fetch looks the same as an empty world.
- **Why it reads as a page.** A horizontal card carousel under a section header. "Live" is a label; nothing on screen is live.
- **Signature moment.** A ticker tape: items print in from the right with a teleprinter cadence, a new item nudges the tape, and an auction about to end counts down on the tape itself.
- **Performance.** `.task(id:)` at `:62` runs on every game day and every time Home is rebuilt, and each run makes a `news_feed` request for 60 rows and an auction refresh (`:108-114`). So each press of Next day costs two network calls. The chip row is a plain `HStack` (at most about eight items).
- **Effort.** M.

### 19. NextDayDock
`Features/Home/NextDayDock.swift:4` · component

- **Reach / do.** Bottom-right of Home, above the tab bar. The pill advances a day; the round button opens the Store.
- **Look.** A 44 pt glass circle with the Store glyph and an accent ring; a glass capsule with an SF Symbol `play.fill`, "Next day" and "Day n of 7".
- **Motion / feedback.** `Haptics.tap` on both (`:30`, `:52`). On advance a 3 pt accent stroke trims around the capsule (`:67-72`). Two animations are set on the same value: `withAnimation(.linear(duration: 0.35))` at `:24` and an implicit 0.22 s ease at `:71`; the implicit one is the closer modifier, so the ring probably completes in 0.22 s and then sits until the 0.35 s sleep in `GameStore.nextDay` ends (`Core/GameStore.swift:452`). After the engine runs: a light impact (`GameStore.swift:483`) and, with sounds on, system sound 1104 for a day or 1057 for a week (`:484`).
- **States.** "Running" while busy; "Answer first" when a decision blocks (opens that message); "Game over". Disabled states have no styling of their own: `PressableStyle` does not read `isEnabled` and the pill's colours are set explicitly, so a disabled pill most likely looks the same as a live one (`:78`). The seventh day is not marked as the week closing.
- **Why it reads as a page.** The game's core verb is a floating action button with a play icon. The Store button sits beside it at equal visual weight.
- **Signature moment.** Turning the day: seven pips on the pill for the week, the press tears off a calendar leaf and the pill's light runs sunrise to sunset; on day seven it becomes "Close the week" and stamps.
- **Performance.** None. `DayChip` (`:85-91`) carries three fields no view reads; only `profit` is used (`HomeView.swift:153`).
- **Effort.** M.

### 20. HomeDecisionPopup
`Features/Home/HomeDecisionButtons.swift:8` · popup

- **Reach / do.** Raised on Home's root when a decision is waiting and no tutorial, day run or report is open (`Core/GameStore+Popups.swift:8-17`, `:52-56`). Answer, or "Later" to send it to the Inbox.
- **Look.** A medium popup card: the title, the body text, the company name as a caption, then answer buttons (No left and Yes right at equal size, others stacked) and a small grey "Later".
- **Motion / feedback.** Popup-system entrance: spring from scale 0.88 and 12 pt lower (`Design/PopupEntrance.swift`), an appear haptic (`Design/CenterSheet.swift:118`). `Haptics.tap` on each answer and on Later. Outcome is a second "Done" popup.
- **States.** Bad tone switches the popup tone to warning. A message that is no longer open renders an empty group (`:15`).
- **Why it reads as a page.** A dialog box with text and buttons. Nobody is asking: `InboxMailRow` can find the sender's face (`InboxMailRow.swift:151-162`), this popup does not show it.
- **Signature moment.** Someone comes to the desk: the sender's portrait and name lean in from the edge, the message is a memo slid across, and the chosen answer is stamped on it before it is carried off.
- **Performance.** Looks the message up by linear search on every body pass (`:15`); small.
- **Effort.** M.

### 21. InsightsView
`Features/Home/HomeInsights.swift:5` · sheet

- **Reach / do.** Tap the net-worth block. Pro players read three charts; others see a lock card.
- **Look.** Three cards: "Net worth over time" with a 90 pt line, "Company value, last 30 days" with up to six bars, "Cash runway" with a headline and a 60 pt line. For non-Pro the three cards are blurred at radius 9 under a centred card: lock glyph, "See where your money is going", "Unlock with Ledger Pro".
- **Motion / feedback.** On appear `drawn` goes 0 to 1 over 0.6 s (`:30`): lines trim in, fills wipe, bars grow. `Haptics.tap` on Unlock (`:38`). The reveal also plays under the blur.
- **States.** New game: the line shape draws nothing under two points (`:159`), so the first card is a title over a blank 90 pt space; "No company history yet."; "Cash is holding steady". A new non-Pro player therefore sees blurred blank cards behind the lock.
- **Why it reads as a page.** A blurred-content paywall is the standard web pattern for gated articles.
- **Signature moment.** A sealed folder from the accountant: for Pro the band is cut and the charts ink themselves in line by line; for others the folder stays banded with the first line of each page legible above the band.
- **Performance.** `engine.netWorthSeries(days: 365)` and the company moves are recomputed in body without the store's memo (`:53`, `:73-82`). A live blur over three cards. `GeometryReader` inside each of up to six rows (`:108`).
- **Effort.** M.

### 22. LevelLadderView
`Features/Home/LevelLadder.swift:6` · sheet

- **Reach / do.** "Level map" popup from Goals and Profile (`Features/Goals/GoalsApp.swift:496`, `Features/Profile/ProfileView.swift:33`). Scroll the levels.
- **Look.** "Level n" with XP and a 4 pt bar; a "Next unlock" glass card; a "Next outfit" card with a thumb; then one glass row per level from 1 to the top: number, unlocks with a check or lock, outfit chip, gold chip, a "You are here" tag and gold border on the current row; a footnote.
- **Motion / feedback.** Bars animate through `ProgressLine`. On appear it jumps to the row above the current level with no animation (`:26-28`). No haptics.
- **States.** Ladder switched off: a note. Everything open: a note. Top level: "You reached the highest level." Reached rows drop to 75% opacity.
- **Why it reads as a page.** It is called a map and a ladder and is drawn as a list of bordered rows.
- **Signature moment.** A tower seen from the street: each level is a floor, lit when reached, with the player's avatar at the window of the current one; opening the sheet rides the lift up from the ground floor to that window.
- **Performance.** Rows are in a `LazyVStack`; each row calls `LevelGates.unlocks(atLevel:)` and looks up cosmetics.
- **Effort.** M.

### 23. LevelLockCard, LevelLockScreen, LevelGuard, HomeNextUnlock, LevelLockRow
`Features/Home/LevelLock.swift:10`, `:36`, `:52`, `:84`, `:62` · component

- **Reach / do.** The card stands in for locked features across company screens and Market; the screen replaces Auctions and World until their level (`Features/Phone/PhoneAppScreen.swift:88`, `:94`); `HomeNextUnlock` is used only in Goals despite its name.
- **Look.** Lock glyph and title, one line of why, a 4 pt gold bar, "Lets you …. n XP to go." on a glass card. The screen adds a header "Not open yet" and, when given a back action, a second text "Back" button above the card (`:43`).
- **Motion / feedback.** Bar width animation only. `LevelGuard` swaps the lock for the content with no transition when the level is reached.
- **States.** Only locked. `LevelLockRow` (`:62-82`) is not used anywhere.
- **Why it reads as a page.** A disabled-feature notice.
- **Signature moment.** A padlocked door with the XP bar as the key being cut; at the level it snaps open and the door swings into the feature.
- **Performance.** None.
- **Effort.** S.

### 24. CoachTourHost and CoachTourLayer
`Features/Home/CoachTourHost.swift:6`, `:16` · overlay

- **Reach / do.** Mounted over the whole game shell (`RootView.swift:59`). Decides which guide mark or tour mark to draw. The player does nothing here directly.
- **Look.** No look of its own; draws sections 25 and 26.
- **Motion / feedback.** A 0.3 s settle before a guide note, 0.6 s (1.2 s for app tours) before a tour mark, then a 5 s idle before the pointer (`:137-150`, `GuideMarks.swift:106-111`). Step completion has no haptic, sound or visual. Finishing or skipping the tutorial has none either (`Core/FirstRunTutorial.swift:31-35`).
- **States.** Hidden while any popup is up, a day is running, on supplier pages, or when the anchor is off screen (`:27-38`, `:59-63`). If no company is live the tutorial ends itself (`:130-131`).
- **Why it reads as an app.** Tooltips over the interface, with a step counter and Skip. No one is teaching.
- **Signature moment.** A mentor: the player's accountant, with a face from the face sheet, speaks each step in a speech bubble and marks the control with a pen stroke, then signs off with a handshake and a first reward when the last step is done.
- **Performance.** A full-screen `GeometryReader` overlay that observes the whole store and re-resolves anchors on every publish for the life of the session, including long after every tour is seen. The anchor preference is collected from the entire view tree.
- **Effort.** M.

### 25. GuideMarkView, GuidePointer, GuideHint
`Design/GuideMarks.swift:5`, `:55`, `:87` · overlay

- **Reach / do.** The tutorial's six steps. Read the note, do the thing, or Skip.
- **Look.** A grey rounded card with a headline, "n of 6" and a "Skip" text button, placed at the top or bottom, whichever is away from the control. After 5 s: a 3 pt accent rounded rectangle around the control and an SF Symbol `hand.point.up.fill` or `hand.point.down.fill` in ink colour.
- **Motion / feedback.** The note has no entrance or exit animation. The pointer loops: scale 1 to 1.06, opacity 1 to 0.55, hand offset 22 to 30 pt, 0.7 s ease, forever (`:79`). `Haptics.tap` on Skip (`:37`).
- **States.** Still under Reduce Motion or Low Power (`:60`). No dim, so nothing stops the player wandering off; the note then re-targets a broader anchor (`CoachMarks.swift:160-200`).
- **Why it reads as an app.** A tooltip and an emoji-style hand.
- **Signature moment.** See section 24: the pen stroke that circles the control, drawn by hand, replaces the rectangle and the hand glyph.
- **Performance.** One repeating animation; stopped off screen.
- **Effort.** M (with section 24).

### 26. CoachMarks
`Design/CoachMarks.swift:60` · overlay

- **Reach / do.** First visit to Group, Startups, Phone, the Store tab, a company, Bank, Market and Atlas (`:202-228`). Next, Done or Skip.
- **Look.** 62% black over the screen with a rounded hole, a 2 pt accent ring round the hole, and a grey card with the text, "n of N", Skip and a compact primary button.
- **Motion / feedback.** Fade in and out (`:81`, `:84`). The host always passes a single mark with `step: 0` (`CoachTourHost.swift:119`), so `.animation(value: step)` at `:85` never fires and the hole jumps from one control to the next. `Haptics.tap` on Skip and Next (`:116`, `:120`).
- **States.** Marks whose anchor is not on screen are skipped and the count adjusts. App tours show a paragraph of help text against the header (`:230-234`).
- **Why it reads as an app.** A product-tour library pattern.
- **Signature moment.** The spotlight is a desk lamp: it swings from one control to the next and the callout is the mentor's note pinned beside it.
- **Performance.** A full-screen even-odd path fill; fine.
- **Effort.** S.

### 27. InboxView
`Features/Inbox/InboxView.swift:9` · screen

- **Reach / do.** Home's Inbox button, the Phone tab's Inbox app, "Answer first" on the day pill, links from popups. Read messages, answer decisions inline or in a detail popup, search, pin, filter by company, mark all read.
- **Look.** The shared header "Inbox / n waiting for you" with a round options button. Then a system `List` (`:143`): a hero block (a 40 pt serif count, "decisions need you", an expiry note), a search field, an optional tutorial hint, payroll alert rows, section captions and mail rows, and a "Show 40 more of N" button.
- **Motion / feedback.** Row count changes animate at 0.22 s (`:171`) with opacity transitions (`:160`). Scroll-to-message is animated (`:105`). `Haptics.option` on a paid tax bill, `Haptics.warning` on a failed one (`:86`, `:89`), `Haptics.tap` on pin (`:215`). Answering goes through the shared confirm and "Done" popups. No sound.
- **States.** Empty: inbox glyph and "Nothing here yet." or "No message matches …" (`:309-314`). Filter active: "Only {company}" with "Show all". Tutorial: "New here? Open the messages marked Read next." Nothing waiting: "Nothing needs you / n unread".
- **Why it reads as a page.** It is a mail client: a list, swipe actions with SF Symbols `pin` and `envelope.open` (`:184`, `:189`), a system pull-down menu (`:274`), a search box. The header and the hero say the same thing twice and can disagree, because the header counts every owner decision (`:33`, `:125`) and the hero counts only what the list shows plus payroll alerts (`:232-233`).
- **Signature moment.** The in-tray on the desk: new mail drops onto the pile with a paper sound when a day ends, each decision carries a wax-seal colour for its urgency, and an answered letter is stamped and slides off into the out-tray.
- **Performance.** Per body pass: the whole inbox is filtered (with `decisionChannel` per message), sectioned, and filtered again for the hero; payroll alerts are recomputed; the options menu builds a `Set` of company ids over the whole inbox and sorts it (`:276`). Search lowercases four strings per message per keystroke (`:42`). `limit` starts at 40 and grows by 40.
- **Unfinished.** Pinning is stored and toggles the swipe label, but `InboxMailRow.pinned` is never read (`InboxMailRow.swift:47`) and sections ignore it, so a pinned message looks and sorts the same. "Mark all read" calls `store.show(…, tone: "n")` (`:289`), which outside a confirmed action does nothing (`Core/GameStore.swift:666-673`), so there is no confirmation.
- **Effort.** L.

### 28. InboxMailRow and InboxAvatar
`Features/Inbox/InboxMailRow.swift:42`, `:126` · component

- **Reach / do.** A row in the Inbox. Tap to open; answer with inline buttons when the message has one to three options.
- **Look.** A 36 pt circle (category glyph on a 22% tint, or a face thumb when the sender is a known person), a two-line title prefixed with the company name when the player has several, a two-line consequence, optional accent captions ("Read next", "Handled by …", "Read the report"), and at the right either an expiry text ("2w left", "This week") or a 7 pt unread dot. Inline answers sit under the text.
- **Motion / feedback.** `Haptics.tap` on open (`:71`). Read and unread differ by weight and colour with no animation.
- **States.** Open, unread, read, guided (a 3 pt accent bar at the left, `:108-111`), handled by a manager, has a report.
- **Why it reads as a page.** A mail-list cell.
- **Signature moment.** An envelope: sealed while unread, its flap lifts as the row is opened, and the expiry is an hourglass that visibly runs lower each week.
- **Performance.** Per row per pass: `inboxCategoryGlyph` lowercases title plus body and runs about 30 substring tests (`:23-31`); the title filters all live companies (`:58`); `messageDocument` and `answeredOutcome` are looked up; `FaceSheet.image` is resolved in the avatar body (`:134`). Only visible rows pay, but every store publish repeats it.
- **Effort.** M.

### 29. MessageCard (message detail)
`Features/Inbox/InboxView.swift:317` · sheet

- **Reach / do.** Tap a row. Read the full message, follow one link, answer.
- **Look.** A medium popup titled "Message": a 40 pt avatar, the sender and age, the title, the body, the recorded outcome, an "Open {company}" outline button, an expiry line with a clock glyph, and the answer buttons. Messages with a document open `DocumentView` instead (`:219-221`).
- **Motion / feedback.** Popup entrance and appear haptic from the popup system; tone is warning for open messages (`:256-259`). `Haptics.tap` on answers.
- **States.** Open with options, open without options ("Dealt with in the company."), answered, missing (closes itself, `:227`).
- **Why it reads as a page.** A dialog showing an email.
- **Signature moment.** A letter on the sender's letterhead with a signature and seal; the answers are rubber stamps, and the chosen one is brought down on the page with a thud.
- **Dead code.** `MessageCard` is only ever built with `full: true` (`:223`). The compact read row (`:367-380`), the chat-bubble variant (`:385-393`) and `bubble(open:)` (`:424-445`) are unreachable.
- **Performance.** None of note.
- **Effort.** M.

### 30. PaywallView, PaywallHost, PostM7Paywall
`Features/Paywall/PaywallView.swift:4`, `:48`, `:60` · sheet

- **Reach / do.** Any locked extra (`ent.paywall = …`), the Insights lock, and once automatically after the first profitable month (`:60-87`). "Open the Store" or, when offered, "Try Pro for a day: watch an ad".
- **Look.** A detail popup titled "Ledger Pro": an optional lead line, the feature title, one paragraph ("This extra is part of Ledger Pro and Ledger Plus. It adds comfort and looks, never game progress. Every plan and price is in the Store."), a capsule button, a text link.
- **Motion / feedback.** Popup entrance in the prestige tone. `Haptics.tap` on Open the Store (`:20`); none on the ad link (`:33`).
- **States.** Closes itself if Pro becomes active (`:28`). No price, no plan, no list of what Pro includes, no restore.
- **Why it reads as a page.** A text notice that sends the player elsewhere. The automatic one interrupts the game's first real win, the first profitable month, with a sales paragraph.
- **Signature moment.** A black and gold membership card that tilts with the phone and catches the light, the player's own name engraved on it, the perks listed on its back when it turns over.
- **Performance.** None.
- **Effort.** M.

### 31. ProMark
`Features/Paywall/ProMark.swift:4` · component

- **Reach / do.** A small label beside locked extras (save slots, cloud backup).
- **Look.** An 11 pt lock glyph and "Ledger Pro" in accent caption text.
- **Motion / feedback.** None.
- **States.** Hidden when unlocked.
- **Why it reads as a page.** A text badge.
- **Signature moment.** A foil stamp: one slow gold glint crosses it the first time it comes on screen.
- **Performance.** None. `:25-26` is an empty `extension View {}`.
- **Effort.** S.

### 32. DoubleGrantLink
`Features/Paywall/AdOffers.swift:4` · component

- **Reach / do.** In the weekly report (`Features/Reports/WeekReportShell.swift:103`). Watch an ad to double the week's grant.
- **Look.** A text link "Watch an ad: double this week's grant, +{amount}", replaced after the ad by a green caption "Paid {amount} into your account."
- **Motion / feedback.** `Haptics.tap` (`:12`). No animation when the money is paid.
- **States.** Disabled while an ad shows. Nothing is shown if the ad fails or pays nothing.
- **Why it reads as a page.** A hyperlink in a report.
- **Signature moment.** The grant cheque: a second identical cheque slides out from behind the first and both are paid into the account figure.
- **Performance.** None.
- **Effort.** S.

### 33. SettingsView
`Features/Phone/SettingsView.swift:5` · screen

- **Reach / do.** The Settings app on the Phone tab (`PhoneAppScreen.swift:104`) and, embedded, the gear on the start screen (`StartView.swift:49`). Account, feel, alerts, tutorial replay, saves, plan, leave.
- **Look.** Caps-label groups over cards of hairline rows: Account, Profile, Feel, Alerts, Help, Saves, Ledger Pro, Game, Delete account. Rows are a glyph, title, caption, value or switch, chevron.
- **Motion / feedback.** The switch slides in 0.12 s with `Haptics.tap` (`Design/LedgerSlider.swift:157-170`). `Haptics.tap` on the hidden admin long-press (`:154`). No other motion. Turning haptics on gives no thump, because the tap fires before the setting changes; turning sounds on plays nothing.
- **States.** No game loaded: Help and Saves are hidden. Signed out: the leave row reads "Back to the start menu".
- **Why it reads as a page.** It is the iOS Settings layout rebuilt by hand. Fine for a settings screen, but it shares nothing with the game: no office, no desk, no sense that this is a place in the player's company.
- **Signature moment.** Each control proves itself: the haptics switch thumps as it lands, the sound switch plays the day-close cue, the reminders switch rings a small desk bell.
- **Performance.** A plain `ScrollView` and `VStack`; short.
- **Broken or unfinished.**
  - Opened from the start screen, the "Profile" group renders its caps label over an empty card, because its only row needs a loaded game (`:44-52`).
  - `askStep` and `askLabel` (`:14`, `:36`, `:179-182`) have no control anywhere in the view: the "ask before spending" setting cannot be changed.
  - Every `store.saved(…)` call (`:36-39`, `:76`) is a no-op outside a confirmed action (`Core/GameStore.swift:664-673`): changing a setting confirms nothing.
  - The Alerts footer is developer wording: "Push alerts arrive only on builds signed for notifications." (`:63`).
  - Both rows in Feel use the phone glyph (`:56`, `:58`).
- **Effort.** M.

### 34. AccountSettingsGroup and DeleteAccountGroup
`Features/Online/AccountSettingsGroup.swift:4`, `:102` · component

- **Reach / do.** Top and bottom of Settings. Sign in, go online, export data, delete the account.
- **Look.** An "Account" card: a status row (Offline, Connecting, Go online), the sign-in buttons, notice and problem captions, a footer about a one-time gold reward. Linked: "Signed in with {provider}", "Export my data", then "Share my data file". A separate red "Delete account" row with a long footer.
- **Motion / feedback.** `Haptics.tap` on Go online (`:43`); `Haptics.warning` when the deletion preview fails (`:129`). No animation.
- **States.** `working` and `checking` only disable the row; no spinner or progress text (`:96`, `:113`). A failed deletion preview shows nothing except the haptic. The gold reward is promised in body text; the reward itself is the separate `LinkRewardBanner`.
- **Why it reads as a page.** Account settings.
- **Signature moment.** Linking the account pays out: the promised gold pours from the Account card into the gold counter.
- **Performance.** None.
- **Effort.** S.

### 35. SignInButtons
`Features/Online/SignInButtons.swift:5` · component

- **Reach / do.** Inside the Account card. Continue with Apple or Google.
- **Look.** The system white Apple button clipped to the game's 12 pt radius, and a secondary outline "Continue with Google" with no logo.
- **Motion / feedback.** `Haptics.tap` on Google (`:29`); the Apple button is system. No animation.
- **States.** Nothing is drawn until the options have loaded, then the buttons pop in (`:42-45`). Linking in progress: buttons disabled, no indicator. Unavailable: one caption line (`:36-39`). Cancelled Apple sign-in: silent. Failure: a red caption set on the session.
- **Why it reads as a page.** Standard sign-in buttons.
- **Signature moment.** None needed beyond the payout in section 34; this is a place to be correct and quiet.
- **Performance.** None.
- **Effort.** S.

### 36. AccountChoiceHost
`Features/Online/SignInButtons.swift:68` · popup

- **Reach / do.** When a sign-in already belongs to another account. Choose which account and which game to keep.
- **Look.** A system `confirmationDialog` action sheet (`:79`) with a long title and message and plain buttons.
- **Motion / feedback.** System sheet. None from the game.
- **States.** Confirm sign-in; choose game (load the account's, keep this phone's, or switch).
- **Why it reads as an app.** It is the only system action sheet in the slice, and it carries one of the highest-stakes choices in the game (which save survives) as a paragraph of text.
- **Signature moment.** Two ledgers side by side, this phone's and the account's, each open at its company name, week and worth; the player picks one up and the other is put on the shelf.
- **Performance.** None.
- **Effort.** S.

### 37. SaveSlotsView
`Features/Phone/SaveSlotsView.swift:5` · screen

- **Reach / do.** Settings, Saves, Save slots (a system `NavigationLink` push, `SettingsView.swift:100-104`) and the Store shelf. Switch, rename or delete careers; start a new one; back up to iCloud.
- **Look.** "n of N slots used" with a Pro mark; one card per slot with a title ("This career" or the slot id), a one-line detail and three tiny text buttons (Continue, Rename, Delete); a "New career" card; a "Cloud backup" card.
- **Motion / feedback.** No haptic and no animation anywhere in the file. Rename swaps the buttons for a text field in place with no transition. Switching career loads on the main thread with no loading state (`Core/GameStore.swift:370-378`).
- **States.** Unreadable slot: "Unreadable", Continue disabled. Slots full: a warning notice. Backup failure: a warning notice. Backup success: `store.show("Backed up.", tone: "good")` (`:146`) is a no-op here, so only the date caption changes. `cloudLine`'s "Needs iCloud set-up" branch (`:120`) is unreachable because the card is only shown when iCloud is ready (`:30`).
- **Why it reads as a page.** A list of records with Edit and Delete links: an admin table.
- **Inconsistency.** The detail line prints `week \(s.week)` (`:48`); the start screen prints `week + 1` for the same save (`StartView.swift:21`, `:137`). The two disagree by one.
- **Signature moment.** A shelf of ledgers: each career is a book with the company name on its spine and the week and worth on a label; choosing one pulls it off the shelf and opens it into Home.
- **Performance.** `reload()` reads every slot summary from disk on appear and after each action (few slots).
- **Effort.** M.

### 38. RatingRequest
`Core/RatingRequest.swift:5` · popup

- **Reach / do.** Called after the daily summary or a notice closes, in a calm moment, at most once per app version (`Core/GameStore.swift:572-587`).
- **Look.** The system rating dialog (`SKStoreReviewController`).
- **Motion / feedback.** System.
- **States.** Returns false with no window; then nothing happens.
- **Why it reads as an app.** It is the system prompt; that is correct. What matters is the moment it follows.
- **Signature moment.** Ask straight after a win the player just felt (the first profitable week's celebration), not after closing an ordinary day.
- **Performance.** None.
- **Effort.** S.

### 39. FirstRunTutorial (store extension)
`Core/FirstRunTutorial.swift:4` · no surface

- Logic only: hears navigation for the two screen-opening steps, finishes, replays. Listed because it is where a tutorial-finished beat would be fired, and today `tutorialFinish` and `noteTutorialDone` only set a flag (`:31-43`).

---

## Cross-cutting

**1. No arrival, no departure.** The root switch (`Features/Root/RootView.swift:17-25`), the start-to-setup swap (`StartView.swift:39-45`), the setup steps (`NewPlayerSetup.swift:52-58`), the avatar overlay (`:65`) and the level guard (`LevelLock.swift:58`) all change content with no transition. Navigation pushes are stock slides: the zoom transition from a company row or app icon exists but is gated on a `UserDefaults` key that nothing sets (`Features/Root/CompanyRouteDestinations.swift:75-77`).

**2. One motion vocabulary, and it is small.** The slice's 14 animation sites: `HomeInsights.swift:30`; `NextDayDock.swift:24`, `:71`; `InboxView.swift:105`, `:160`, `:171`; `AppLaunchSplash.swift:17`, `:35`, `:62`; `CoachMarks.swift:81`, `:84`, `:85`; `GuideMarks.swift:79`, `:82`. Shared pieces they lean on: five curves in `Design/Motion.swift:5-10`, `PressableStyle` (opacity 0.6 on press), the button body (scale 0.97 spring), popup entrances, `RollingMoney`, `LiveSparkline`. Two shared modifiers are empty: `goldPulse` (`Design/MotionFinance.swift:27-30`) and `elevation` (`Design/Theme.swift:263`).

**3. One haptic for everything.** Haptic sites in the slice: `Start/AvatarSetupStep.swift:41`; `Start/StartView.swift:57`, `:92`, `:95`, `:99`, `:156`; `Start/NewPlayerSetup.swift:127`, `:132`, `:139`, `:205`, `:226`, `:262`, `:272`; `Home/HomeWorldStrip.swift:38`, `:66`, `:81`, `:83`, `:85`, `:87`, `:89`; `Home/LevelLock.swift:43`; `Home/HomePassCard.swift:21`, `:37`; `Home/HomeInsights.swift:38`; `Home/NextDayDock.swift:30`, `:52`; `Home/HomeView.swift:136`; `Inbox/InboxView.swift:86`, `:89`, `:215`; `Inbox/InboxMailRow.swift:71`; `Paywall/PaywallView.swift:20`; `Paywall/AdOffers.swift:12`; `Phone/SettingsView.swift:154`; `Online/TermsView.swift:73`; `Online/AccountSettingsGroup.swift:43`, `:129`; `Online/SignInButtons.swift:29`; `Design/CoachMarks.swift:116`, `:120`; `Design/GuideMarks.swift:37`. All but five are `Haptics.tap` (a soft impact at 0.6). Nothing uses Core Haptics, so there are no textured or timed patterns. `SaveSlotsView` has none.

**4. No sound design.** Seven stock system sound IDs (`Design/SoundCues.swift:9-15`), off by default (`:23`), no call site in this slice, no audio asset in the bundle, no music or ambience.

**5. Confirmations that never show.** `store.show(text, tone: "n" | "good")` only records a line when a confirmed action is being captured (`Core/GameStore.swift:666-673`, `:731-740`). Called directly it does nothing. Affected here: every setting change (`SettingsView.swift:36-39`, `:76`), "Backed up." (`SaveSlotsView.swift:146`), "Marked n messages as read" (`InboxView.swift:289`).

**6. Main-thread work with no feedback.** New game (`GameStore.swift:402-413`), Continue (`:304-309`), switch career (`:370-378`) and the suggested company name (`NewPlayerSetup.swift:245`) all decode the full resource set synchronously at a tap. `StartView.swift:18` decodes the country book on every construction. These are the hitches a player feels exactly where the game should feel most deliberate.

**7. Network tied to the core loop.** Each Home appearance makes a login-claim request (`HomeView.swift:45-48` with `Core/ProfileStreak.swift:33-37`) and a store load (`HomeProfileControls.swift:54`); each game day and each Home appearance makes a `news_feed` request and an auction refresh (`HomeWorldStrip.swift:62`, `:108-114`). `TabPager` rebuilds a tab on every switch (`Design/TabPager.swift:16-24`), so "appearance" means every return to Home.

**8. Whole-store observation.** Every surface here takes `@EnvironmentObject GameStore`. Any publish re-evaluates Home's column, the dock, the inbox list and the coach layer. The expensive reads are partly memoised (`GameStore.swift:115-127`); the ones that are not are named in sections 15, 16, 21, 27 and 28.

**9. Sibling screens disagree.**
- Three palettes in the first minute: passport for Terms and the link-reward banner, game for everything else.
- Three header treatments: none (Start, Home), inline `AppHeader` (setup, avatar), `appScreen` with a frosted bar (Inbox, Settings, save slots).
- Four hand-built versions of the same row: `homeRow` (`HomeView.swift:280`), `plainRow` (`SettingsView.swift:217`), `OnlineLine` (`Features/Online/OnlineKit.swift:77`), `LedgerRow` (`Design/SystemKit.swift:13`).
- Three progress bars: `ProgressLine` (`Design/SystemKit.swift:203`, animated), `HomePassBar` (`HomePassCard.swift:61`, not animated), the insight bar (`HomeInsights.swift:108`).
- Wording: week vs week + 1 (section 37); "tier" vs "Reach level" (`HomePassCard.swift:16`, `:20`); "Step n of 5" vs "of 4"; "How you play" vs "How you sell"; header count vs hero count in the Inbox.
- The username is asked for on Terms without a server check and again on the avatar step with one.

**10. System chrome showing through a custom interface.** SF Symbols: `play.fill` (`NextDayDock.swift:57`), `hand.point.*` (`GuideMarks.swift:69`), `plus` (`HomeProfileControls.swift:44`), `pin`, `pin.slash`, `envelope.open` (`InboxView.swift:184`, `:189`). System controls: `List` with swipe actions and a pull-down `Menu` (Inbox), `confirmationDialog` (account choice), page-dot `TabView` (start pictures), `NavigationLink` push (save slots), `ProgressView` (root loading, `LoadingState`), the keyboard "Done" toolbar, the Apple sign-in button, the rating dialog.

**11. Art that exists and is not used here.** `Assets.xcassets/Art` has Trades, Avatars, Backdrops, Rewards and more; `Resources` has two face sheets. The trade picker, the trade detail, the start screen's save summary, Home's company area and the decision popup show none of it or a thumbnail at most.

**12. Dead, unfinished or misleading in this slice.**
- `AppLaunchSplash` is named for something it does not do; there is no launch splash.
- Inbox pinning has no visible effect (`InboxMailRow.swift:47`).
- `MessageCard`'s compact and bubble variants are unreachable (`InboxView.swift:367-393`, `:424-445`).
- `LevelLockRow` is unused (`LevelLock.swift:62`); `HomeNextUnlock` is not on Home.
- `SettingsView.askStep` has no control; the Profile group is empty on the start screen.
- `store.homeEvents` and `homeCliffhanger` are written and never shown (`GameStore.swift:143`, `:205-209`, `:552`); `DayChip` keeps three unread fields.
- `CoachStop.happened` has an anchor and no mark (`HomeView.swift:172`); `FirstRunFlags.tour` is written and never read; `FirstRunFlags.customTabTip` is unused (`CoachMarks.swift:5-6`).
- `ProMark.swift:25-26` is an empty extension.
- `UITabBarAppearance` and `UITableViewCell.appearance()` in `LedgerApp.swift:22-31`, `:40` look unused by the current interface.
- The return recap on cold launch depends on a race it normally loses (section 1).
- `NextDayDock` sets two animations on one value (`:24`, `:71`) and has no disabled styling.

**13. Monetisation placement in the first minutes.** On the first Home, before the tutorial's first note: a "Get the pass" button (`HomePassCard.swift:36-44`), a Store button beside Next day (`NextDayDock.swift:28-43`), a gold chip with a plus (`HomeProfileControls.swift:35-60`), a locked "Insights" link on the net-worth figure (`HomeView.swift:141-145`) and an ad bubble (`CompaniesView.swift:39-43`). The first profitable month triggers a paywall popup (`PaywallView.swift:60-87`). This is a product decision for the plan, noted here because it shapes whether Home reads as a game or a storefront.
