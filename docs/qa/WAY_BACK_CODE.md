# Ways back: second round (25 Dec)

Read from code only. The app was not compiled and no test under native/App was run (no Mac). Engine LaunchRulesTests were run on Linux.

## The eight items

| Item | Page | Fixed | Test |
|---|---|---|---|
| 1 | Map local pages on tab re-tap (head start, landmarks, garage, renovation, road) | yes | NavSecondRoundTests |
| 2 | Company switcher from Team or Sales | yes | NavSecondRoundTests |
| 3 | VoiceOver escape | yes in code; which handler VoiceOver reaches first is not run | NavSecondRoundTests |
| 4 | Production plan button | yes, all its buttons | NavSecondRoundTests, NavigationMapBackTests |
| 5 | Sign-in gate over the start menu | yes; sign-in stays mandatory to play | LaunchRulesTests, NavSecondRoundTests |
| 6 | Build a home from "All homes" | yes | NavSecondRoundTests |
| 7 | Homes for sale with Marketplace locked | yes; the designs part already worked through openHomesPage | NavSecondRoundTests |
| 8 | See all packs from a building look | yes, also company rename and username change | NavSecondRoundTests |

## Found by searching for the same shapes

| Page | Pattern | Fixed | Why |
|---|---|---|---|
| World > Off the books | header Back stepped, swipe left the room | yes | swipe now takes the same step |
| Company section page > link to a company section | the company under it was replaced, so Back skipped the page | yes | the section now opens above |
| Franchise start form > contract | form closed before the contract was pushed | yes | the contract opens on the form |
| AirStay rental > signed home | pushed while the rental page was still up | yes | waits for the page to close; returning to a signed lease form is not wanted |
| Company > Add a location > contract | the sheet closes before the contract is pushed, so Back lands on locations without the wizard | no | the wizard is in a sheet; holding the contract in it needs a navigation stack in the sheet and a device to judge |
| Company > Add a location wizard | header Back is the sheet's close, steps use their own Back button | no | a sheet has no edge swipe; the step Back is visible |
| Equipment detail > moved to inventory > Marketplace | page closed before the push | no | the thing the page showed is gone |
| Signed paper, supply contract, sale paper | full screen covers have no edge swipe | no | each has a visible Back; a cover has no navigation swipe to hook |
| Brand meeting and seller talk | swipe leaves without the header Back's extra message | no | still exactly one step |
| Any link to a page already behind, other than the above | the path is cut back to it (collapse) | no | deliberate rule with its own tests; it keeps the path from looping |
| Home pages opened locally (flip, listing) pushing a store page | local page and tab path mixed | no | cannot be judged without a device |

## Doubts to check on a Mac
- VoiceOver escape: popping with UINavigationController.popViewController is expected to update the SwiftUI path as the swipe does.
- A route that appears twice in one path (plan opening its building above itself) draws two views with the same id.
- A tab re-tap now closes the Map's local pages on the first tap even when the tab also had path pages.
