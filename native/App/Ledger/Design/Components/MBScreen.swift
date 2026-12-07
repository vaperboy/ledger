import SwiftUI

struct MBScrolledKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

struct MBHomeHeaderInfo: Equatable {
    var name: String
    var level: Int
    var levelProgress: Double
    var date: String
    var gold: Int
    var look: AvatarLook
    var opensProfile: Bool
    var showsGold: Bool
}

struct MBHeaderHelp: Equatable {
    var title: String
    var text: String
    var key: String
}

private struct MBHeaderHelpKey: EnvironmentKey {
    static let defaultValue: MBHeaderHelp? = nil
}

private struct MBTrailKey: EnvironmentKey {
    static let defaultValue: [String] = []
}

private struct MBBackKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

private struct MBPhoneHomeKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    var mbHeaderHelp: MBHeaderHelp? {
        get { self[MBHeaderHelpKey.self] }
        set { self[MBHeaderHelpKey.self] = newValue }
    }

    var mbTrail: [String] {
        get { self[MBTrailKey.self] }
        set { self[MBTrailKey.self] = newValue }
    }

    var mbBack: (() -> Void)? {
        get { self[MBBackKey.self] }
        set { self[MBBackKey.self] = newValue }
    }

    var mbPhoneHome: (() -> Void)? {
        get { self[MBPhoneHomeKey.self] }
        set { self[MBPhoneHomeKey.self] = newValue }
    }
}

private struct MBHeaderHelpButton: View {
    let help: MBHeaderHelp
    @State private var open = false
    @State private var seen: Bool
    @State private var dim = false

    init(help: MBHeaderHelp) {
        self.help = help
        _seen = State(initialValue: FirstRunFlags.seen(help.key))
    }

    var body: some View {
        MBRoundButton(icon: .info, label: "What this app does", size: 32) {
            FirstRunFlags.mark(help.key)
            seen = true
            open = true
        }
        .overlay {
            if !seen {
                Circle()
                    .strokeBorder(MB.brassHi, lineWidth: 1.5)
                    .opacity(dim ? 0.4 : 1)
                    .allowsHitTesting(false)
                    .onAppear {
                        guard MBAmbient.shared.loops else { return }
                        withAnimation(MBMotion.breathe(1.6)) { dim = true }
                    }
            }
        }
        .mbSheet(isPresented: $open, title: help.title, detent: .fit) {
            Text(help.text).mbText(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbSheetFooter {
                    Button("Got it") { open = false }
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                }
        }
    }
}

struct MBHeader: View {
    private enum Content {
        case plain(title: String, subtitle: String, trail: [String], showsBack: Bool, titleVisible: Bool, trailing: AnyView)
        case home(MBHomeHeaderInfo, onProfile: () -> Void, onGold: () -> Void)
    }

    static let height: CGFloat = 50

    private let content: Content
    var scrolled: Bool
    var travelID: String?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbBack) private var back
    @Environment(\.mbPhoneHome) private var phoneHome
    @Environment(\.mbHeaderHelp) private var help
    @Environment(\.mbArea) private var area

    init<Trailing: View>(title: String, subtitle: String = "", trail: [String] = [], showsBack: Bool = true, scrolled: Bool = false,
                         titleVisible: Bool = true, travelID: String? = nil,
                         @ViewBuilder trailing: () -> Trailing) {
        content = .plain(title: title, subtitle: subtitle, trail: trail, showsBack: showsBack, titleVisible: titleVisible, trailing: AnyView(trailing()))
        self.scrolled = scrolled
        self.travelID = travelID
    }

    init(title: String, subtitle: String = "", showsBack: Bool = true, scrolled: Bool = false) {
        self.init(title: title, subtitle: subtitle, showsBack: showsBack, scrolled: scrolled) { EmptyView() }
    }

    init(home: MBHomeHeaderInfo, scrolled: Bool = false, onProfile: @escaping () -> Void = {}, onGold: @escaping () -> Void = {}) {
        content = .home(home, onProfile: onProfile, onGold: onGold)
        self.scrolled = scrolled
        self.travelID = nil
    }

    var body: some View {
        row
            .frame(minHeight: MB.Space.touch)
            .padding(.horizontal, MB.Space.page)
            .padding(.top, MB.Space.snug)
            .padding(.bottom, MB.Space.xxs)
            .frame(minHeight: Self.height, alignment: .bottom)
            .background(alignment: .top) { backdrop }
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(area == .home ? MB.hair : area.accent.color.opacity(0.45))
                    .frame(height: MB.Stroke.hair)
                    .opacity(scrolled || area != .home ? 1 : 0)
                    .animation(MBMotion.fade, value: scrolled)
                    .allowsHitTesting(false)
            }
    }

    private var backdrop: some View {
        MBAreaHeaderFill(area: area)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
    }

    private var areaLabel: some View {
        HStack(spacing: MB.Space.xxs) {
            MBIconView(area.icon, size: 11, color: area.accent.color)
            Text(area.title.uppercased()).mbText(.overline, color: area.accent.color).lineLimit(1)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var row: some View {
        switch content {
        case let .plain(title, subtitle, trail, showsBack, titleVisible, trailing):
            let caption: String = (trail + [subtitle]).filter { (part: String) -> Bool in !part.isEmpty }.joined(separator: " \u{203A} ")
            HStack(spacing: MB.Space.m) {
                if showsBack {
                    MBRoundButton(icon: .back, label: "Back", size: 32) { if let back { back() } else { dismiss() } }
                        .accessibilityIdentifier("back-button")
                        .coachAnchor(.back)
                }
                let showsArea: Bool = showsBack && area != .home
                VStack(alignment: .leading, spacing: 0) {
                    if showsArea { areaLabel }
                    Text(title)
                        .mbText(.screenTitle)
                        .lineLimit(2)
                        .mbTravelTarget(id: travelID)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityValue(showsArea ? "In " + area.title : "")
                        .accessibilityIdentifier(showsArea ? "area-" + area.rawValue : "")
                    if !caption.isEmpty {
                        Text(caption).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                    }
                }
                .opacity(titleVisible ? 1 : 0)
                .animation(MBMotion.fade, value: titleVisible)
                Spacer(minLength: MB.Space.s)
                if let help { MBHeaderHelpButton(help: help) }
                trailing
                if showsBack, let phoneHome {
                    MBRoundButton(icon: .home, label: "Phone home screen", size: 32) { phoneHome() }
                        .accessibilityIdentifier("phone-home-button")
                }
            }
        case let .home(info, onProfile, onGold):
            HStack(spacing: MB.Space.m) {
                Button(action: onProfile) {
                    HStack(spacing: MB.Space.m) {
                        avatar(info)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(info.name).mbText(.screenTitle).lineLimit(1)
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 6) {
                                    levelText(info)
                                    Circle().fill(MB.inkFaint).frame(width: 3, height: 3)
                                    dateText(info)
                                }
                                VStack(alignment: .leading, spacing: 1) {
                                    levelText(info)
                                    dateText(info)
                                }
                            }
                        }
                    }
                }
                .buttonStyle(MBPressStyle())
                .disabled(!info.opensProfile)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(info.name), level \(info.level)")
                .accessibilityHint(info.opensProfile ? "Opens your profile" : "")
                Spacer(minLength: MB.Space.s)
                if OnlineLink.shared.quality == .offline || OnlineLink.shared.quality == .reconnecting {
                    MBLinkMark()
                        .padding(.trailing, 6 - MB.Space.m)
                }
                if info.showsGold { MBGoldPill(id: "home") }
            }
        }
    }

    private func levelText(_ info: MBHomeHeaderInfo) -> some View {
        Text("Level \(info.level)").mbText(.caption, color: MB.brass).fontWeight(.semibold).lineLimit(1)
    }

    private func dateText(_ info: MBHomeHeaderInfo) -> some View {
        Text(info.date).mbText(.caption, color: MB.inkSoft).lineLimit(1)
    }

    private func avatar(_ info: MBHomeHeaderInfo) -> some View {
        let progress = min(max(info.levelProgress.isFinite ? info.levelProgress : 0, 0), 1)
        return AvatarHead(look: info.look, size: 40)
            .overlay {
                Circle().inset(by: -MB.Stroke.rim).stroke(MB.brass.opacity(0.16), lineWidth: MB.Stroke.rim)
                Circle().inset(by: -MB.Stroke.rim)
                    .trim(from: 0, to: progress)
                    .stroke(MB.brass, style: StrokeStyle(lineWidth: MB.Stroke.rim, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .overlay(alignment: .bottomTrailing) {
                Text("\(info.level)")
                    .mbText(.micro, color: MB.brassInk)
                    .fontWeight(.heavy)
                    .padding(.horizontal, 5)
                    .frame(minWidth: 22, minHeight: 17)
                    .background(Capsule().fill(MB.thumb))
                    .padding(2)
                    .background(Capsule().fill(MB.ground))
                    .offset(x: 6, y: 4)
            }
            .accessibilityHidden(true)
    }
}

struct MBScroll<Content: View>: View {
    private let content: Content
    private let lazy: Bool
    @State private var scrolled = false
    @State private var scrolling = false

    init(lazy: Bool = true, @ViewBuilder content: () -> Content) {
        self.lazy = lazy
        self.content = content()
    }

    var body: some View {
        ScrollView {
            stack
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.m)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .defaultScrollAnchor(.top)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 } action: { _, new in
            scrolled = new
        }
        .onScrollPhaseChange { _, phase in scrolling = phase.isScrolling }
        .environment(\.mbScrolling, scrolling)
        .preference(key: MBScrolledKey.self, value: scrolled)
    }

    @ViewBuilder private var stack: some View {
        if lazy {
            LazyVStack(spacing: MB.Space.gutter) { content }
        } else {
            VStack(spacing: MB.Space.gutter) { content }
        }
    }
}

private struct MBScreenModifier<Trailing: View, Pinned: View>: ViewModifier {
    let title: String
    let subtitle: String
    let accent: MBAccent?
    let showsBack: Bool
    let loading: Bool
    let error: (() -> Void)?
    let titleVisible: Bool
    let travelID: String?
    let pinned: Pinned
    let trailing: Trailing
    @State private var scrolled = false
    @Environment(\.mbTrail) private var parentTrail
    @Environment(\.mbArea) private var area

    private var tint: MBAccent { accent ?? area.accent }

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                MBHeader(title: title, subtitle: subtitle, trail: showsBack ? parentTrail : [], showsBack: showsBack, scrolled: scrolled,
                         titleVisible: titleVisible, travelID: travelID) { trailing }
                pinned
                    .frame(maxWidth: .infinity)
                    .background(MBAreaHeaderFill(area: area))
            }
            .zIndex(1)
            page(content)
        }
        .background {
            ZStack {
                MBGround(accent: tint == .brass ? nil : tint)
                MBAreaWash(area: area)
            }
        }
        .environment(\.mbAccent, tint)
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .swipeBackEnabled()
        .environment(\.mbTrail, parentTrail + [title])
    }

    private func page(_ content: Content) -> some View {
        ZStack {
            if loading {
                MBScroll {
                    ForEach(0..<3, id: \.self) { _ in MBSkeletonCard(kind: .half) }
                }
            } else if let error {
                MBEmptyState.error(retry: error)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                content.environment(\.mbBack, nil)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .transaction(value: loading) { (t: inout Transaction) in t.animation = nil }
        .onPreferenceChange(MBScrolledKey.self) { scrolled = $0 }
    }
}

extension View {
    func mbBack(_ action: (() -> Void)?) -> some View { environment(\.mbBack, action) }

    func mbScreen<Trailing: View, Pinned: View>(title: String, subtitle: String = "", accent: MBAccent? = nil, showsBack: Bool = true,
                                                travelID: String? = nil, titleVisible: Bool = true,
                                                loading: Bool = false, error: (() -> Void)? = nil, @ViewBuilder pinned: () -> Pinned,
                                                @ViewBuilder trailing: () -> Trailing) -> some View {
        modifier(MBScreenModifier(title: title, subtitle: subtitle, accent: accent, showsBack: showsBack, 
                                  loading: loading, error: error, titleVisible: titleVisible, travelID: travelID,
                                  pinned: pinned(), trailing: trailing()))
    }

    func mbScreen<Trailing: View>(title: String, subtitle: String = "", accent: MBAccent? = nil, showsBack: Bool = true,
                                  travelID: String? = nil, titleVisible: Bool = true, loading: Bool = false,
                                  error: (() -> Void)? = nil, @ViewBuilder trailing: () -> Trailing) -> some View {
        mbScreen(title: title, subtitle: subtitle, accent: accent, showsBack: showsBack, travelID: travelID, 
                 titleVisible: titleVisible, loading: loading, error: error, pinned: { EmptyView() }, trailing: trailing)
    }

    func mbScreen(title: String, subtitle: String = "", accent: MBAccent? = nil, showsBack: Bool = true,
                  travelID: String? = nil, titleVisible: Bool = true, loading: Bool = false,
                  error: (() -> Void)? = nil) -> some View {
        mbScreen(title: title, subtitle: subtitle, accent: accent, showsBack: showsBack, travelID: travelID, 
                 titleVisible: titleVisible, loading: loading, error: error, pinned: { EmptyView() }) { EmptyView() }
    }
}
