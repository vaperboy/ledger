# Overnight run

Started 2026-12-25 23:44  on the Mac. Version: claude/mac-fixes 6db7e6e54 (3c541a4f8, the stand-in style fix, the price row identifier fix).
Local only: stand-in server, my picture tests, a walker fallback that taps Continue by position.

Steps: 1 house style; 2 tutorial Map step and page areas company, managed, store, pass, mylook, rest, map, money, apps, phonebank, world, daily, home, identity; 3 films; 4 app unit tests; 5 UI tours; 6 page areas on iPhone SE (3rd generation), then with the largest text.
This runs as a tracked background task of the Mac session and stops after 2 hours at most: auto mode blocked a detached start.
Films and result bundles stay on the Mac in ~/ledger-live/night-1798238679.

- build for testing: passed, 1 min
- pro style: passed 1, failed 0, skipped 0, 4 min, 14 pictures
- tutorial Map step: passed 1, failed 0, skipped 0, 7 min; Map hint seen: yes; last hint: Tap Hire to find a helper.
- pro company: passed 1, failed 0, skipped 0, 6 min, 27 pictures; not reached: SKIPPED C10-company-licences: no manage-licences row for this trade; SKIPPED C18-company-partners: no partners card on the overview of this company
- pro managed: passed 1, failed 0, skipped 0, 6 min, 20 pictures; not reached: SKIPPED C48-managed-worker: no worker row in the roster; SKIPPED C44-managed-manager-talk: no manager-answer row on the manager page; SKIPPED C49-managed-hire: no team-hire-workers button; SKIPPED C50-managed-hire-applicant: no applicant after the agency
- pro store: passed 1, failed 0, skipped 0, 6 min, 13 pictures; not reached: SKIPPED G05-store-shelf-boxes: no way to boxes; SKIPPED G12-store-look-page: no Looks door; SKIPPED G13-store-plan-options: no Plans door
- pro pass: passed 1, failed 0, skipped 0, 4 min, 10 pictures; not reached: SKIPPED G21-loot-box-not-enough-gold: not shown: gold was enough, or no box could be tried; SKIPPED G17-loot-box: no box in stock and no paid boxes offered here; SKIPPED G19-loot-box-opening: no box was opened; SKIPPED G16-season-claimed: no reward ready to claim in this game; SKIPPED G20-loot-box-opened: no box was opened; SKIPPED G18-loot-box-confirm: the box page did not open
- pro mylook: passed 0, failed 1, skipped 0, 1 min, 5 pictures
- pro rest: passed 1, failed 0, skipped 0, 2 min, 4 pictures; not reached: SKIPPED R61-my-home: no My home row
- pro map: passed 2, failed 0, skipped 0, 7 min, 17 pictures; not reached: SKIPPED R06-build-rent-place: the places to rent did not open; SKIPPED R14-build-design: the design page did not open; SKIPPED R08-build-land-plot: the plot for sale did not open; SKIPPED R15-build-who-builds: the builder choice did not open; SKIPPED R16-build-site: the site did not open
- pro money: passed 1, failed 0, skipped 0, 2 min, 14 pictures
- pro apps: passed 1, failed 0, skipped 0, 1 min, 5 pictures
- pro phonebank: passed 2, failed 0, skipped 0, 4 min, 16 pictures; not reached: SKIPPED M10-fund-manager: no fund manager card
- pro world: passed 1, failed 0, skipped 0, 2 min, 10 pictures; not reached: SKIPPED I06-world-donate: the World app did not open; SKIPPED I07-world-record: the World app did not open; SKIPPED I04-world-election: the World app did not open; SKIPPED I05-world-president: the World app did not open
- pro daily: passed 1, failed 0, skipped 0, 2 min, 10 pictures
- pro home: passed 2, failed 0, skipped 0, 3 min, 19 pictures; not reached: SKIPPED B13-group-company-management: no group-tab-Management
- pro identity: passed 1, failed 0, skipped 0, 5 min, 14 pictures
- film FilmTests.testF01_DayTurn: passed
- film FilmTests.testF02_WeekClose: passed
- film FilmTests.testF04_TabSwitch: passed
- film FilmTests.testF26_SheetInOut: failed
- film FilmTests.testF28_TabKeepsPlace: passed
- film FilmTests.testAtlasMatchesTheMockupWithOneHeaderLineAndNoTabs: failed
- film FilmTests.testEveryTabPairSlidesWithoutAJump: passed
- film FilmTests.testF00_Warm: passed
- film FilmTests.testF03_Trophy: passed
- film FilmTests.testF05_TrophyReduced: passed
- film FilmTests.testF06_GallerySlowSealLand: failed
- film FilmTests.testF07_OpenWorldElection: passed
- film FilmTests.testF100_ThirtyDays: failed, no strip
- film FilmTests.testF101_AllMoments: passed
- film FilmTests.testF102_ReducedMoments: passed
- film FilmTests.testF103_ReducedDayTurn: passed
- film FilmTests.testF104_StatesFirstTime: failed
- film FilmTests.testF10_Segmented: failed
- film FilmTests.testF110_LiveRow: passed
- film FilmTests.testF111_BidPending: passed
- film FilmTests.testF112_BidRefused: passed
- film FilmTests.testF113_FriendLive: passed
- film FilmTests.testF114_ChatSend: passed
- film FilmTests.testF115_VoteLive: passed
- film FilmTests.testF116_LeaseSheet: passed
- film FilmTests.testF117_OfflineMark: passed
- film FilmTests.testF118_LinkReduced: passed
- film FilmTests.testF119_StaleStamp: passed
- film FilmTests.testF11_PrimaryPress: failed
- film FilmTests.testF120_FirstLaunchCold: passed
- film FilmTests.testF121_OpenWithSave: passed
- film FilmTests.testF122_WhatsNew: passed
- film FilmTests.testF12_ChartDraw: failed
- film FilmTests.testF130_StartMenu: passed
- film FilmTests.testF131_StartMenuNotAfterBackground: passed
- film FilmTests.testF13_Hold: failed
- film FilmTests.testF20_ReduceMotionFade: failed
- film FilmTests.testF21_PressTiers: failed
- film FilmTests.testF22_HoldToConfirm: failed
- film FilmTests.testF23_RollingFigure: passed
- film FilmTests.testF24_GameOverCount: passed
- film FilmTests.testF25_QueueHidden: passed
- film FilmTests.testF27_ConfirmSpend: failed
- film FilmTests.testF29_GrowCompany: passed
- film FilmTests.testF30_GrowApp: passed
- film FilmTests.testF31_GrowReduced: passed
- film FilmTests.testF32_Breathe: passed
- film FilmTests.testF33_DecisionPopupClose: passed
- film FilmTests.testF60_LaunchLine: passed
- film FilmTests.testF61_ContinueVeil: passed
- film FilmTests.testF62_FoundingMoment: passed
- film FilmTests.testF63_FoundingMomentReduced: passed
- film FilmTests.testF64_LaunchReduced: passed
- film FilmTests.testF65_FounderSign: passed
- film FilmTests.testF66_FoundLater: passed
- film FilmTests.testF67_Spotlight: failed
- film FilmTests.testF68_SpotlightReduced: passed
- film FilmTests.testF7CA01_Routes: passed
- film FilmTests.testF7CF01_JointVenture: passed
- film FilmTests.testF7CF02_GroupEditor: failed
