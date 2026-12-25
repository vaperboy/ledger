import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import GameCore
import Businesses
import Simulation

struct CoachTourHost: ViewModifier {
    @Environment(\.mbPopupHost) private var popupHost
    @State private var band: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .padding(.top, band)
            .background { if band > 0 { CoachBandGround() } }
            .overlayPreferenceValue(CoachAnchorKey.self) { (anchors: [CoachStop: Anchor<CGRect>]) in
                if let host = popupHost { CoachTourGate(host: host, anchors: anchors, band: $band) }
            }
            .animation(MBMotion.enter, value: band)
    }
}

private struct CoachBandGround: View {
    @Environment(GameStore.self) private var store

    private var page: Color? {
        let path: [NavRoute] = store.path(for: store.tab)
        guard let last = path.last else { return nil }
        if case .newCompany = last { return MBAppLook.city.ground }
        if let id = last.coloursOf, let e = store.engine, let co = e.state.company(id) {
            return CompanyLook.of(hue: e.companyStyle(companyID: id).theme, tradeID: co.type).ground
        }
        return path.compactMap { (r: NavRoute) -> MBAppLook? in r.look }.last?.ground
    }

    var body: some View {
        ZStack {
            MBGround()
            if let page { page }
        }
        .ignoresSafeArea()
    }
}

private struct CoachTourGate: View {
    @Environment(GameStore.self) var store
    @ObservedObject var host: MBPopupHost
    var anchors: [CoachStop: Anchor<CGRect>]
    @Binding var band: CGFloat

    var body: some View {
        if !TestHooks.shared.coachOff, store.engine == nil || store.tutorialStep != nil || TutorialTours.anyUnseen {
            CoachTourLayer(host: host, anchors: anchors, band: $band)
        }
    }
}

private struct CoachFrame {
    var cue: CoachCue?
    var rect: CGRect?
    var tour: CoachTour? = nil
}

private struct CoachTourLayer: View {
    @Environment(GameStore.self) var store
    @ObservedObject var host: MBPopupHost
    var anchors: [CoachStop: Anchor<CGRect>]
    @Binding var band: CGFloat
    @State private var seen: Set<String> = Set(CoachTours.all.filter { (t: CoachTour) -> Bool in FirstRunFlags.seen(t.key) }.map { (t: CoachTour) -> String in t.id })
    @State private var activeID: String?
    @State private var shown: CoachCue?
    @State private var lastRect: CGRect?
    @State private var lastText: String = ""
    @State private var doneText: String?
    @State private var idle: TimeInterval = 0
    @State private var touches: Int = 0
    @State private var keyboardUp = false
    @State private var putOff = false
    @State private var markIndex: Int = 0
    @State private var introSkipped = FirstRunFlags.seen(FirstRunFlags.skipTutorial)

    private var script: CoachScript {
        CoachScript(names: CoachNames(home: AppTab.company.title, phone: AppTab.phone.title, bank: PhoneApp.bank.title,
                                      insurance: PhoneApp.atlas.title, goals: PhoneApp.goals.title, tax: BankTab.tax.rawValue,
                                      homeTab: AppTab.company.rawValue, phoneTab: AppTab.phone.rawValue,
                                      phoneOpen: store.tabLockReason(.phone) == nil, map: AppTab.build.title, mapTab: AppTab.build.rawValue))
    }

    private var blockers: Set<CoachBlocker> {
        var out: Set<CoachBlocker> = []
        if LaunchState.shared.phase != .done || (store.engine != nil && LaunchState.shared.menuOpen) { out.insert(.menu) }
        if store.isAdvancing || store.isDayTurning || store.dayCover != nil { out.insert(.film) }
        if FoundingCenter.shared.isActive { out.insert(.founding) }
        if store.popupOpen || store.awayReport != nil || store.rewardReveal != nil || store.reminderPromptOpen
            || store.showsGameOverPage { out.insert(.popup) }
        if host.claims > 0 { out.insert(.popup) }
        for entry in host.gathered() { out.insert(entry.priority == .panel ? .sheet : .popup) }
        if keyboardUp { out.insert(.keyboard) }
        if MBInputGate.shared.locked { out.insert(.transition) }
        if !store.events.toasts.isEmpty { out.insert(.toast) }
        return out
    }

    private func sights(_ geo: GeometryProxy, sheet: Bool) -> [CoachStop: CoachSight] {
        let width: CGFloat = geo.size.width
        let full: CGRect = CGRect(x: 0, y: 0, width: width, height: geo.size.height + geo.safeAreaInsets.bottom)
        let bar: CGFloat = anchors[.tabBar].map { (a: Anchor<CGRect>) -> CGFloat in geo[a].minY } ?? geo.size.height
        let page: CGRect = CGRect(x: 0, y: 0, width: width, height: max(0, min(bar, geo.size.height)))
        var out: [CoachStop: CoachSight] = [:]
        for (stop, anchor) in anchors {
            out[stop] = CoachSight.of(geo[anchor], width: width, viewport: sheet || stop.onBar ? full : page, area: stop.isArea)
        }
        return out
    }

    private func frame(_ geo: GeometryProxy, blockers: Set<CoachBlocker>) -> CoachFrame {
        let sheet: Bool = blockers.contains(.sheet)
        let seenNow: [CoachStop: CoachSight] = sights(geo, sheet: sheet)
        let scene: CoachScene = CoachScene(sights: seenNow, blockers: blockers, idle: idle, openTab: atRoot(store.tab) ? store.tab.rawValue : nil)
        let words: CoachRouteWords = script.routeWords
        var tour: CoachTour? = nil
        let cue: CoachCue?
        if store.engine == nil {
            cue = introSkipped ? nil : CoachDirector.cue(marks: script.intro, scene: scene, words: words, guides: false)
        } else if let step = store.tutorialStep {
            cue = CoachDirector.cue(marks: script.marks(step), scene: scene, words: words, done: doneText)
        } else if doneText == nil, let t = pick(seenNow), !sheet {
            tour = t
            cue = CoachDirector.cue(marks: [tourMark(t, seenNow)].compactMap { $0 }, scene: scene, words: words, guides: false)
        } else {
            cue = nil
        }
        return CoachFrame(cue: cue, rect: cue?.stop.flatMap { (s: CoachStop) -> CGRect? in seenNow[s].flatMap { $0.isSeen ? $0.rect : nil } }, tour: tour)
    }

    private func atRoot(_ t: AppTab) -> Bool { store.tab == t && store.path(for: t).isEmpty }

    private func triggerHolds(_ t: CoachTour) -> Bool {
        switch t.trigger {
        case .tab(let tab): return atRoot(tab)
        case .app(let app): return store.showsApp(app)
        case .anywhere: return true
        }
    }

    private func visibleMarks(_ t: CoachTour, _ sights: [CoachStop: CoachSight]) -> [CoachMark] {
        t.marks.filter { (m: CoachMark) -> Bool in
            sights[m.stop]?.isSeen == true || m.fallback.flatMap { (f: CoachStop) -> CoachSight? in sights[f] }?.isSeen == true
        }
    }

    private func pick(_ sights: [CoachStop: CoachSight]) -> CoachTour? {
        let list: [CoachTour] = CoachTours.all.filter { (t: CoachTour) -> Bool in
            (!seen.contains(t.id) || t.id == activeID) && store.levelOpen(t.feature) && triggerHolds(t) && !visibleMarks(t, sights).isEmpty
        }
        return list.first { (x: CoachTour) -> Bool in x.id == activeID } ?? list.first
    }

    private func tourMark(_ t: CoachTour, _ sights: [CoachStop: CoachSight]) -> CoachMark? {
        let marks: [CoachMark] = visibleMarks(t, sights)
        guard !marks.isEmpty else { return nil }
        var mark: CoachMark = marks[min(markIndex, marks.count - 1)]
        mark.ack = markIndex >= marks.count - 1 ? CoachScript.gotIt : "Next"
        return mark
    }

    var body: some View {
        let blocked: Set<CoachBlocker> = blockers
        return GeometryReader { (geo: GeometryProxy) in
            let now: CoachFrame = frame(geo, blockers: blocked)
            let cue: CoachCue? = now.cue
            let settled: Bool = cue != nil && cue?.identity == shown?.identity
            let held: CoachCue? = settled ? cue : (cue == nil ? nil : shown.flatMap { (s: CoachCue) -> CoachCue? in s.stop == nil ? nil : s })
            let heldRect: CGRect? = settled ? now.rect : held?.stop.flatMap { (s: CoachStop) -> CGRect? in
                anchors[s].map { (a: Anchor<CGRect>) -> CGRect in geo[a] }
            }
            let pointed: Bool = held?.kind == .point || held?.kind == .wayOut
            let visible: Bool = held != nil && (!pointed || heldRect != nil)
            let pending: String = cue.map { (c: CoachCue) -> String in
                settled ? c.identity : c.identity + "|\(Int((now.rect?.minX ?? 0).rounded())),\(Int((now.rect?.minY ?? 0).rounded())),\(Int((now.rect?.height ?? 0).rounded()))"
            } ?? ""
            MBSpotlight(hole: held == nil || pointed ? (heldRect ?? lastRect) : nil,
                        visible: visible,
                        advice: held?.text ?? lastText,
                        primary: held.flatMap { (c: CoachCue) -> MBSpotlightStep? in primary(c, tour: now.tour) },
                        skip: held.flatMap { (c: CoachCue) -> MBSpotlightStep? in skip(c, tour: now.tour) },
                        help: held?.help ?? .glow,
                        arrow: held?.kind == .scrollUp ? .up : (held?.kind == .scrollDown ? .down : nil),
                        room: { (h: CGFloat) in band = h })
                .task(id: pending) { await settle(cue, rect: now.rect, tour: now.tour) }
                .onChange(of: heldRect) { _, rect in if let rect { lastRect = rect } }
                .onChange(of: now.tour?.id) { old, id in
                    if let old, old != id, FirstRunFlags.seen(FirstRunFlags.tourFlag(old)) { seen.insert(old) }
                    activeID = id
                    markIndex = 0
                }
        }
        .background { CoachTouchWatch { touches &+= 1 }.accessibilityHidden(true) }
        .task(id: "\(touches)|\(store.tutorialStep?.rawValue ?? "")|\(blocked.subtracting([.sheet]).isEmpty)") { await countIdle() }
        .task(id: doneText) { await clearDone() }
        .onAppear { store.tutorialSettle() }
        .onChange(of: store.engine == nil) { _, _ in store.tutorialSettle() }
        .onChange(of: store.revision) { _, _ in store.tutorialSettle() }
        .onChange(of: store.tutorialStep, initial: true) { old, new in stepChanged(old, new) }
        .onDisappear {
            CoachFocus.shared.guiding = false
            band = 0
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { (_: Notification) in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { (_: Notification) in keyboardUp = false }
    }

    private func primary(_ cue: CoachCue, tour: CoachTour?) -> MBSpotlightStep? {
        guard let title = cue.ack, cue.kind == .point || cue.kind == .stuck else { return nil }
        if let tour {
            return MBSpotlightStep(title: title, action: { advance(tour) })
        }
        guard let step = store.tutorialStep else { return nil }
        return MBSpotlightStep(title: title, action: {
            if title == CoachScript.finish {
                store.tutorialFinish()
            } else {
                putOff = title == CoachScript.later
                store.tutorialPass(step)
            }
        })
    }

    private func skip(_ cue: CoachCue, tour: CoachTour?) -> MBSpotlightStep? {
        if let tour { return tourIsLast ? nil : MBSpotlightStep(title: "Skip", action: { finish(tour) }) }
        if store.engine == nil { return MBSpotlightStep(title: "Skip", action: skipIntro) }
        guard store.tutorialStep != nil else { return nil }
        return MBSpotlightStep(title: "Skip", action: skipTutorial)
    }

    private var tourIsLast: Bool {
        guard let t = CoachTours.all.first(where: { (t: CoachTour) -> Bool in t.id == activeID }) else { return true }
        return markIndex >= t.marks.count - 1
    }

    private func stepChanged(_ old: TutorialStep?, _ new: TutorialStep?) {
        CoachFocus.shared.guiding = new != nil
        idle = 0
        let order: [TutorialStep] = TutorialStep.allCases
        guard let old, let new, let a = order.firstIndex(of: old), let b = order.firstIndex(of: new), b > a else {
            if new == nil || old != new { doneText = nil }
            return
        }
        let finished: TutorialStep = old.isFounding && !new.isFounding ? .signCompany : old
        doneText = script.done(finished, hired: finished == .hire && !putOff)
        putOff = false
    }

    private func settle(_ cue: CoachCue?, rect: CGRect?, tour: CoachTour?) async {
        guard let cue else {
            shown = nil
            return
        }
        guard cue.identity != shown?.identity else { return }
        let wait: TimeInterval = tour.map { $0.delay } ?? CoachTiming.calm
        try? await Task.sleep(for: .seconds(wait))
        guard !Task.isCancelled else { return }
        if let tour, shown == nil {
            guard CoachPacing.allows else {
                finish(tour)
                return
            }
            CoachPacing.record()
            FirstRunFlags.mark(tour.key)
        }
        lastRect = rect ?? lastRect
        lastText = cue.text
        shown = cue
        announce(cue)
    }

    private func announce(_ cue: CoachCue) {
        AccessibilityNotification.Announcement(cue.text).post()
        if let stop = cue.stop, UIAccessibility.isVoiceOverRunning { CoachFocus.shared.move(to: stop) }
    }

    private func countIdle() async {
        idle = 0
        var passed: TimeInterval = 0
        for mark in CoachTiming.marks {
            try? await Task.sleep(for: .seconds(mark - passed))
            guard !Task.isCancelled else { return }
            passed = mark
            idle = mark
        }
    }

    private func clearDone() async {
        guard doneText != nil else { return }
        while shown?.kind != .done {
            try? await Task.sleep(for: .seconds(CoachTiming.calm))
            guard !Task.isCancelled else { return }
        }
        try? await Task.sleep(for: .seconds(CoachTiming.done))
        guard !Task.isCancelled else { return }
        doneText = nil
    }

    private func skipTutorial() {
        store.tutorialFinish(quiet: true)
        store.tell("", "Tutorial skipped. Replay it in Settings.", tone: "n")
    }

    private func skipIntro() {
        FirstRunFlags.mark(FirstRunFlags.skipTutorial)
        introSkipped = true
        shown = nil
    }

    private func advance(_ t: CoachTour) {
        if tourIsLast { finish(t) } else { withAnimation(MBMotion.enter) { markIndex += 1 } }
    }

    private func finish(_ t: CoachTour) {
        FirstRunFlags.mark(t.key)
        seen.insert(t.id)
        activeID = nil
        markIndex = 0
    }
}

private final class CoachTouchRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    var onTouch: () -> Void = {}

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        onTouch()
        state = .failed
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

private final class CoachTouchView: UIView {
    let recognizer = CoachTouchRecognizer(target: nil, action: nil)

    override func didMoveToWindow() {
        super.didMoveToWindow()
        recognizer.view?.removeGestureRecognizer(recognizer)
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesEnded = false
        recognizer.delegate = recognizer
        window?.addGestureRecognizer(recognizer)
    }
}

private struct CoachTouchWatch: UIViewRepresentable {
    var onTouch: () -> Void

    func makeUIView(context: Context) -> CoachTouchView {
        let view = CoachTouchView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.recognizer.onTouch = onTouch
        return view
    }

    func updateUIView(_ uiView: CoachTouchView, context: Context) {
        uiView.recognizer.onTouch = onTouch
    }

    static func dismantleUIView(_ uiView: CoachTouchView, coordinator: ()) {
        uiView.recognizer.view?.removeGestureRecognizer(uiView.recognizer)
    }
}
