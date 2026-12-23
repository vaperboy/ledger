import SwiftUI

struct MBScrolledKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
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

private struct MBHidesBackKey: EnvironmentKey {
    static let defaultValue = false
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

    var mbHidesBack: Bool {
        get { self[MBHidesBackKey.self] }
        set { self[MBHidesBackKey.self] = newValue }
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
                    .strokeBorder(MBInk(MB.brassHi), lineWidth: 1.5)
                    .opacity(dim ? 0.4 : 1)
                    .allowsHitTesting(false)
                    .onAppear {
                        guard MBAmbient.shared.loops else { return }
                        withAnimation(MBMotion.breathe(MBMotion.pulseCalm)) { dim = true }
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
    }

    static let height: CGFloat = 50

    private let content: Content
    var scrolled: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbBack) private var back
    @Environment(\.mbHidesBack) private var hidesBack
    @Environment(\.mbPhoneHome) private var phoneHome
    @Environment(\.mbHeaderHelp) private var help
    @Environment(\.mbArea) private var area
    @Environment(\.mbPalette) private var palette
    @State private var feedback: FeedbackModel?

    init<Trailing: View>(title: String, subtitle: String = "", trail: [String] = [], showsBack: Bool = true, scrolled: Bool = false,
                         titleVisible: Bool = true,
                         @ViewBuilder trailing: () -> Trailing) {
        content = .plain(title: title, subtitle: subtitle, trail: trail, showsBack: showsBack, titleVisible: titleVisible, trailing: AnyView(trailing()))
        self.scrolled = scrolled
    }

    init(title: String, subtitle: String = "", showsBack: Bool = true, scrolled: Bool = false) {
        self.init(title: title, subtitle: subtitle, showsBack: showsBack, scrolled: scrolled) { EmptyView() }
    }

    var body: some View {
        row
            .frame(minHeight: MB.Space.touch)
            .padding(.horizontal, MB.Space.page)
            .padding(.top, MB.Space.snug)
            .padding(.bottom, MB.Space.xxs)
            .frame(minHeight: Self.height, alignment: .bottom)
            .mbFeedbackHost($feedback)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(area == .home ? MB.hair : area.accent.color.opacity(0.45))
                    .frame(height: MB.Stroke.hair)
                    .opacity(!palette.isPhone && (scrolled || area != .home) ? 1 : 0)
                    .animation(MBMotion.fade, value: scrolled)
                    .allowsHitTesting(false)
            }
    }

    @ViewBuilder private var row: some View {
        switch content {
        case let .plain(title, subtitle, _, asked, titleVisible, trailing):
            let showsBack: Bool = asked && !hidesBack
            let caption: String = [subtitle].filter { (part: String) -> Bool in !part.isEmpty }.joined(separator: " \u{203A} ")
            let showsArea: Bool = showsBack && area != .home
            let titleBlock = VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .mbText(.screenTitle)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityValue(showsArea ? "In " + area.title : "")
                    .accessibilityIdentifier(showsArea ? "area-" + area.rawValue : "")
                if !caption.isEmpty {
                    Text(caption).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
            }
            .opacity(titleVisible ? 1 : 0)
            .animation(MBMotion.fade, value: titleVisible)
            let backButton = Group {
                if showsBack {
                    MBRoundButton(icon: .back, label: "Back", size: 32) { if let back { back() } else { dismiss() } }
                        .accessibilityIdentifier("back-button")
                        .coachAnchor(.back)
                }
            }
            let homeButton = Group {
                if showsBack, let phoneHome {
                    MBRoundButton(icon: .home, label: "Phone home screen", size: 32) { phoneHome() }
                        .accessibilityIdentifier("phone-home-button")
                }
            }
            let tools = HStack(spacing: MB.Space.m) {
                if let help { MBHeaderHelpButton(help: help) }
                trailing
                FeedbackHeaderButton(place: title, model: $feedback)
            }
            ViewThatFits(in: .horizontal) {
                if palette.isPhone {
                    HStack(spacing: MB.Space.s) {
                        HStack(spacing: 0) {
                            backButton
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity)
                        titleBlock.fixedSize(horizontal: true, vertical: false)
                        HStack(spacing: MB.Space.s) {
                            Spacer(minLength: 0)
                            tools
                            homeButton
                        }
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    HStack(spacing: MB.Space.m) {
                        backButton
                        titleBlock.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: MB.Space.s)
                        tools
                        homeButton
                    }
                }
                VStack(alignment: .trailing, spacing: MB.Space.xs) {
                    HStack(spacing: MB.Space.m) {
                        backButton
                        titleBlock.minimumScaleFactor(0.6)
                        Spacer(minLength: MB.Space.s)
                        homeButton
                    }
                    tools
                }
            }
        }
    }
}

struct MBScroll<Content: View>: View {
    private let content: Content
    private let lazy: Bool
    @State private var scrolled = false
    @State private var scrolling = false
    @State private var position = ScrollPosition(edge: .top)
    @Environment(\.mbTabTopTap) private var topTap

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
        .scrollPosition($position)
        .onChange(of: topTap) { _, _ in withAnimation(MBMotion.enter) { position.scrollTo(edge: .top) } }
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
    let pinned: Pinned
    let trailing: Trailing
    @State private var scrolled = false
    @Environment(\.mbTrail) private var parentTrail
    @Environment(\.mbArea) private var area
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var inherited

    private var tint: MBAccent { palette.isPhone ? inherited : (accent ?? area.accent) }

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                MBHeader(title: title, subtitle: subtitle, trail: showsBack ? parentTrail : [], showsBack: showsBack, scrolled: scrolled,
                         titleVisible: titleVisible) { trailing }
                pinned
                    .frame(maxWidth: .infinity)
            }
            .zIndex(1)
            page(content)
        }
        .mbClearsTabBar()
        .background { MBGround() }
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
                    .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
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
                                                titleVisible: Bool = true,
                                                loading: Bool = false, error: (() -> Void)? = nil, @ViewBuilder pinned: () -> Pinned,
                                                @ViewBuilder trailing: () -> Trailing) -> some View {
        modifier(MBScreenModifier(title: title, subtitle: subtitle, accent: accent, showsBack: showsBack, 
                                  loading: loading, error: error, titleVisible: titleVisible,
                                  pinned: pinned(), trailing: trailing()))
    }

    func mbScreen<Trailing: View>(title: String, subtitle: String = "", accent: MBAccent? = nil, showsBack: Bool = true,
                                  titleVisible: Bool = true, loading: Bool = false,
                                  error: (() -> Void)? = nil, @ViewBuilder trailing: () -> Trailing) -> some View {
        mbScreen(title: title, subtitle: subtitle, accent: accent, showsBack: showsBack, 
                 titleVisible: titleVisible, loading: loading, error: error, pinned: { EmptyView() }, trailing: trailing)
    }

    func mbScreen(title: String, subtitle: String = "", accent: MBAccent? = nil, showsBack: Bool = true,
                  titleVisible: Bool = true, loading: Bool = false,
                  error: (() -> Void)? = nil) -> some View {
        mbScreen(title: title, subtitle: subtitle, accent: accent, showsBack: showsBack, 
                 titleVisible: titleVisible, loading: loading, error: error, pinned: { EmptyView() }) { EmptyView() }
    }
}
