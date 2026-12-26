# Mac compile log

`xcodebuild build-for-testing`, scheme Ledger (app, LedgerTests, LedgerUITests), iOS 27 simulator.

| next-build | Green | Errors fixed here |
|---|---|---|
| `40c3968d1` (batch 39) | yes, after the fixes below | 28 distinct |
| `a804abd88` (batch 41, holds batch 40) | **green** at `b5dbcb16b` | 2 in the app (test errors in the first run all followed from these) |
| `5937e8ce3` (batch 42, last join for build 76) | **green** at `7e519a843` | 23 distinct |
| `29a60d91b` (batch 44, holds batch 43) | **green** at `7bf0ed0a2` | 1 in batch 43, 22 in batch 44 |
| `36523c357` (day and night building pages) | **green**, no change needed | 0 |

## Fixes on top of `40c3968d1`

- `BuildingScreen`, `BuildingUseSheets`, `CityUseChangePage`: read `look.hue` and `look.mark`, which `BusinessLook` no longer has; now `look.banner` and no mark, as `BusinessPlacePage` does.
- `FoundCompanyScreen`: `firstChoices`, `choosingStarts`, `onlyFour` were private and are used from `FoundingTradeList`.
- `NavGroupHomeTests`: founding has no `.sign` step any more; the last step is `.ready`, one level back is `.look`.
- `NavCompanyBackTests`: called a helper that is private to another class; reads the file directly.
- `SupplierListModelTests`: `@testable import Simulation` to build `SupplyLine` and `SupplyOutlook`.
- `CityMapMenuTests`: one expression split with types so it type-checks in time.

## CRASH on `28b0cc7e3` (25 Dec 17:17, Mac clock), seen once, reproducing now

- Where: a save made by the current TestFlight build (`main` `b19506a26`: character made, founding not finished), then this build installed over it, launch, Continue.
- What: `EXC_BAD_ACCESS (SIGSEGV)`, `KERN_PROTECTION_FAILURE` in the main thread's stack guard: the stack overflowed.
- Top of stack: `swift_getTypeByMangledName` > `swift_getOpaqueTypeMetadata` > `MBTabBar.homeItem` (`MBTabBar.swift:222`, `216`, `215`, `212`) > `MBTabBar.content` (`:130`) > SwiftUI graph update > `CoachAnchorKey.reduce` (`TutorialTours.swift:18`) lower down.
- Simulator, Debug build. A deep SwiftUI type in a Debug build uses far more stack than a Release one, so whether TestFlight would do the same is not known.

## Fixes on top of `a804abd88`

- `BankAccountView`: `countsUp` moved before `tint` in the next bill row.
- `MBMoment`: `MBMomentRow` no longer claims `Equatable` (`Unlockable` is not; nothing compared the rows).

## Fixes on top of `5937e8ce3`

- `CityAreaCards`: "See homes for sale" opens Market homes; the route `homesForSale` is gone.
- `PhoneHomeSummary`: `moverDetail` was lost in the join; restored.
- `ManagerAuthorityBlock`: `ManagerDesk` marked `ScreenSummary`.
- `ManagerPage`: `AssistantSheet` is now `AssistantPage`, opened as a page as in `CompanyManagement`.
- `MyLookPages`: `WorthCard` is now `HomeBankCard`.
- `CompanyRename`: `skipPrice` is nonisolated. `WardrobeView`: `LookTrial` is on the main actor.
- `PageWidthTests`: `HomeCompaniesSection` no longer has "See all" (REMOVALS.md), so the test stops passing it.

## Fixes on top of `29a60d91b`

- `AirStayApp`: the city centres line used the removed `filterLine`; same condition written out.
- `GroupBoardStates`: "See your level map" opens Goals, Missions (the pop-up is gone, REMOVALS.md).
- `MBTalk`: the saved link "market" opens `.app(.market)`; the route `.market` is gone.
- `MarketItems`: no `places` category any more. `MarketplaceApp`: no deals-only state any more.
- Tests: `ProfileHeader` has no card; routes use `.app(.market)`; `FoundingPaybackTests` uses `newGame`.

## On `36523c357`: old-save starts, memory, price waits

- Old TestFlight save, Release, Continue: 5 of 5 reach Home, no crash report.
- On Home 60 s after Continue (Release, 3 starts): footprint 109, 136, 125 MB; CPU 1.0 to 1.7%.
- "Found a company" from that save, tap to trade cards (includes the test's own tap time): Release 2.2, 1.5, 1.4 s; Debug 6.7, 5.1 s.
- "See all trades" after that, "Working out prices" still showing: Release not seen after the first look (under 1 s); Debug until 12.6 and 12.8 s.
- Over 1 s: the four first trades in Release, by 0.4 to 1.2 s as measured; Debug only for the full list.

## On `36523c357`: what the pictures showed

- "Rent a place" on the map sheet opens AirStay at once. The tour missed it because it did not find the `stay-explore` identifier.
- Styles do not change the house: Victorian, Georgian and Tudor draw the same white house, on the style page and on the building page. The stand-in server refuses the save, so a saved change was not tested. From reading `BuildingPicture.swift`, a house picture follows the local `place.style`, not the style sent to the server.
- The same address is drawn three ways: small white house (building page), tiled roof (Extend, Rebuild), large brick house (My home).
- Unit tests: run stopped on request after 275 passed and 6 failed: `testEveryLevelGatedPhoneAppShowsLockedWithItsLevelInsteadOfHiding`, `testAListingShowsThePremisesAndOnlyTheSearchPillStaysOnTop`, `testAfterAskingAFarDistrictSaysHowManyMatch`, `testStreetNamesComeFromTheAddressesAndOnlyCloserThanTheWholeCity`, `testTheCardUsesTheWordsOfTheSheet`, `testTheServerReturningLaterConnectsByItself`. Run with the server switched off, which can cause some of them.

## CRASH on `c14743864` (brand-new game, founding), seen once, checking

- Where: fresh install, new game, founding, after "3 set up" while leaving the founding map (`testA_FirstLaunch`, Debug, 25 Dec 22:28).
- What: `NSException CALayerInvalidGeometry`: "CALayer bounds contains NaN: [-0 -0; nan nan]". The layer is a `SwiftUI.GradientLayer`, 52 x 30 before the change, corner radius 15, white 0.06 / 0.03 / 0.
- The compile of this batch is green (`88262a745`).
- `501797d1c` and the house style fix: compile green at `6273c0100`; `MacShotFaultTests` and `StartWorldFaultTests`: 16 tests, 0 failures.
- Full stack of the exception below. The only app frame is `main`: it was raised while SwiftUI was drawing, so no app view is named.

```
0 CoreFoundation __exceptionPreprocess
1 libobjc.A.dylib objc_exception_throw
2 CoreFoundation -[NSException initWithCoder:]
3 QuartzCore -[CALayer setBounds:]
4 SwiftUICore ShapeLayerHelper.visitPaint<A>(_:)
5 SwiftUICore _AnyResolvedPaint.visit<A>(_:)
6 SwiftUICore DisplayList.ViewUpdater.Platform.updateShapeView(_:state:size:path:paint:style:contentsChanged:)
7 SwiftUICore DisplayList.ViewUpdater.Platform.updateItemView(_:index:item:state:)
8 SwiftUICore DisplayList.ViewUpdater.ViewCache.update(item:platform:state:tag:in:)
9 SwiftUICore DisplayList.ViewUpdater.updateItemView(container:from:localState:)
10 SwiftUICore DisplayList.ViewUpdater.updateInheritedView(container:from:parentState:)
11 SwiftUICore DisplayList.ViewUpdater.update(container:from:parentState:)
12 SwiftUICore DisplayList.ViewUpdater.updateInheritedView(container:from:parentState:)
13 SwiftUICore DisplayList.ViewUpdater.update(container:from:parentState:)
14 SwiftUICore DisplayList.ViewUpdater.updateInheritedView(container:from:parentState:)
15 SwiftUICore DisplayList.ViewUpdater.update(container:from:parentState:)
16 SwiftUICore DisplayList.ViewUpdater.updateInheritedView(container:from:parentState:)
17 SwiftUICore DisplayList.ViewUpdater.update(container:from:parentState:)
18 SwiftUICore DisplayList.ViewUpdater.updateInheritedView(container:from:parentState:)
19 SwiftUICore DisplayList.ViewUpdater.update(container:from:parentState:)
20 SwiftUICore DisplayList.ViewUpdater.updateInheritedView(container:from:parentState:)
21 SwiftUICore DisplayList.ViewUpdater.update(container:from:parentState:)
22 SwiftUICore DisplayList.ViewUpdater.updateInheritedView(container:from:parentState:)
23 SwiftUICore DisplayList.ViewUpdater.update(container:from:parentState:)
24 SwiftUICore DisplayList.ViewUpdater.render(rootView:from:time:version:maxVersion:environment:)
25 SwiftUICore closure #1 in renderOnMainThread #1 () in ViewGraph.renderDisplayList(_:asynchronously:time:nextTime:targetTimestamp:version:maxVersion:)
26 UIKitCore ?
27 UIKitCore ?
28 UIKitCore ?
29 UIKitCore +[UIView(Animation) performWithoutAnimation:]
30 UIKitCore ?
31 SwiftUICore ViewGraph.renderDisplayList(_:asynchronously:time:nextTime:targetTimestamp:version:maxVersion:)
32 SwiftUICore protocol witness for ViewGraphRenderHost.renderDisplayList(_:asynchronously:time:nextTime:targetTimestamp:version:maxVersion:) in conformance ViewGraph
33 SwiftUICore closure #1 in ViewGraphRootValueUpdater.render(interval:updateDisplayList:targetTimestamp:)
34 SwiftUICore ViewGraphRootValueUpdater.render(interval:updateDisplayList:targetTimestamp:)
35 UIKitCore ?
36 SwiftUI _UIHostingView.layoutSubviews()
37 SwiftUI @objc _UIHostingView.layoutSubviews()
38 UIKitCore ?
39 UIKitCore ?
40 UIKitCore -[UIView(CALayerDelegate) layoutSublayersOfLayer:]
41 QuartzCore -[CALayer layoutSublayers]
42 QuartzCore CA::Layer::perform_update_(CA::Layer*, CALayer*, unsigned int, CA::LayerUpdateReason, CA::Transaction*)
43 QuartzCore CA::Layer::update_if_needed_(CA::Transaction*, CA::LayerUpdateReason)
44 QuartzCore CA::Layer::layout_and_display_if_needed(CA::Transaction*)
45 QuartzCore CA::Context::commit_transaction(CA::Transaction*, double, double*)
46 QuartzCore CA::Transaction::commit()
47 QuartzCore CA::Transaction::flush()
48 QuartzCore CA::Transaction::flush_as_runloop_observer(bool)
49 UIKitCore _UIApplicationFlushCATransaction
50 UIKitCore __setupUpdateSequence_block_invoke_2
51 UIKitCore _UIUpdateSequenceRunNext
52 UIKitCore schedulerStepScheduledMainSectionContinue
53 UpdateCycle UC::DriverCore::continueProcessing()
54 CoreFoundation __CFMachPortPerform
55 CoreFoundation __CFRUNLOOP_IS_CALLING_OUT_TO_A_SOURCE1_PERFORM_FUNCTION__
56 CoreFoundation __CFRunLoopDoSource1
57 CoreFoundation __CFRunLoopRun
58 CoreFoundation _CFRunLoopRunSpecificWithOptions
59 GraphicsServices GSEventRunModal
60 UIKitCore UIApplicationMain
61 SwiftUI closure #1 in KitRendererCommon(_:)
62 SwiftUI runApp<A>(_:)
63 SwiftUI static App.main()
64 Ledger.debug.dylib static LedgerApp.$main() (/<compiler-generated>:None)
65 Ledger.debug.dylib __debug_main_executable_dylib_entry_point (LedgerApp.swift:None)
66 dyld_sim start_sim
67 dyld start
```

## Crash tries, old TestFlight save, Continue

| Build | Debug | Release |
|---|---|---|
| before: batch 39 (`28b0cc7e3`) | 2 crashes in 2 finished tries (1 more never got past the start menu) | 0 of 2 got past the start menu (UI query timed out; no crash report) |
| after: batch 41 (`b5dbcb16b`) | 5 of 5 reach Home, no crash report | 5 of 5 reach Home, no crash report |
| after: batch 42 (`7e519a843`) | 5 of 5 reach Home, no crash report | 5 of 5 reach Home, no crash report |

In the second Release try on batch 39 the app sat on the start screen at 100% CPU with 1.1 GB, the main thread combining `CoachAnchorKey` over and over (`sample`). That was under heavy machine load, so it is a sign, not a count.

## The crash, what is known so far (batch 39, `28b0cc7e3`)

- No loop. The reports hold 95, 96, 100 and 236 frames; only the 236-frame one repeats anything (15 frames, period 3), and that is the ordinary SwiftUI view-list chain. No block of the app's own frames repeats.
- The main thread's stack region (8176K) is completely used. The frames are very large: deep SwiftUI view building.
- Debug with the old save: 2 tries finished, 2 crashed; 1 more try did not get past the start menu (UI query timed out, no report). Release tries are running.
- The old save is kept on the Mac: `/Users/m1/ledger-live/crash-save-b19506a26/Ledger/Saves/current.ledgersave`.

### Full stack of one crash (236 frames)

```
frames 236 longest repeating block: 15 frames, period 3
['0x16aef7ff0 is in 0x1676f4000-0x16aef8000;  bytes after start: 58736624  bytes before end: 15', '      REGION TYPE                    START - END         [ VSIZE] PRT/MAX SHRMOD  REGION DETAIL', '      Malloc Small                167000000-167400000    [ 4096K] rw-/rwx SM=PRV  ', '      GAP OF 0x2f4000 BYTES', '--->  Stack Guard                 1676f4000-16aef8000    [ 56.0M] ---/rwx SM=PRV  ', '      Stack                       16aef8000-16b6f4000    [ 8176K] rw-/rwx SM=COW  ']
0 libswiftCore.dylib getCache(swift::TargetTypeContextDescriptor<swift::InProcess> const&)
1 libswiftCore.dylib _swift_getGenericMetadata(swift::MetadataRequest, void const* const*, swift::TargetTypeContextDescriptor<swift::InProcess> const*)
2 SwiftUICore project #1 <A><A1>(flags:) in closure #1 in BodyAccessor.makeBody(container:inputs:fields:)
3 SwiftUICore closure #1 in BodyAccessor.makeBody(container:inputs:fields:)
4 SwiftUICore BodyAccessor.makeBody(container:inputs:fields:)
5 SwiftUICore static View.makeBody(view:inputs:fields:)
6 SwiftUICore static View.makeViewList(view:inputs:)
7 SwiftUICore static View._makeViewList(view:inputs:)
8 Ledger.debug.dylib protocol witness for static View._makeViewList(view:inputs:) in conformance TabBarShape /<compiler-generated>:None
9 SwiftUICore <deduplicated_symbol>
10 SwiftUICore TypeConformance<>.visitType<A>(visitor:)
11 SwiftUICore static TupleView._makeViewList(view:inputs:)
12 SwiftUICore closure #2 in static _VariadicView.Tree<>._makeView(view:inputs:)
13 SwiftUICore specialized static Layout.makeLayoutView(root:inputs:body:)
14 SwiftUICore protocol witness for static _VariadicView_ViewRoot._makeView(root:inputs:body:) in conformance _ZStackLayout
15 SwiftUICore static _VariadicView.Tree<>._makeView(view:inputs:)
16 SwiftUICore static ZStack._makeView(view:inputs:)
17 SwiftUICore project #1 <A>(_:) in TypedUnaryViewGenerator.makeView(inputs:)
18 SwiftUICore protocol witness for UnaryViewGenerator.makeView(inputs:) in conformance TypedUnaryViewGenerator
19 SwiftUICore closure #1 in UnaryElements.makeElements(from:inputs:body:)
20 SwiftUICore <deduplicated_symbol>
21 SwiftUICore specialized static UnaryLayout<>.makeViewImpl(modifier:inputs:body:)
22 SwiftUICore protocol witness for static ViewModifier._makeView(modifier:inputs:body:) in conformance _FrameLayout
23 SwiftUICore specialized project #1 <A>(_:) in closure #1 in closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
24 SwiftUICore closure #1 in closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
25 SwiftUICore <deduplicated_symbol>
26 SwiftUICore makeSecondaryLayerView<A>(secondaryLayer:alignment:inputs:body:flipOrder:)
27 SwiftUICore static _BackgroundModifier._makeView(modifier:inputs:body:)
28 SwiftUICore specialized project #1 <A>(_:) in closure #1 in closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
29 SwiftUICore closure #1 in closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
30 SwiftUICore <deduplicated_symbol>
31 SwiftUICore specialized static ViewInputsModifier._makeView(modifier:inputs:body:)
32 SwiftUICore protocol witness for static ViewModifier._makeView(modifier:inputs:body:) in conformance CoordinateSpaceNameModifier
33 SwiftUICore specialized project #1 <A>(_:) in closure #1 in closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
34 SwiftUICore closure #1 in closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
35 SwiftUICore <deduplicated_symbol>
36 SwiftUICore static GestureViewModifier.makeView(modifier:inputs:body:)
37 SwiftUICore static GestureViewModifier._makeView(modifier:inputs:body:)
38 SwiftUICore protocol witness for static ViewModifier._makeView(modifier:inputs:body:) in conformance AddGestureModifier<A, B>
39 SwiftUICore specialized project #1 <A>(_:) in closure #1 in closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
40 SwiftUICore closure #1 in closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
41 SwiftUICore <deduplicated_symbol>
42 SwiftUICore static _AppearanceActionModifier._makeView(modifier:inputs:body:)
43 SwiftUICore specialized project #1 <A>(_:) in closure #1 in closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
44 SwiftUICore closure #1 in closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
45 SwiftUICore closure #2 in static Layout.makeStaticView(root:inputs:properties:dynamicProperties:list:)
46 SwiftUICore <deduplicated_symbol>
47 SwiftUICore closure #1 in closure #1 in _ViewList_Elements.makeAllElements(inputs:body:)
48 SwiftUICore <deduplicated_symbol>
49 SwiftUICore closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
50 SwiftUICore partial apply for closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
51 SwiftUICore <deduplicated_symbol>
52 SwiftUICore closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
53 SwiftUICore partial apply for closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
54 SwiftUICore <deduplicated_symbol>
55 SwiftUICore closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
56 SwiftUICore partial apply for closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
57 SwiftUICore <deduplicated_symbol>
58 SwiftUICore closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
59 SwiftUICore partial apply for closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
60 SwiftUICore <deduplicated_symbol>
61 SwiftUICore closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
62 SwiftUICore partial apply for closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
63 SwiftUICore UnaryElements.makeElements(from:inputs:body:)
64 SwiftUICore protocol witness for _ViewList_Elements.makeElements(from:inputs:body:) in conformance ModifiedElements
65 SwiftUICore protocol witness for _ViewList_Elements.makeElements(from:inputs:body:) in conformance ModifiedElements
66 SwiftUICore protocol witness for _ViewList_Elements.makeElements(from:inputs:body:) in conformance ModifiedElements
67 SwiftUICore protocol witness for _ViewList_Elements.makeElements(from:inputs:body:) in conformance ModifiedElements
68 SwiftUICore protocol witness for _ViewList_Elements.makeElements(from:inputs:body:) in conformance ModifiedElements
69 SwiftUICore specialized static Layout.makeStaticView(root:inputs:properties:dynamicProperties:list:)
70 SwiftUICore specialized static Layout.makeLayoutView(root:inputs:body:)
71 SwiftUICore protocol witness for static Layout._makeLayoutView(root:inputs:body:) in conformance GeometryReaderLayout
72 SwiftUICore static _LayoutRoot._makeView(root:inputs:body:)
73 SwiftUICore static _VariadicView.Tree<>._makeView(view:inputs:)
74 SwiftUICore closure #1 in static GeometryReader._makeView(view:inputs:)
75 SwiftUICore static GeometryReader._makeView(view:inputs:)
76 SwiftUICore closure #2 in static ModifiedContent<>._makeView(view:inputs:)
77 SwiftUICore specialized static UnaryLayout<>.makeViewImpl(modifier:inputs:body:)
78 SwiftUICore protocol witness for static ViewModifier._makeView(modifier:inputs:body:) in conformance _FrameLayout
79 SwiftUICore static ModifiedContent<>._makeView(view:inputs:)
80 SwiftUICore closure #2 in static ModifiedContent<>._makeView(view:inputs:)
81 SwiftUICore static ViewModifierContentProvider.providerMakeView(view:inputs:)
82 SwiftUICore static _ViewModifier_Content._makeView(view:inputs:)
83 SwiftUICore closure #2 in static ModifiedContent<>._makeView(view:inputs:)
84 SwiftUICore static ViewModifierContentProvider.providerMakeView(view:inputs:)
85 SwiftUICore static _ViewModifier_Content._makeView(view:inputs:)
86 SwiftUICore closure #2 in static ModifiedContent<>._makeView(view:inputs:)
87 SwiftUI static AccessibilityFocusStoreListModifier._makeView(modifier:inputs:body:)
88 SwiftUICore static ModifiedContent<>._makeView(view:inputs:)
89 SwiftUICore static ViewModifier.makeView(modifier:inputs:body:)
90 SwiftUICore static ViewModifier._makeView(modifier:inputs:body:)
91 SwiftUICore static ModifiedContent<>._makeView(view:inputs:)
92 SwiftUICore closure #2 in static ModifiedContent<>._makeView(view:inputs:)
93 SwiftUICore <deduplicated_symbol>
94 SwiftUICore static StaticIf<>._makeView(modifier:inputs:body:)
95 SwiftUICore protocol witness for static ViewModifier._makeView(modifier:inputs:body:) in conformance <> StaticIf<A, B, C>
96 SwiftUICore static ModifiedContent<>._makeView(view:inputs:)
97 SwiftUICore closure #2 in static ModifiedContent<>._makeView(view:inputs:)
98 SwiftUICore static StyleModifier._makeView(modifier:inputs:body:)
99 SwiftUICore static ModifiedContent<>._makeView(view:inputs:)
100 SwiftUICore static StyleModifierType.makeView<A>(view:modifier:inputs:)
101 SwiftUICore static StyleableView._makeView(view:inputs:)
102 SwiftUICore static StyleableView._makeView(view:inputs:)
103 SwiftUICore closure #2 in static ModifiedContent<>._makeView(view:inputs:)
104 SwiftUICore static ViewModifier<>._makeView(modifier:inputs:body:)
105 SwiftUICore static ModifiedContent<>._makeView(view:inputs:)
106 SwiftUICore static View.makeView(view:inputs:)
107 SwiftUICore static View._makeView(view:inputs:)
108 SwiftUICore closure #1 in makeSecondaryLayerView<A>(secondaryLayer:alignment:inputs:body:flipOrder:)
109 SwiftUICore makeSecondaryLayerView<A>(secondaryLayer:alignment:inputs:body:flipOrder:)
110 SwiftUICore static _OverlayModifier._makeView(modifier:inputs:body:)
111 SwiftUICore specialized project #1 <A>(_:) in closure #1 in closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
112 SwiftUICore closure #1 in closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
113 SwiftUICore closure #2 in DynamicLayoutViewAdaptor.makeItemLayout(item:uniqueId:inputs:containerInfo:containerInputs:)
114 SwiftUICore partial apply for closure #2 in DynamicLayoutViewAdaptor.makeItemLayout(item:uniqueId:inputs:containerInfo:containerInputs:)
115 SwiftUICore <deduplicated_symbol>
116 SwiftUICore closure #1 in closure #1 in _ViewList_Elements.makeAllElements(inputs:body:)
117 SwiftUICore <deduplicated_symbol>
118 SwiftUICore closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
119 SwiftUICore partial apply for closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
120 SwiftUICore <deduplicated_symbol>
121 SwiftUICore closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
122 SwiftUICore partial apply for closure #1 in closure #1 in ModifiedElements.makeElements(from:inputs:body:)
123 SwiftUICore UnaryElements.makeElements(from:inputs:body:)
124 SwiftUICore protocol witness for _ViewList_Elements.makeElements(from:inputs:body:) in conformance ModifiedElements
125 SwiftUICore protocol witness for _ViewList_Elements.makeElements(from:inputs:body:) in conformance ModifiedElements
126 SwiftUICore MergedElements.makeElements(from:inputs:body:)
127 SwiftUICore protocol witness for _ViewList_Elements.makeElements(from:inputs:body:) in conformance MergedElements
128 SwiftUICore specialized DynamicContainerInfo.makeItem(_:uniqueId:container:disableTransitions:)
129 SwiftUICore specialized closure #1 in DynamicContainerInfo.updateItems(disableTransitions:dirtyFlags:hasDepth:)
130 SwiftUICore closure #1 in DynamicLayoutViewAdaptor.foreachItem(items:_:)
131 SwiftUICore _ViewList_Node.applySublists(from:style:transform:to:)
132 SwiftUICore partial apply for closure #1 in _ViewList_Node.applySublists(from:style:transform:to:)
133 SwiftUICore BaseViewList.applyNodes(from:style:list:transform:to:)
134 SwiftUICore _ViewList_Node.applySublists(from:style:transform:to:)
135 SwiftUICore partial apply for closure #1 in _ViewList_Node.applySublists(from:style:transform:to:)
136 SwiftUICore protocol witness for ViewList.applyNodes(from:style:list:transform:to:) in conformance _ViewList_Group
137 SwiftUICore ViewList.applySublists(from:list:to:)
138 SwiftUICore specialized DynamicContainerInfo.updateItems(disableTransitions:dirtyFlags:hasDepth:)
139 SwiftUICore specialized DynamicContainerInfo.updateValue()
140 SwiftUICore specialized implicit closure #1 in closure #1 in closure #1 in Attribute.init<A>(_:)
141 AttributeGraph AG::Graph::UpdateStack::update()
142 AttributeGraph AG::Graph::update_attribute(AG::data::ptr<AG::Node>, unsigned int)
143 AttributeGraph AG::Graph::input_value_ref_slow(AG::data::ptr<AG::Node>, AG::AttributeID, unsigned int, unsigned int, AGSwiftMetadata const*, unsigned char&, long)
144 AttributeGraph AGGraphGetValue
145 SwiftUICore specialized DynamicLayoutComputer.updateValue()
146 SwiftUICore specialized implicit closure #1 in closure #1 in closure #1 in Attribute.init<A>(_:)
147 AttributeGraph AG::Graph::UpdateStack::update()
148 AttributeGraph AG::Graph::update_attribute(AG::data::ptr<AG::Node>, unsigned int)
149 AttributeGraph AG::Graph::input_value_ref_slow(AG::data::ptr<AG::Node>, AG::AttributeID, unsigned int, unsigned int, AGSwiftMetadata const*, unsigned char&, long)
150 AttributeGraph AGGraphGetInputValue
151 SwiftUICore LayoutProxy.layoutPriority.getter
152 SwiftUICore _ZStackLayout.sizeThatFits(proposal:subviews:cache:)
153 SwiftUICore closure #1 in ViewLayoutEngine.sizeThatFits(_:)
154 SwiftUICore ViewLayoutEngine.sizeThatFits(_:)
155 SwiftUICore LayoutEngineBox.sizeThatFits(_:)
156 SwiftUICore LayoutProxy.dimensions(in:)
157 SwiftUICore _FrameLayout.placement(of:in:)
158 SwiftUICore UnaryLayoutEngine.childPlacement(at:)
159 SwiftUICore UnaryLayoutEngine.explicitAlignment(_:at:)
160 SwiftUICore LayoutEngineBox.explicitAlignment(_:at:)
161 SwiftUICore ViewDimensions.subscript.getter
162 SwiftUICore StackLayout.UnmanagedImplementation.resize(_:proposal:proxy:)
163 SwiftUICore StackLayout.UnmanagedImplementation.sizeChildrenGenerallyWithConcreteMajorProposal(in:minorProposalForChild:)
164 SwiftUICore specialized StackLayout.UnmanagedImplementation.placeChildren1(in:minorProposalForChild:)
165 SwiftUICore StackLayout.UnmanagedImplementation.placeChildren(in:)
166 SwiftUICore <deduplicated_symbol>
167 SwiftUICore closure #1 in ViewLayoutEngine.sizeThatFits(_:)
168 SwiftUICore ViewLayoutEngine.sizeThatFits(_:)
169 SwiftUICore LayoutEngineBox.sizeThatFits(_:)
170 SwiftUICore LayoutProxy.dimensions(in:)
171 SwiftUICore UnaryLayoutEngine.explicitAlignment(_:at:)
172 SwiftUICore LayoutEngineBox.explicitAlignment(_:at:)
173 SwiftUICore ViewDimensions.subscript.getter
174 SwiftUICore closure #4 in _ZStackLayout.sizeThatFits(proposal:subviews:cache:)
175 SwiftUICore specialized Sequence.reduce<A>(_:_:)
176 SwiftUICore _ZStackLayout.sizeThatFits(proposal:subviews:cache:)
177 SwiftUICore closure #1 in ViewLayoutEngine.sizeThatFits(_:)
178 SwiftUICore ViewLayoutEngine.sizeThatFits(_:)
179 SwiftUICore LayoutEngineBox.sizeThatFits(_:)
180 SwiftUICore LayoutProxy.dimensions(in:)
181 SwiftUICore _FrameLayout.placement(of:in:)
182 SwiftUICore UnaryLayoutEngine.childPlacement(at:)
183 SwiftUICore LayoutEngineBox.childPlacement(at:)
184 SwiftUICore specialized UnaryChildGeometry.value.getter
185 SwiftUICore specialized implicit closure #1 in closure #1 in closure #1 in Attribute.init<A>(_:)
186 AttributeGraph AG::Graph::UpdateStack::update()
187 AttributeGraph AG::Graph::update_attribute(AG::data::ptr<AG::Node>, unsigned int)
188 AttributeGraph AG::Graph::input_value_ref_slow(AG::data::ptr<AG::Node>, AG::AttributeID, unsigned int, unsigned int, AGSwiftMetadata const*, unsigned char&, long)
189 AttributeGraph AGGraphGetValue
190 SwiftUICore DynamicPreferenceCombiner.value.getter
191 SwiftUICore implicit closure #1 in closure #1 in closure #1 in Attribute.init<A>(_:)
192 AttributeGraph AG::Graph::UpdateStack::update()
193 AttributeGraph AG::Graph::update_attribute(AG::data::ptr<AG::Node>, unsigned int)
194 AttributeGraph AG::Graph::input_value_ref_slow(AG::data::ptr<AG::Node>, AG::AttributeID, unsigned int, unsigned int, AGSwiftMetadata const*, unsigned char&, long)
195 AttributeGraph AGGraphGetValue
196 SwiftUICore closure #1 in PairPreferenceCombiner.value.getter
197 Ledger.debug.dylib thunk for @callee_guaranteed () -> (@out [CoachStop : Anchor<CGRect>]) /<compiler-generated>:None
198 Ledger.debug.dylib static CoachAnchorKey.reduce(value:nextValue:) TutorialTours.swift:18
199 Ledger.debug.dylib protocol witness for static PreferenceKey.reduce(value:nextValue:) in conformance CoachAnchorKey /<compiler-generated>:None
200 SwiftUICore PairPreferenceCombiner.value.getter
201 SwiftUICore implicit closure #1 in closure #1 in closure #1 in Attribute.init<A>(_:)
202 AttributeGraph AG::Graph::UpdateStack::update()
203 AttributeGraph AG::Graph::update_attribute(AG::data::ptr<AG::Node>, unsigned int)
204 AttributeGraph AG::Graph::input_value_ref_slow(AG::data::ptr<AG::Node>, AG::AttributeID, unsigned int, unsigned int, AGSwiftMetadata const*, unsigned char&, long)
205 AttributeGraph AGGraphGetValue
206 SwiftUICore DynamicPreferenceCombiner.value.getter
207 SwiftUICore implicit closure #1 in closure #1 in closure #1 in Attribute.init<A>(_:)
208 AttributeGraph AG::Graph::UpdateStack::update()
209 AttributeGraph AG::Subgraph::update(unsigned int)
210 SwiftUICore GraphHost.flushTransactions()
211 SwiftUICore closure #1 in ViewGraphRootValueUpdater.render(interval:updateDisplayList:targetTimestamp:)
212 SwiftUICore ViewGraphRootValueUpdater.render(interval:updateDisplayList:targetTimestamp:)
213 SwiftUICore ViewGraphHost.displayLinkTimer(timestamp:targetTimestamp:isAsyncThread:)
214 SwiftUICore ViewGraphDisplayLink.displayLinkTimer(_:)
215 SwiftUICore @objc ViewGraphDisplayLink.displayLinkTimer(_:)
216 QuartzCore CA::Display::DisplayLinkItem::dispatch_(CA::SignPost::Interval<(CA::SignPost::CAEventCode)835322056>&)
217 QuartzCore CA::Display::DisplayLink::dispatch_items(unsigned long long, unsigned long long, unsigned long long)
218 QuartzCore CA::Display::DisplayLink::dispatch_deferred_display_links(unsigned int)
219 UIKitCore _UIUpdateSequenceRunNext
220 UIKitCore schedulerStepScheduledMainSectionContinue
221 UpdateCycle UC::DriverCore::continueProcessing()
222 CoreFoundation __CFRUNLOOP_IS_CALLING_OUT_TO_A_SOURCE0_PERFORM_FUNCTION__
223 CoreFoundation __CFRunLoopDoSource0
224 CoreFoundation __CFRunLoopDoSources0
225 CoreFoundation __CFRunLoopRun
226 CoreFoundation _CFRunLoopRunSpecificWithOptions
227 GraphicsServices GSEventRunModal
228 UIKitCore UIApplicationMain
229 SwiftUI closure #1 in KitRendererCommon(_:)
230 SwiftUI runApp<A>(_:)
231 SwiftUI static App.main()
232 Ledger.debug.dylib static LedgerApp.$main() /<compiler-generated>:None
233 Ledger.debug.dylib __debug_main_executable_dylib_entry_point LedgerApp.swift:None
234 dyld_sim start_sim
235 dyld start
```

## Brand-new game on `6273c0100`, three runs
- Each run uses a new simulator. Run 1: finished to the last picture (fresh-phone-grid), no crash report, 27 pictures.
- Each run skipped the same three tutorial pictures: no product row on Sales, no Equipment card on Manage, no Suppliers card on Manage.
- Runs 2 and 3: the same, to the last picture, 27 pictures each, no crash report. So 3 of 3 reach the end.
- Pictures: `claude/mac-shots`, `screens/batch45/firstday`.

## `3c541a4f8` (build 76) merged into `claude/mac-fixes`
- Compile: 0 errors. CoachDirectorTests, MacShotFaultTests and CityNeighbourTests: 39 tests, 0 failures.

## House style: why nothing changed
- The stand-in server had no city_style, so the save could not succeed; the game's message for that case is "Could not reach the server. Check your connection and try again." No message is visible in the earlier picture, taken 3 s after the tap, and whether that tap reached the button (half behind the bottom bar) was not established.
- The stand-in now keeps the chosen style and returns it on the holder in city_browse. New pictures: `claude/mac-shots`, `screens/night/pro/style`, not yet looked at.

## Tutorial walk on `3c541a4f8`: Map step not reached yet
- Price rows had lost their own identifiers (the list's "offered-items" replaced them), so the walker could not tap one. Fixed on this branch; the walk then passed the price step.
- The walk next stopped at the Level 2 page after the first day: its Continue button read as not hittable. Not established whether a finger is blocked too. The night job retries with a tap by position.

## Overnight job
- Results: `claude/mac-shots`, `docs/qa/OVERNIGHT.md`. It runs as a tracked task of the Mac session and stops after 2 hours at most, because auto mode blocked a detached start.

## Map step: confirmed
- The whole tutorial walk passed on `3c541a4f8` with the fixes on this branch. After "Tap Map at the bottom." the hint read "Here you rent or buy places in town.", then "Now you know where to find places."
- The walk did not need the tap by position, so the earlier stop at the Level 2 page did not happen again. Its cause is not known.
- Pictures: `claude/mac-shots`, `screens/night/tutorial`. The overnight job stopped at the 2 hour limit; see `docs/qa/OVERNIGHT.md`.
