# How the screens of Magnate flow into each other

`index.html` plays the ten moves. This file gives the rules with their numbers, how to build each move in SwiftUI (iOS 18+), and where it goes in the app. File names are under `native/App/Ledger`, read from the `read-nb` copy of the code. The Swift below has not been compiled.

## The rules

1. **One family of timing.** The app already owns it: `Design/Motion/MBMotion.swift`. The page uses the same numbers.

| Use | Curve | 90% there after | At rest after | In the app |
|---|---|---|---|---|
| Open, push, rise | spring, response 0.40, damping 0.94 | 0.23 s | 0.44 s | `MBMotion.enter` |
| Fold away, Back | spring, response 0.32, damping 1.00 | 0.20 s | 0.43 s | `MBMotion.exit` |
| Small change: the lit tab, the date | spring, response 0.26, damping 0.90 | 0.14 s | 0.24 s | `MBMotion.pill` |
| Press down / let go | 0.09 s ease-out / spring 0.30, 1.00 | | | `MBMotion.pressDown`, `.release` |
| Words swap in place | 0.15 s ease-in-out | | | `MBMotion.fade` |
| Lines and pictures appear | 0.25 s ease-out | | | `MBMotion.reveal` |
| Stamp or prize lands (the only bounce) | spring, response 0.45, damping 0.65 | 0.18 s | 0.70 s | `MBMotion.reward` |
| Net worth counts | 0.70 s ease-out, last digit first, 0.03 s apart | | | `MBRollingFigure(duration: 0.7)` |

2. **One thing leads the eye.** The leader starts at 0. Followers are tied to its progress, not to a clock: old words are gone by 35 to 60% of the way, new words come in between 30 and 95%.
3. **What was tapped is what moves.** Press to 0.97 (icons 0.90 to 0.94), then the move starts about 0.1 s after the touch.
4. **The page behind steps back:** scale 0.94, opacity 0.40, same curve.
5. **Header, back button and bottom bar stay.** Their words swap in 0.15 s; the bar's colours change in 0.30 s.
6. **Back is the same move reversed** on the fold-away curve, and ends on exactly the same pixels. In the page this was measured for moves 1 to 6: first and last frame are identical.
7. **Nothing flashes, jumps or redraws.** A page never shows empty: placeholders have the final sizes.
8. **Reduce Motion:** every move is a 0.20 s cross-fade in the page; the app's own value is `MBMotion.fade`, 0.15 s. No travel, no zoom, no counting.
9. **Each app keeps its colours and type.** Only the motion is shared.

## What the app has today

- **Reuse:** all curves (`MBMotion`), Reduce Motion (`Design/ReduceMotionSource.swift`, `@Environment(\.mbMotion)`), press (`MBPressEffect`), stagger (`mbStagger`, 0.035 s, at most 4 steps), stamp (`mbSealLand`), rolling figures (`MBRollingFigure`), placeholders (`MBSkeletonCard` in `Design/Components/MBStates.swift`).
- **The bottom bar is already outside the pages.** `PhoneShell` in `Features/Root/RootView.swift` puts `TabDock` in a safe-area inset over `MBTabHost`, so no page transition can move it. It also repaints itself for each page (`travel.paint`).
- **Every page goes through one door.** `GameStore.push(_:)` appends a `NavRoute` to the tab's stack, and `companyRouteDestinations()` in `Features/Root/CompanyRouteDestinations.swift` draws it. `NavRoute.key` is a stable name for each page, so it can be the transition's ID.
- **Missing:** no `navigationTransition` and no `matchedTransitionSource` anywhere. Every push is the system's plain slide. This is the main reason the screens do not feel connected.
- **The header is inside each page** (`mbScreen` in `Design/Components/MBScreen.swift`), so it travels with the page. See "The limit of the system zoom".

## The one change that covers moves 2, 3, 5 and 10

Put one namespace next to the one destination, and mark the things that open pages. New file: `Design/Navigation/ZoomSource.swift`.

```swift
extension EnvironmentValues {
    @Entry var mbZoomSpace: Namespace.ID? = nil
}

private struct MBZoomSource: ViewModifier {
    let id: String
    let radius: CGFloat
    @Environment(\.mbZoomSpace) private var space

    func body(content: Content) -> some View {
        if let space {
            content.matchedTransitionSource(id: id, in: space) { source in
                source.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            }
        } else {
            content
        }
    }
}

struct MBZoomPage: ViewModifier {
    let id: String
    let space: Namespace.ID
    let zooms: Bool

    func body(content: Content) -> some View {
        if zooms { content.navigationTransition(.zoom(sourceID: id, in: space)) } else { content }
    }
}

extension View {
    func mbZoomSource(_ route: NavRoute, radius: CGFloat) -> some View {
        modifier(MBZoomSource(id: route.key, radius: radius))
    }
}
```

In `RouteDestinations`:

```swift
@Namespace private var space
@Environment(\.mbMotion) private var motion

content
    .environment(\.mbZoomSpace, space)
    .navigationDestination(for: NavRoute.self) { route in
        CompanyRouteDestination(route: route)
            .environment(\.mbZoomSpace, space)
            .modifier(MBZoomPage(id: route.key, space: space, zooms: route.zooms && !motion.reduceMotion))
    }
```

`NavRoute.zooms` is a new property in `Design/Navigation/NavigationHomes.swift`: true for routes opened from a card, tile, row or icon. Pages opened from a notification or a link have no source on screen, so they keep the plain slide.

### The limit of the system zoom

- iOS owns its curve and its dimming. It will feel close to `MBMotion.enter`, but the numbers cannot be set.
- The whole page grows as one picture. The title does not travel on its own, and the header and back button grow with the page. The bottom bar does stay.
- It adds swipe-down to close. Test it with the app's own edge swipe (`Design/Navigation/SwipeBack.swift`, `SwipeBackSteps`) and with the 0.25 s touch lock in `GameStore.setStack`.

Suggested order: ship the system zoom first, look at it on a phone, and only then decide whether a hand-made stage (title and picture travelling, header lifted out of the page) is worth it for move 2.

## The ten moves

### 1. Switching tabs
- **Numbers:** old content slides 34 pt away from the pressed tab and fades out by 50% of the way; new content comes in from 34 pt on the other side, fading in from 38 to 90%. Curve: open. The lit button glides on the small curve. A backdrop shared by two tabs does not change.
- **Today:** `MBTabHost` + `TabTravel` slide whole pages by a full screen width, like a camera, and also follow the finger. Good for a drag, heavy for a tap.
- **Build:** in `TabPageMotion` (`Design/Components/MBTabHost.swift`) keep the full-width slide while `travel.dragging`; for a tap use an offset of 34 pt plus opacity. Skip the rounded, shrunken page (`MBTabStage`) for a tap. The bar needs no work.

### 2. A company card opens its page
- **Numbers:** card rectangle to full screen, corner 20 to 0, open curve. The picture strip grows into the page header, the logo goes from 40 to its page size, the name moves sideways on the small curve so it clears the logo. The page body rides on the card's top edge and fades in from 30 to 80%.
- **Build:** `.mbZoomSource(.company(summary.id), radius: MB.Radius.stage)` on `HomeCompanyTile` (`Features/Home/HomeCards.swift`); target `CompanyDetailView`. Use the same backdrop picture in the tile and the page header (`CompanyBackdrop`, `CompanyHeaderGround`), otherwise the picture changes on the way.
- **Later, for the travelling name:** measure the tile as `foundingArrival` does (`Features/Founding/FoundingCenter.swift`) and draw the flight in an overlay like `MBRewardFlightHost`.

### 3. Into a page, then into its detail
- **Numbers:** tile to page, then row to page, both on the open curve. The tapped name becomes the title. The new page's content is readable from 6 to 50% of the way. The portrait grows from the row's circle.
- **Build:** the zoom source goes on `CompanyTileFace` in `Features/Company/CompanyManageTiles.swift`. The worker page does not use `NavRoute`: it is a `navigationDestination(item:)` in `Features/Staff/CompanyTeam.swift`, so give it its own ID, `"worker.\(w.id)"`, on the row (`CompanyStaffRoster.swift`) and on `WorkerProfilePage`.
- **Check:** sections that switch in place (`GameStore.switchesInPlace`) must stay in place and not zoom.

### 4. The map, a card, the place
- **Numbers:** tapped house lifts 10 pt and grows to 1.10, outline in 0.18 s, card rises 0.06 s later on the open curve. "See the place": the card's rectangle becomes the page, the small house in the card grows into the big one, the city header fades between 20 and 80%.
- **Today:** the map keeps its own `selection` in `CityMapView`, the card is `CityPlacePanel`, the page is `CityPlaceScreen` (`.cityPlace`). The map view stays alive under the page, so Back can end where it was, as long as nothing raises `aim.serial` on return (`CityMapView.swift`, lines 137 to 165 and 348).
- **Build:** put the zoom source on the panel, ID `NavRoute.cityPlace(...).key`. The panel itself: `.transition(.move(edge: .bottom))` with `MBMotion.enter` in and `MBMotion.exit` out. The lift belongs in `CityMapSurface` (UIKit): move the chosen building into its own layer and animate its transform with `UIView.animate(springDuration: 0.40, bounce: 0.06)`.
- **Test to write first:** same scroll offset and zoom before the push and after Back.

### 5. An app opens out of its icon
- **Numbers:** icon rectangle to full screen, corner 15 to 0. The icon picture is gone by 42%, the app is in from 20 to 70%. The bar takes the app's colours in 0.30 s. Back ends in the icon.
- **Build:** `.mbZoomSource(.app(app), radius: ...)` on `PhoneIconLabel` in `Features/Phone/PhoneHome.swift`, target `PhoneAppScreen`. The source must be the icon only, not the label under it. The bar already repaints itself for the app that is open.

### 6. From the shelf to the stage
- **Numbers:** picture to centre stage on the open curve. Shelf rows fall 120 pt and fade by 60%, the bottom row first, 0.03 s apart. Light rays start at 0.24 s, grow from 0.7 to 1 and fade in over 0.40 s. Text blocks follow from 0.22 s, 0.06 s apart. Back: light and text go first, then the picture flies home.
- **Today:** the shelf (`Features/Store/StoreLookShelf.swift`) sets `tryOn`, and `cosmeticTryOn` (`Features/Cosmetics/CosmeticTryOn.swift`) shows the preview over the store.
- **Build:** both are in one screen, so use `matchedGeometryEffect(id: reward.id, in: shelf)` on the picture in the shelf and on the stage, with the shelf's rows offset by the same state. This only works if the preview is drawn as an overlay in `StoreApp`, not as a sheet. Do not leave both copies visible: set the shelf's copy to opacity 0 while the stage is open.

### 7. Next day
- **Numbers:** press, date turns (9 pt up, small curve), and 0.42 s later the report grows out of the round button: 60 pt circle to full screen on the open curve, headline first and riding on the top edge, while the button itself widens into Continue (350 x 54). Lines follow from 0.42 s, 0.10 s apart. Continue folds it back into the button on the fold-away curve. Only then the net worth counts.
- **Today:** `DayReportHost` (`Features/Reports/DayReportScreen.swift`) fades in and out with `MBMotion.reveal`. Between the tap and the report, `NextDayCover` shows a season film with the date. **A decision for the owner:** the film and this move do the same job. Either the film goes, or it plays inside the growing shape.
- **Build:** a custom transition. The button's frame comes from `onGeometryChange` in the tab bar, as `barTop` already does.

```swift
struct MBRiseShape: Shape {
    var from: CGRect
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let p = progress
        let box = CGRect(x: from.minX + (rect.minX - from.minX) * p,
                         y: from.minY + (rect.minY - from.minY) * p,
                         width: from.width + (rect.width - from.width) * p,
                         height: from.height + (rect.height - from.height) * p)
        return Path(roundedRect: box, cornerRadius: 30 * max(0, 1 - p), style: .continuous)
    }
}

struct MBRiseTransition: Transition {
    let from: CGRect
    func body(content: Content, phase: TransitionPhase) -> some View {
        content.clipShape(MBRiseShape(from: from, progress: phase.isIdentity ? 1 : 0))
    }
}
```

Use `.transition(MBRiseTransition(from: orb))`, inserted with `MBMotion.enter` and removed with `MBMotion.exit`; `.opacity` under Reduce Motion. The frame must be in the overlay's own coordinates, and the shape must be allowed to reach under the safe areas. In `finish(_:)`, wait for the fold before `store.finishDayReport`, so the count on Home (`home-networth`, `Design/Look/WorthCard.swift`) starts after it.

### 8. A big choice gets a whole page
- **Numbers:** the page grows out of the button that was pressed; the question rides on its top edge, facts come 0.42 s later, the answer buttons at 0.62 s. The answer folds the page into its row (open curve, because the eye must follow it), the person's face travels with it, and a stamp lands: 1.7 to 1.0 on the stamp curve.
- **Today:** decisions are popup cards (`Features/Decisions/DecisionPopup.swift`, through `mbPopup`). `MBDecisionCard` already folds into one line when answered, and `mbSealLand` is the stamp (from 1.3, with specks).
- **Build:** draw the page in the same overlay as the day report, with `MBRiseTransition`. For the fold, measure the row on Home with `onGeometryChange` and change `from` to that rectangle just before closing. If the row is scrolled off screen, scroll it in first or use a plain fade.

### 9. Founding a company, step by step
- **Numbers:** content moves a full width on the open curve; the old step fades between 30 and 95%. The progress line grows on the same curve. Title, step number and button words swap in 0.15 s. The signature takes 0.75 s, then the stamp.
- **Today:** very close. In `Features/Founding/FoundCompanyScreen.swift` the header (`mbScreen`) and `bottomBar` are already outside the part that changes. The step itself only fades with a 12 pt nudge, always in the same direction.
- **Build:** replace that transition with `.push(from: forward ? .trailing : .leading)`, and set `forward` in `go(_:)` and `back()`. Add the progress line under the header, `width * step / 5`. Put `.contentTransition(.opacity)` on the header and button words. Signature: `MBSignaturePad`; stamp: `mbSealLand`.

### 10. A page that is still loading
- **Numbers:** the page opens at once (move 5) with placeholders. They breathe once a second between 1 and 0.55. Real blocks fade in over 0.28 s, 0.07 s apart, top to bottom, with no change of height.
- **Today:** `MBSkeletonCard` has five fixed heights that seldom match the real card, so the page can jump. It uses a moving shine (1.6 s) instead of a breath.
- **Build:** for each page, draw the real view with sample data and `.redacted(reason: .placeholder)`, then swap the data in place with `.animation(MBMotion.reveal, value: isReady)`. The heights are then the same by construction. Reserve picture heights with a fixed frame. First users: `Features/AirStay/AirStayApp.swift`, the market and the friends list.

## Order of work

1. `ZoomSource.swift` and `RouteDestinations`: moves 5, 2, 3 (largest gain for the least code).
2. Founding steps: move 9 (a few lines).
3. `MBRiseTransition`: move 7, then 8.
4. Map card and place: move 4.
5. Tap travel in `MBTabHost`: move 1.
6. Store stage: move 6. Placeholders: move 10, page by page.
