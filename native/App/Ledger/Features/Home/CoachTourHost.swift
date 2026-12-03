import SwiftUI
import GameCore
import Businesses
import Simulation

struct CoachTourHost: ViewModifier {
    @Environment(\.mbPopupHost) private var popupHost

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(CoachAnchorKey.self) { (anchors: [CoachStop: Anchor<CGRect>]) in
            if let host = popupHost { CoachTourGate(host: host, anchors: anchors) }
        }
    }
}

private struct CoachTourGate: View {
    @Environment(GameStore.self) var store
    @ObservedObject var host: MBPopupHost
    var anchors: [CoachStop: Anchor<CGRect>]

    var body: some View {
        if !TestHooks.shared.coachOff, store.tutorialStep != nil || TutorialTours.anyUnseen {
            CoachTourLayer(host: host, anchors: anchors)
        }
    }
}

private struct CoachTourLayer: View {
    @Environment(GameStore.self) var store
    @ObservedObject var host: MBPopupHost
    var anchors: [CoachStop: Anchor<CGRect>]
    @State private var seen: Set<String> = Set(CoachTours.all.filter { (t: CoachTour) -> Bool in FirstRunFlags.seen(t.key) }.map { (t: CoachTour) -> String in t.id })
    @State private var activeID: String?
    @State private var readyKey: String = ""
    @State private var idleKey: String = ""
    @State private var markIndex: Int = 0

    private var blocked: Bool {
        host.hasVisible || store.popupOpen || store.workerPopup != nil || store.isAdvancing || FoundingCenter.shared.isActive
    }

    private var onSupplierPage: Bool {
        guard let r = store.path(for: store.tab).last else { return false }
        switch r {
        case .supplier, .supplierOwner: return true
        default: return false
        }
    }

    private func atRoot(_ t: AppTab) -> Bool { store.tab == t && store.path(for: t).isEmpty }

    private var companyOnTop: Bool { store.path(for: store.tab).last?.companyID != nil }

    private func triggerHolds(_ t: CoachTour) -> Bool {
        switch t.trigger {
        case .tab(let tab):
            return atRoot(tab)
        case .unlock(let id, let tab):
            guard atRoot(tab), let e = store.engine else { return false }
            return Unlocks.unlockedFeatures(e.state).contains(id)
        case .route(let r):
            switch r {
            case .company: return companyOnTop
            case .app(let a): return store.showsApp(a)
            }
        }
    }

    private func onScreen(_ m: CoachMark, _ geo: GeometryProxy) -> CGRect? {
        guard let a = m.anchor(in: anchors) else { return nil }
        let r: CGRect = geo[a].intersection(CGRect(origin: .zero, size: geo.size))
        return !r.isNull && r.width > 8 && r.height > 8 ? r : nil
    }

    private func shownMarks(_ t: CoachTour, _ geo: GeometryProxy) -> [CoachMark] {
        t.marks.filter { (m: CoachMark) -> Bool in onScreen(m, geo) != nil }
    }

    private func firstMark(_ t: CoachTour, _ geo: GeometryProxy) -> CoachMark? {
        shownMarks(t, geo).first
    }

    private func eligible(_ t: CoachTour, _ geo: GeometryProxy) -> Bool {
        if (seen.contains(t.id) && t.id != activeID) || !triggerHolds(t) { return false }
        return firstMark(t, geo) != nil
    }

    private func pick(_ geo: GeometryProxy) -> CoachTour? {
        let list: [CoachTour] = CoachTours.all.filter { (t: CoachTour) -> Bool in eligible(t, geo) }
        if let a = activeID, let t = list.first(where: { (x: CoachTour) -> Bool in x.id == a }) { return t }
        return list.first
    }

    private func guideMark(_ step: TutorialStep, _ geo: GeometryProxy) -> (mark: CoachMark, hole: CGRect)? {
        for m in CoachTours.tutorial(step) {
            if let r = onScreen(m, geo) { return (m, r.insetBy(dx: -4, dy: -4)) }
        }
        return nil
    }

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            let step: TutorialStep? = store.tutorialStep
            let guide: (mark: CoachMark, hole: CGRect)? = step.flatMap { (s: TutorialStep) -> (mark: CoachMark, hole: CGRect)? in guideMark(s, geo) }
            let tour: CoachTour? = step == nil ? pick(geo) : nil
            let marks: [CoachMark] = tour.map { (t: CoachTour) -> [CoachMark] in shownMarks(t, geo) } ?? []
            let index: Int = min(markIndex, max(0, marks.count - 1))
            let mark: CoachMark? = marks.isEmpty ? nil : marks[index]
            let lastMark: Bool = index >= marks.count - 1
            let guideKey: String = step.flatMap { (s: TutorialStep) -> String? in guide.map { (g: (mark: CoachMark, hole: CGRect)) -> String in "tutorial.\(s.rawValue).\(g.mark.stop)" } } ?? ""
            let key: String = blocked ? "" : (step != nil ? (onSupplierPage ? "" : guideKey) : (tour?.id ?? ""))
            let drawn: Bool = !key.isEmpty && readyKey == key
            ZStack {
                if drawn, step != nil, let g = guide {
                    MBSpotlight(hole: g.hole, advice: g.mark.text, primary: nil, skip: MBSpotlightStep(title: "Skip", action: skipTutorial),
                                idle: idleKey == key, docked: false)
                        .transition(.opacity)
                } else if drawn, let t = tour, let mark, let hole = onScreen(mark, geo) {
                    MBSpotlight(hole: hole, advice: mark.text,
                                primary: MBSpotlightStep(title: lastMark ? "Got it" : "Next", action: { advance(t, last: lastMark) }),
                                skip: lastMark ? nil : MBSpotlightStep(title: "Skip", action: { finish(t) }),
                                idle: false, docked: true)
                        .transition(.opacity)
                }
            }
            .animation(MBMotion.fade, value: drawn)
            .task(id: key) { await settle(key) }
            .onChange(of: tour?.id) { old, id in
                if let old, old != id { seen.insert(old) }
                activeID = id
                markIndex = 0
            }
        }
        .onChange(of: store.tutorialStep) { _, _ in store.noteTutorialRoute() }
        .onAppear {
            let live: Bool = store.engine?.state.companies.contains(where: { (c: Company) -> Bool in c.status.isLive }) ?? false
            if store.tutorialActive && !live { store.tutorialFinish() }
            store.noteTutorialRoute()
        }
    }

    private func settle(_ key: String) async {
        readyKey = ""
        idleKey = ""
        guard !key.isEmpty else { return }
        let guide: Bool = key.hasPrefix("tutorial.")
        let tour: CoachTour? = guide ? nil : CoachTours.all.first(where: { (t: CoachTour) -> Bool in t.id == key })
        let wait: UInt64 = UInt64((tour?.delay ?? 0.3) * 1_000_000_000)
        try? await Task.sleep(nanoseconds: wait)
        guard !Task.isCancelled else { return }
        if let tour {
            guard CoachPacing.allows else {
                finish(tour)
                return
            }
            CoachPacing.record()
            FirstRunFlags.mark(tour.key)
        }
        readyKey = key
        guard guide else { return }
        await MBMotion.sleep(5)
        guard !Task.isCancelled else { return }
        idleKey = key
    }

    private func skipTutorial() {
        store.tutorialFinish(quiet: true)
        store.tell("", "Tutorial skipped. Replay it in Settings.", tone: "n")
    }

    private func advance(_ t: CoachTour, last: Bool) {
        if last { finish(t) } else { withAnimation(MBMotion.enter) { markIndex += 1 } }
    }

    private func finish(_ t: CoachTour) {
        FirstRunFlags.mark(t.key)
        seen.insert(t.id)
        activeID = nil
        markIndex = 0
    }
}
