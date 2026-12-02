import SwiftUI
import Simulation

enum FirstRunFlags {
    static let tour = "firstRun.tour"
    static let customTabTip = "firstRun.customTabTip"
    static func appHelp(_ appID: String) -> String { "firstRun.appHelp." + appID }
    static func tourFlag(_ id: String) -> String { "firstRun.tour." + id }

    static func seen(_ key: String) -> Bool { UserDefaults.standard.bool(forKey: key) }
    static func mark(_ key: String) { UserDefaults.standard.set(true, forKey: key) }
}

enum CoachStop: Hashable {
    case nextDay, happened, homeCompany
    case firstPick, firstItemRow, itemPrice, goalCard, inboxGuided
    case tabBar, customTab, tabItem(String)
    case groupAdd, groupStructure, groupPeople, groupCard
    case venturesHeader, venturesFound, venturesBacking
    case phoneGrid, phoneInbox, phoneBank
    case companyTabs, companyPage
    case appHeader
    case supplierRow, deskOrder, rivalRow
}

struct CoachAnchorKey: PreferenceKey {
    static let defaultValue: [CoachStop: Anchor<CGRect>] = [:]
    static func reduce(value: inout [CoachStop: Anchor<CGRect>], nextValue: () -> [CoachStop: Anchor<CGRect>]) {
        value.merge(nextValue()) { (_: Anchor<CGRect>, new: Anchor<CGRect>) -> Anchor<CGRect> in new }
    }
}

extension View {
    func coachAnchor(_ stop: CoachStop, enabled: Bool = true) -> some View {
        anchorPreference(key: CoachAnchorKey.self, value: .bounds) { (a: Anchor<CGRect>) -> [CoachStop: Anchor<CGRect>] in
            enabled ? [stop: a] : [:]
        }
    }

    func coachTopStrip(_ stop: CoachStop, height: CGFloat) -> some View {
        overlay(alignment: .top) { Color.clear.frame(height: height).allowsHitTesting(false).coachAnchor(stop) }
    }
}

struct CoachMark: Equatable {
    var stop: CoachStop
    var text: String
    var passThrough: Bool = false
    var button: String = "Next"
    var fallback: CoachStop? = nil
    var skippable: Bool = true
    var blocking: Bool = true

    func anchor(in anchors: [CoachStop: Anchor<CGRect>]) -> Anchor<CGRect>? {
        if let a = anchors[stop] { return a }
        if let f = fallback { return anchors[f] }
        return nil
    }
}

struct CoachSpotlight: View {
    var marks: [CoachMark]
    var anchors: [CoachStop: Anchor<CGRect>]
    var step: Int
    var visible: Bool
    var position: Int? = nil
    var total: Int? = nil
    var onNext: () -> Void
    var onSkip: () -> Void

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            if visible, step < marks.count, let anchor = anchors[marks[step].stop] {
                let mark: CoachMark = marks[step]
                let hole: CGRect = geo[anchor].intersection(CGRect(origin: .zero, size: geo.size)).insetBy(dx: -6, dy: -6)
                ZStack {
                    dim(size: geo.size, hole: hole, passThrough: mark.passThrough, blocking: mark.blocking)
                    ring(hole)
                    callout(mark, hole: hole, size: geo.size)
                }
                .transition(.opacity)
            }
        }
        .animation(MBMotion.fade, value: visible)
        .animation(MBMotion.fade, value: step)
    }

    private func dim(size: CGSize, hole: CGRect, passThrough: Bool, blocking: Bool) -> some View {
        var path = Path(CGRect(origin: .zero, size: size))
        path.addRoundedRect(in: hole, cornerSize: CGSize(width: MB.Radius.card, height: MB.Radius.card))
        let hit: Path = passThrough ? path : Path(CGRect(origin: .zero, size: size))
        return path.fill(MB.shadowInk.opacity(blocking ? 0.62 : 0.3), style: FillStyle(eoFill: true))
            .contentShape(hit, eoFill: true)
            .onTapGesture { }
            .allowsHitTesting(blocking)
            .accessibilityHidden(true)
    }

    private func ring(_ hole: CGRect) -> some View {
        RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
            .strokeBorder(MB.brass, lineWidth: 2)
            .frame(width: hole.width, height: hole.height)
            .position(x: hole.midX, y: hole.midY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func callout(_ mark: CoachMark, hole: CGRect, size: CGSize) -> some View {
        let above: Bool = hole.midY > size.height / 2
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(mark.text).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: MB.Space.s) {
                Text("\(position ?? (step + 1)) of \(total ?? marks.count)").mbText(.smallFigure, color: MB.inkFaint)
                Spacer(minLength: MB.Space.s)
                if mark.skippable {
                    Button { MBHaptics.play(.tick); onSkip() } label: { Text("Skip") }
                        .buttonStyle(MBQuietButtonStyle(role: .cancel, textOnly: true)).accessibilityIdentifier("coach-skip")
                }
                if !mark.button.isEmpty {
                    Button { MBHaptics.play(.tick); onNext() } label: { Text(mark.button) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .small)).accessibilityIdentifier("coach-next")
                }
            }
        }
        .padding(MB.Space.l)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.chromeTop))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brass.opacity(0.45), lineWidth: 1))
        .padding(.horizontal, MB.Space.page)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: above ? .bottom : .top)
        .padding(above ? .bottom : .top, above ? size.height - hole.minY + MB.Space.m : hole.maxY + MB.Space.m)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

enum CoachTrigger: Equatable {
    case tab(AppTab)
    case unlock(String, AppTab)
    case route(CoachRoute)
}

enum CoachRoute: Equatable {
    case company
    case app(PhoneApp)
}

struct CoachTour {
    var id: String
    var trigger: CoachTrigger
    var marks: [CoachMark]
    var flag: String? = nil
    var delay: Double = 0.6

    var key: String { flag ?? FirstRunFlags.tourFlag(id) }
}

enum CoachTours {
    static func tutorial(_ step: TutorialStep) -> [CoachMark] {
        let home: CoachStop = .tabItem(AppTab.company.rawValue)
        let phone: CoachStop = .tabItem(AppTab.phone.rawValue)
        switch step {
        case .openCompany:
            return [
                CoachMark(stop: .homeCompany, text: "Tap your company to open it."),
                CoachMark(stop: .groupCard, text: "Tap your company to open it."),
                CoachMark(stop: home, text: "Tap Home, then your company."),
            ]
        case .setPrice:
            return [
                CoachMark(stop: .firstPick, text: "Pick what you sell first, then tap Start. Its price comes next."),
                CoachMark(stop: .firstItemRow, text: "Tap your product to set its price."),
                CoachMark(stop: .companyTabs, text: "Tap Sales to find your product."),
                CoachMark(stop: .homeCompany, text: "Tap your company to set your first price."),
                CoachMark(stop: home, text: "Tap Home, then your company."),
            ]
        case .nextDay:
            return [
                CoachMark(stop: .nextDay, text: "Tap Next day. A day passes: customers buy and the books move."),
                CoachMark(stop: home, text: "Tap Home: Next day is there."),
            ]
        case .openInbox:
            return [
                CoachMark(stop: .phoneInbox, text: "Open the Inbox. News and questions from your business arrive here."),
                CoachMark(stop: phone, text: "Tap Phone. The Inbox is an app on it."),
            ]
        case .readInbox:
            return [
                CoachMark(stop: .inboxGuided, text: "Open a message to read it."),
                CoachMark(stop: .phoneInbox, text: "Open the Inbox to read what came in."),
                CoachMark(stop: phone, text: "Tap Phone, then the Inbox."),
            ]
        case .claimGoal:
            return [
                CoachMark(stop: .goalCard, text: "A reward is ready. Tap it to claim."),
                CoachMark(stop: home, text: "Tap Home: your reward is there."),
            ]
        }
    }

    static let all: [CoachTour] = [
        CoachTour(id: "group", trigger: .tab(.group), marks: [
            CoachMark(stop: .groupAdd, text: "Add a new company, franchise or club to your group here."),
            CoachMark(stop: .groupPeople, text: "People lists everyone who works for you. Tap it to look.", passThrough: true),
            CoachMark(stop: .groupCard, text: "Each card is a company or a stake. Open one to manage it."),
        ]),
        CoachTour(id: "ventures", trigger: .tab(.projects), marks: [
            CoachMark(stop: .venturesHeader, text: "This is what your startups and startup shares are worth together."),
            CoachMark(stop: .venturesFound, text: "Open a startup here: pick an idea and put money in. Other players can back it."),
            CoachMark(stop: .venturesBacking, text: "Back other players' startups here: put money into a stage for a share."),
        ]),
        CoachTour(id: "phone", trigger: .tab(.phone), marks: [
            CoachMark(stop: .phoneGrid, text: "Every app lives here, the Market too. Tap one to open it."),
            CoachMark(stop: .phoneInbox, text: "The Inbox holds every question waiting for you."),
            CoachMark(stop: .phoneBank, text: "The Bank holds your money, bills and loans.", button: "Done"),
        ]),
        CoachTour(id: "custom", trigger: .tab(.custom), marks: [
            CoachMark(stop: .customTab, text: "The Store: the season pass, plans, gold and boxes.", button: "Done", fallback: .tabBar),
        ]),
        CoachTour(id: "company", trigger: .route(.company), marks: [
            CoachMark(stop: .companyTabs, text: "Overview is the summary, Team the people, Manage how it runs, Sales what it sells and what you charge, and Stats the money."),
            CoachMark(stop: .companyPage, text: "Start on Overview: it shows the cash and what to look at.", button: "Done"),
        ]),
        appTour(.bank),
        appTour(.market),
        appTour(.atlas),
        CoachTour(id: "playerSupplier", trigger: .route(.company), marks: [
            CoachMark(stop: .supplierRow, text: "Suppliers are other players. Open one to see their price and lead time, then choose.", passThrough: true, button: "Done", blocking: false),
        ]),
        CoachTour(id: "playerBuyer", trigger: .route(.company), marks: [
            CoachMark(stop: .deskOrder, text: "This request comes from another player's store. Accept, counter or decline.", passThrough: true, button: "Done", blocking: false),
        ]),
        CoachTour(id: "playerRival", trigger: .route(.app(.market)), marks: [
            CoachMark(stop: .rivalRow, text: "Rivals are players too. Open one to see how they price and how they are doing.", passThrough: true, button: "Done", blocking: false),
        ], delay: 1.5),
    ]

    private static func appTour(_ app: PhoneApp) -> CoachTour {
        CoachTour(id: "app." + app.rawValue, trigger: .route(.app(app)),
                  marks: [CoachMark(stop: .appHeader, text: app.helpText ?? "", button: "Got it")],
                  flag: FirstRunFlags.appHelp(app.rawValue), delay: 1.2)
    }

    static func coversApp(_ app: PhoneApp) -> Bool {
        all.contains { (t: CoachTour) -> Bool in
            if case .route(.app(let a)) = t.trigger { return a == app }
            return false
        }
    }
}

extension GameStore {
    func showsApp(_ app: PhoneApp) -> Bool {
        if path(for: tab).last == .app(app) { return true }
        return app == .store && tab == .custom && customPath.isEmpty
    }
}

struct CoachHintView: View {
    var mark: CoachMark
    var hole: CGRect
    var size: CGSize
    var position: Int
    var total: Int
    var pointing: Bool
    var onSkip: () -> Void

    var body: some View {
        let noteOnTop: Bool = hole.midY > size.height / 2
        ZStack {
            if pointing {
                GuidePointer(handAbove: hole.maxY > size.height - 160)
                    .frame(width: hole.width + 8, height: hole.height + 8)
                    .position(x: hole.midX, y: hole.midY)
            }
            note
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: noteOnTop ? .top : .bottom)
                .padding(noteOnTop ? .top : .bottom, noteOnTop ? MB.Space.s : MBTabBar.height + MB.Space.l)
        }
        .frame(width: size.width, height: size.height)
    }

    private var note: some View {
        HStack(alignment: .center, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(mark.text).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text("\(position) of \(total)").mbText(.smallFigure, color: MB.inkFaint)
            }
            .allowsHitTesting(false)
            Spacer(minLength: MB.Space.xs)
            Button { MBHaptics.play(.tick); onSkip() } label: { Text("Skip").frame(minWidth: 44, minHeight: 44) }
                .buttonStyle(MBQuietButtonStyle(role: .cancel, textOnly: true))
                .accessibilityIdentifier("coach-skip")
        }
        .padding(.horizontal, MB.Space.l).padding(.vertical, MB.Space.s)
        .background(
            RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
                .fill(MB.chromeTop)
                .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brass.opacity(0.45), lineWidth: 1))
                .allowsHitTesting(false)
        )
        .padding(.horizontal, MB.Space.page)
        .frame(maxWidth: 520)
        .accessibilityElement(children: .contain)
    }
}

struct GuidePointer: View {
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    var handAbove: Bool = false
    @State private var on: Bool = false

    private var still: Bool { reduceMotion || MBMotionContext.shared.lowPower }

    var body: some View {
        let moving: Bool = on && !still
        RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
            .strokeBorder(MB.brass, lineWidth: 3)
            .scaleEffect(moving ? 1.06 : 1)
            .opacity(moving ? 0.55 : 1)
            .overlay(alignment: handAbove ? .top : .bottom) {
                MBSymbolView(handAbove ? "hand.point.down.fill" : "hand.point.up.fill", size: 28, weight: .regular)
                    .foregroundStyle(MB.ink)
                    .mbDrop(0.5, radius: 2, y: 1)
                    .offset(y: (handAbove ? -1 : 1) * (moving ? 30 : 22))
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !still else { return }
                withAnimation(MBMotion.breathe(0.7)) { on = true }
            }
            .onDisappear { withAnimation(MBMotion.timed(.linear, 0)) { on = false } }
    }
}

private struct GuideHint: ViewModifier {
    var active: Bool
    var key: String
    @State private var shown: String = ""

    func body(content: Content) -> some View {
        content
            .overlay {
                if active && shown == key { GuidePointer(handAbove: true).padding(-4) }
            }
            .task(id: active ? key : "") {
                shown = ""
                guard active else { return }
                try? await Task.sleep(nanoseconds: GuideTiming.idleNanos)
                if !Task.isCancelled { shown = key }
            }
    }
}

enum GuideTiming {
    static let idleNanos: UInt64 = 5_000_000_000
    static let settleNanos: UInt64 = 300_000_000
}

extension View {
    func guideHint(_ active: Bool, key: String) -> some View { modifier(GuideHint(active: active, key: key)) }
}
