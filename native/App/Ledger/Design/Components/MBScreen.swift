import SwiftUI

struct MBScrolledKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

struct MBHeaderHelp: Equatable {
    var title: String
    var text: String
    var key: String

    static let feedback = MBHeaderHelp(title: "More", text: "Something wrong or missing on this page? Tell us.", key: "header.feedback")
}

private struct MBHeaderHelpKey: EnvironmentKey {
    static let defaultValue: MBHeaderHelp? = nil
}

private struct MBQuietHeaderKey: EnvironmentKey {
    static let defaultValue = false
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
    var mbQuietHeader: Bool {
        get { self[MBQuietHeaderKey.self] }
        set { self[MBQuietHeaderKey.self] = newValue }
    }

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

struct MBHeaderExtra {
    let title: String
    let identifier: String
    let run: () -> Void
}

extension EnvironmentValues {
    @Entry var mbHeaderExtra: MBHeaderExtra? = nil
}

struct MBHeaderMenuButton: View {
    @Environment(\.mbHeaderExtra) private var extra
    @State private var wantsExtra = false
    let help: MBHeaderHelp
    let onFeedback: (() -> Void)?
    let feedbackOnly: Bool
    @State private var open = false
    @State private var wantsFeedback = false
    @State private var seen: Bool
    @State private var dim = false

    init(help: MBHeaderHelp, onFeedback: (() -> Void)? = nil, feedbackOnly: Bool = false) {
        self.help = help
        self.onFeedback = onFeedback
        self.feedbackOnly = feedbackOnly
        _seen = State(initialValue: FirstRunFlags.seen(help.key))
    }

    var body: some View {
        MBRoundButton(icon: .more, label: "More", size: 32) {
            FirstRunFlags.mark(help.key)
            seen = true
            open = true
        }
        .accessibilityIdentifier("header-menu")
        .overlay {
            if !feedbackOnly && !seen && !CoachFocus.shared.guiding {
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
        .mbSheet(isPresented: $open, title: help.title, detent: .card, onDismiss: leave) {
            Text(help.text).mbText(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbSheetFooter { footer }
        }
    }

    private var footer: some View {
        VStack(spacing: MB.Space.s) {
            if let extra {
                Button(extra.title) {
                    wantsExtra = true
                    open = false
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier(extra.identifier)
            }
            if feedbackOnly {
                sendFeedback.buttonStyle(MBPrimaryButtonStyle(size: .regular))
                Button("Close") { open = false }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            } else {
                Button("Got it") { open = false }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                if onFeedback != nil {
                    sendFeedback.buttonStyle(MBSecondaryButtonStyle(size: .regular))
                }
            }
        }
    }

    private var sendFeedback: some View {
        Button("Send feedback") {
            wantsFeedback = true
            open = false
        }
        .accessibilityIdentifier("header-feedback")
    }

    private func leave() {
        if wantsExtra {
            wantsExtra = false
            extra?.run()
        }
        guard wantsFeedback else { return }
        wantsFeedback = false
        onFeedback?()
    }
}

struct MBHeaderTools: View {
    let place: String
    @Binding var feedback: FeedbackModel?
    @Environment(\.mbHeaderHelp) private var help
    @Environment(\.mbFeedbackBelow) private var below
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @Environment(\.mbQuietHeader) private var quiet
    private let access = FeedbackAccess.shared
    @Environment(\.mbHeaderExtra) private var extra

    var body: some View {
        if quiet {
            EmptyView()
        } else if let help = help ?? (extra == nil ? nil : MBHeaderHelp.feedback) {
            MBHeaderMenuButton(help: help, onFeedback: send)
        } else if !below {
            FeedbackHeaderButton(place: place, model: $feedback)
        }
    }

    private var send: (() -> Void)? {
        guard let online, access.canSend else { return nil }
        let target: Binding<FeedbackModel?> = $feedback
        let from: String = place
        return {
            target.wrappedValue = FeedbackModel(service: online.service, device: FeedbackDevice.current(),
                                                screenshot: FeedbackScreenMemory.shared.take(), place: from)
        }
    }
}

extension View {
    func mbHeaderRow(inset: CGFloat = MB.Space.page) -> some View {
        frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .padding(.horizontal, inset)
            .padding(.vertical, MB.Space.xxs)
            .frame(minHeight: MBHeader.height)
    }
}

struct MBHeader: View {
    private enum Content {
        case plain(title: String, subtitle: String, trail: [String], showsBack: Bool, titleVisible: Bool, trailing: AnyView)
    }

    static let height: CGFloat = 48

    private let content: Content
    var scrolled: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbBack) private var back
    @Environment(\.mbHidesBack) private var hidesBack
    @Environment(\.mbPhoneHome) private var phoneHome
    @Environment(\.dynamicTypeSize) private var type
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
            .mbHeaderRow()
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

    private func leave() {
        if let back { back(); return }
        var move = Transaction()
        move.disablesAnimations = reduceMotion
        withTransaction(move) { dismiss() }
    }

    @ViewBuilder private var row: some View {
        switch content {
        case let .plain(title, subtitle, _, asked, titleVisible, trailing):
            let showsBack: Bool = asked && !hidesBack
            let showsArea: Bool = showsBack && area != .home
            let centred: Bool = palette.isPhone && !type.isAccessibilitySize
            let titleBlock = VStack(alignment: centred ? .center : .leading, spacing: 0) {
                Text(title)
                    .mbText(.screenTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityValue(showsArea ? "In " + area.title : "")
                    .accessibilityIdentifier(showsArea ? "area-" + area.rawValue : "")
                if !subtitle.isEmpty {
                    Text(subtitle).mbText(.caption, color: MB.inkSoft).lineLimit(type.isAccessibilitySize ? 2 : 1)
                }
            }
            .opacity(titleVisible ? 1 : 0)
            .animation(MBMotion.fade, value: titleVisible)
            let backButton = Group {
                if showsBack {
                    MBRoundButton(icon: .back, label: "Back", size: 32) { leave() }
                        .accessibilityIdentifier("back-button")
                        .coachAnchor(.back)
                }
            }
            let tools = HStack(spacing: MB.Space.xs) {
                trailing
                MBHeaderTools(place: title, feedback: $feedback)
                if showsBack, let phoneHome {
                    MBRoundButton(icon: .home, label: "Phone home screen", size: 32) { phoneHome() }
                        .accessibilityIdentifier("phone-home-button")
                }
            }
            if type.isAccessibilitySize {
                VStack(alignment: .trailing, spacing: MB.Space.xs) {
                    HStack(spacing: MB.Space.s) {
                        backButton
                        titleBlock.minimumScaleFactor(0.6)
                        Spacer(minLength: 0)
                    }
                    tools
                }
            } else if palette.isPhone {
                HStack(spacing: MB.Space.s) {
                    backButton.frame(maxWidth: .infinity, alignment: .leading)
                    titleBlock.layoutPriority(1)
                    tools.frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                HStack(spacing: MB.Space.s) {
                    backButton
                    titleBlock
                    Spacer(minLength: MB.Space.xs)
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
    @Environment(\.mbPaper) private var paper
    @Environment(\.mbCompanyBackdrop) private var companyBackdrop
    @Environment(\.mbPlaceGround) private var placeGround

    private var dress: PlayerLook? {
        guard !palette.isPhone, !paper, companyBackdrop == nil, placeGround == nil else { return nil }
        return palette.player ?? PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID())
    }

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
        .mbClearsTabBar { MBGround() }
        .environment(\.mbAccent, tint)
        .mbPlayerStyle(dress)
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .swipeBackEnabled()
        .modifier(MBScreenZoom(pushed: showsBack))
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
