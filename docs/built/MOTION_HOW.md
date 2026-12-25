# How movement works (the shared layer)

Most builders write nothing. A page pushed with `store.push(route)` grows out of the button that was just pressed, if that button uses a shared style (`MBPressStyle`, `MBRowButtonStyle`, `MBScalePressStyle`, `MBTouchPressStyle`, `MBPrimaryButtonStyle` and the other `MB…ButtonStyle`s), and shrinks back into it.

Pages you push yourself that use `mbScreen` grow by themselves too. Five lines for everything else (a page without `mbScreen`, or a source without a shared button style):

```swift
SomeRow().buttonStyle(MBPressStyle())                        // shared style: the source, nothing to add
.navigationDestination(item: $worker) { w in Page(w).mbOpened() }   // your own destination: one modifier
Picture().onTapGesture { worker = w }.mbOpens("worker.\(w.id)", radius: MB.Radius.card)  // no button style
.navigationDestination(item: $worker) { w in Page(w).mbOpened(from: "worker.\(w.id)") }  // its page
.mbOpened()                                                  // also works on fullScreenCover content
```

- `mbOpens(name)` goes on the thing that is tapped (the icon only, not its label); `mbOpened(from: name)` goes on the page.
- A page nobody pressed for (notification, link) opens with the plain slide.
- Pages of a step flow (`NavRoute.isFlowStep`, new company) never grow.
- A grown page closes with Back or the swipe from the left edge. Swipe-down and pinch are switched off.
- Do not call `navigationTransition` or `matchedTransitionSource` yourself; design-guard rejects it.
- Reduce Motion: routes are not animated and the tab's content fades.

Fixed ways, already in place, do not add your own:

| What | How it opens and closes |
|---|---|
| Sheet (`mbSheet`) | rises from the bottom, falls back |
| Full page popup (`detent: .page`) | in from the right, out to the right |
| Box or decision card | rises a little and fades |
| Day report | grows out of the Next day button, folds back into it |
| Tabs, tapped | new page fades in 34 pt from the side it lies on; dragged, the pages follow the finger |

Numbers: `MBCountUp`, `MBMoney(countsUp:)` and `MBRollingFigure` count only when the value changes while shown. `MBRollingFigure(start: .zero)` still counts from nothing on every appearance; keep it for one-time moments only.

## A page drawn over the screen (choice page, offer page)

`.transition(.mbRise(from: pressedButtonFrame))` grows it out of the button (frame in `.global`; `.zero` grows from the bottom middle) and fades it on close. Never fold an answer into a Home row: Home has no decision row. A page presented with `navigationDestination` or `fullScreenCover` only needs `.mbOpened()`. Back on page 2 of 2 goes to 1 of 2; Back on 1 of 2 is Decide later.

## Founding steps

Four steps, not five: the progress line is `width * step / 4`, with the bottom bar hidden as `coversTabBar` does today.
