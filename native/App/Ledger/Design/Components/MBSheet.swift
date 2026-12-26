import SwiftUI
import UIKit

enum MBSheetDetent {
    case fit, half, full, card, page

    var drags: Bool { self != .card && self != .page }
}

enum MBSheetDrag {
    static func dismisses(translation: CGFloat, predictedEnd: CGFloat) -> Bool {
        translation > 110 || predictedEnd > 260
    }

    static func offset(translation: CGFloat) -> CGFloat {
        translation <= 0 ? 0 : translation * 0.9
    }
}

enum MBSheetEdge {
    static var bottomInset: CGFloat {
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window: UIWindow? = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        return window?.safeAreaInsets.bottom ?? 0
    }
}

struct MBSheetLockKey: PreferenceKey {
    static var defaultValue: Bool = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

struct MBSheetCrossKey: PreferenceKey {
    static var defaultValue: Bool = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

struct MBSheetTitleKey: PreferenceKey {
    static var defaultValue: String = ""
    static func reduce(value: inout String, nextValue: () -> String) { if value.isEmpty { value = nextValue() } }
}

struct MBSheetFooterKey: PreferenceKey {
    static var defaultValue: AnyView? = nil
    static func reduce(value: inout AnyView?, nextValue: () -> AnyView?) { if let n = nextValue() { value = n } }
}

struct MBSheet<Content: View>: View {
    let title: String
    var detent: MBSheetDetent = .fit
    var bleed = false
    var paper = false
    let onClose: () -> Void
    @ViewBuilder var content: () -> Content

    @State private var contentTitle = ""
    @State private var locked = false
    @State private var natural: CGFloat = 0
    @State private var measured = false
    @State private var footerHeight: CGFloat = 0
    @State private var headerTall: CGFloat = 64
    @State private var closesWithCross = false
    @State private var drag: CGFloat = 0
    @State private var crossed = false
    @State private var atTop = true
    @State private var keyboardUp = false
    @State private var scroll = ScrollPosition(edge: .top)
    @Environment(\.mbPalette) private var palette
    @AccessibilityFocusState private var titleFocused: Bool

    private static var headerHeight: CGFloat { 64 }
    private static var headerButtonRow: CGFloat { MB.Space.touch }

    private var bottomInset: CGFloat { keyboardUp || !detent.drags ? 0 : MBSheetEdge.bottomInset }

    private var shownTitle: String { title.isEmpty ? contentTitle : title }
    static var heightShare: CGFloat { 0.85 }

    private var topShape: UnevenRoundedRectangle {
        let top: CGFloat = detent == .page ? 0 : MB.Radius.stage
        let low: CGFloat = detent == .card ? MB.Radius.stage : 0
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: low, bottomTrailingRadius: low, topTrailingRadius: top, style: .continuous)
    }

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            ZStack(alignment: detent == .card ? .center : .bottom) {
                Color.clear
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { scrimTap() }
                    .accessibilityHidden(true)
                sheet(screen: geo.size)
                    .padding(.horizontal, detent == .card ? MB.Space.page : 0)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea(.container, edges: detent.drags ? Edge.Set.bottom : [])
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { (_: Notification) in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { (_: Notification) in keyboardUp = false }
        .onPreferenceChange(MBSheetTitleKey.self) { contentTitle = $0 }
        .onPreferenceChange(MBSheetCrossKey.self) { closesWithCross = $0 }
        .onPreferenceChange(MBSheetLockKey.self) { locked = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { if !locked { onClose() } }
        .onAppear { titleFocused = true; MBSheetWatch.shared.opened() }
        .onDisappear { MBSheetWatch.shared.closed() }
    }

    private func scrimTap() {
        if keyboardUp {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            return
        }
        guard !locked else { return }
        MBHaptics.play(.close)
        onClose()
    }

    private func sheet(screen: CGSize) -> some View {
        let cap: CGFloat = screen.height * Self.heightShare
        let fixed: CGFloat? = {
            switch detent {
            case .fit, .card: return nil
            case .half: return min(cap, screen.height * 0.55)
            case .full: return cap
            case .page: return screen.height
            }
        }()
        let bodyMax: CGFloat = max(120, (fixed ?? cap) - max(Self.headerHeight, headerTall) - footerHeight)
        return VStack(spacing: 0) {
            header
            scroller(bodyMax: bodyMax, fixed: fixed != nil)
            Color.clear.frame(height: footerHeight > 0 ? footerHeight : bottomInset)
        }
        .frame(maxWidth: .infinity)
        .frame(height: fixed)
        .environment(\.popupClose, onClose)
        .overlayPreferenceValue(MBSheetFooterKey.self, alignment: .bottom) { (f: AnyView?) in footerLayer(f) }
        .background { surface }
        .clipShape(detent == .page ? AnyShape(Rectangle().inset(by: -200)) : AnyShape(topShape))
        .modifier(MBSheetInk(paper: paper))
        .opacity(fixed != nil || measured ? 1 : 0)
        .offset(y: drag)
        .simultaneousGesture(edgeBack, including: detent == .page && !locked ? GestureMask.all : GestureMask.subviews)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup-card")
    }

    static func swipesBack(startX: CGFloat, move: CGSize) -> Bool {
        startX <= 28 && move.width >= 60 && move.width > abs(move.height) * 1.5
    }

    private var edgeBack: some Gesture {
        DragGesture(minimumDistance: 16, coordinateSpace: .global).onEnded { (value: DragGesture.Value) in
            guard Self.swipesBack(startX: value.startLocation.x, move: value.translation) else { return }
            MBHaptics.play(.close)
            onClose()
        }
    }

    private var under: Edge.Set { detent == .page ? .all : .bottom }

    @ViewBuilder private var surface: some View {
        if paper {
            topShape.fill(MB.paper).ignoresSafeArea(edges: under)
        } else if detent == .page {
            MBGround().ignoresSafeArea()
        } else if palette.isPhone {
            topShape.fill(palette.look.raised)
                .overlay { topShape.strokeBorder(palette.edge, lineWidth: MB.Stroke.hair) }
                .ignoresSafeArea(edges: under)
        } else if let player = palette.player {
            topShape.fill(player.solid)
                .overlay { topShape.strokeBorder(player.line, lineWidth: MB.Stroke.hair) }
                .ignoresSafeArea(edges: under)
        } else {
            topShape.fill(LinearGradient(colors: [MB.cardTop, MB.cardBottom], startPoint: .top, endPoint: .bottom))
                .overlay { topShape.strokeBorder(MB.cardEdge, lineWidth: MB.Stroke.hair) }
                .ignoresSafeArea(edges: under)
        }
    }

    private var header: some View {
        ZStack(alignment: .top) {
            Group {
                if shownTitle.isEmpty {
                    Color.clear.frame(height: Self.headerHeight)
                } else {
                    HStack {
                        Text(shownTitle)
                            .mbText(.cardTitle)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($titleFocused)
                    }
                    .padding(.horizontal, 72)
                    .frame(maxWidth: .infinity, minHeight: Self.headerButtonRow)
                    .padding(.top, 12)
                }
            }
            .frame(maxWidth: .infinity, minHeight: Self.headerHeight, alignment: .top)
            .contentShape(Rectangle())
            .gesture(dismissDrag, including: locked || !detent.drags ? GestureMask.none : GestureMask.all)
            Capsule().fill(palette.isPhone ? palette.edge : palette.onPage(MB.hairStrong)).frame(width: 36, height: 5).padding(.top, 8).allowsHitTesting(false).opacity(detent.drags ? 1 : 0)
            HStack {
                if detent != .page { Spacer(minLength: 0) }
                MBRoundButton(icon: detent == .page && !closesWithCross ? .back : .close, label: detent == .page && !closesWithCross ? "Back" : "Close") { onClose() }
                    .coachAnchor(detent == .page ? CoachStop.sheetBack : CoachStop.sheetClose)
                    .accessibilityIdentifier("popup-close")
                if detent == .page { Spacer(minLength: 0) }
            }
            .frame(height: Self.headerButtonRow)
            .padding(.horizontal, MB.Space.page)
            .padding(.top, 12)
        }
        .onGeometryChange(for: CGFloat.self, of: { (g: GeometryProxy) -> CGFloat in g.size.height }) { (h: CGFloat) in
            if abs(h - headerTall) > 0.5 { headerTall = h }
        }
        .accessibilityElement(children: .contain)
    }

    private func scroller(bodyMax: CGFloat, fixed: Bool) -> some View {
        ScrollView(.vertical) {
            content()
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, bleed ? 0 : MB.Space.page)
                .padding(.bottom, MB.Space.page)
                .background {
                    if keyboardUp {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { KeyboardDismiss.hide() }
                            .accessibilityHidden(true)
                    }
                }
                .onGeometryChange(for: CGFloat.self, of: { (g: GeometryProxy) -> CGFloat in g.size.height }) { (h: CGFloat) in
                    if abs(h - natural) > 0.5 { natural = h }
                    measured = true
                }
        }
        .scrollPosition($scroll)
        .onChange(of: shownTitle) { _, _ in scroll.scrollTo(edge: .top) }
        .overlay(alignment: .top) { MBHairline().opacity(atTop ? 0 : 1).allowsHitTesting(false) }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .onScrollGeometryChange(for: Bool.self, of: { (g: ScrollGeometry) -> Bool in g.contentOffset.y <= g.contentInsets.top + 0.5 }) { (_: Bool, top: Bool) in atTop = top }
        .frame(height: fixed ? nil : (natural > 0 ? min(natural, bodyMax) : bodyMax))
        .frame(maxHeight: fixed ? .infinity : nil)
        .simultaneousGesture(dismissDrag, including: atTop && !locked && detent.drags ? GestureMask.all : GestureMask.subviews)
    }

    @ViewBuilder private func footerLayer(_ f: AnyView?) -> some View {
        if let f {
            VStack(spacing: 0) {
                MBHairline()
                f
            }
            .padding(.bottom, bottomInset)
            .frame(maxWidth: .infinity)
            .background(paper ? MB.paper : palette.popupFill)
            .onGeometryChange(for: CGFloat.self, of: { (g: GeometryProxy) -> CGFloat in g.size.height }) { (h: CGFloat) in
                if abs(h - footerHeight) > 0.5 { footerHeight = h }
            }
        }
    }

    private var dismissDrag: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { (v: DragGesture.Value) in
                guard !locked, abs(v.translation.height) > abs(v.translation.width) else { return }
                drag = MBSheetDrag.offset(translation: v.translation.height)
                if v.translation.height > 110 {
                    if !crossed { crossed = true; MBHaptics.play(.detent) }
                } else {
                    crossed = false
                }
            }
            .onEnded { (v: DragGesture.Value) in
                crossed = false
                guard !locked else { return }
                if MBSheetDrag.dismisses(translation: v.translation.height, predictedEnd: v.predictedEndTranslation.height) {
                    MBHaptics.play(.close)
                    onClose()
                } else {
                    withAnimation(MBMotion.release) { drag = 0 }
                }
            }
    }
}

private struct MBSheetInk: ViewModifier {
    let paper: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if paper { content.mbPaperInk() } else { content }
    }
}

struct MBSheetFooterBar<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: MB.Space.s) { content() }
            .padding(MB.Space.page)
            .frame(maxWidth: .infinity)
    }
}

private struct MBSheetBool<Card: View>: ViewModifier {
    @Binding var isPresented: Bool
    var title: String
    var detent: MBSheetDetent
    var bleed: Bool
    var paper: Bool
    var onDismiss: (() -> Void)?
    @ViewBuilder var card: () -> Card

    func body(content: Content) -> some View {
        let flag: Binding<Bool> = $isPresented
        return content.modifier(MBPopupModifier(key: "sheet", priority: .panel, active: isPresented, draw: .drawer(title: title, detent: detent, bleed: bleed, paper: paper),
                                                    onClose: { flag.wrappedValue = false }, onDismiss: onDismiss, card: card))
    }
}

private struct MBSheetItem<Item: Identifiable, Card: View>: ViewModifier {
    @Binding var item: Item?
    var title: (Item) -> String
    var detent: MBSheetDetent
    var bleed: Bool
    var paper: Bool
    var onDismiss: (() -> Void)?
    @ViewBuilder var card: (Item) -> Card

    func body(content: Content) -> some View {
        let current: Item? = item
        let slot: Binding<Item?> = $item
        let build: (Item) -> Card = card
        return content.modifier(MBPopupModifier(key: current.map { (i: Item) -> String in "item-\(i.id)" } ?? "item", priority: .panel, active: current != nil,
                                                    draw: .drawer(title: current.map(title) ?? "", detent: detent, bleed: bleed, paper: paper),
                                                    onClose: { slot.wrappedValue = nil }, onDismiss: onDismiss,
                                                    card: { () -> AnyView in
                                                        if let i = current { return AnyView(build(i)) }
                                                        return AnyView(EmptyView())
                                                    }))
    }
}

extension View {
    func mbSheet<C: View>(isPresented: Binding<Bool>, title: String = "", detent: MBSheetDetent = .fit, bleed: Bool = false, paper: Bool = false,
                          onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View {
        modifier(MBSheetBool(isPresented: isPresented, title: title, detent: detent, bleed: bleed, paper: paper, onDismiss: onDismiss, card: content))
    }

    func mbSheet<Item: Identifiable, C: View>(item: Binding<Item?>, title: @escaping (Item) -> String = { _ in "" }, detent: MBSheetDetent = .fit, bleed: Bool = false, paper: Bool = false,
                                              onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> C) -> some View {
        modifier(MBSheetItem(item: item, title: title, detent: detent, bleed: bleed, paper: paper, onDismiss: onDismiss, card: content))
    }

    func mbSheetCross() -> some View {
        preference(key: MBSheetCrossKey.self, value: true)
    }

    func mbSheetTitle(_ title: String) -> some View {
        preference(key: MBSheetTitleKey.self, value: title)
    }

    func mbSheetFooter<F: View>(@ViewBuilder _ f: () -> F) -> some View {
        let built: F = f()
        return preference(key: MBSheetFooterKey.self, value: AnyView(MBSheetFooterBar { built }))
    }

    func mbSheetFooter<F: View>(when shown: Bool, @ViewBuilder _ f: () -> F) -> some View {
        let built: F = f()
        return preference(key: MBSheetFooterKey.self, value: shown ? AnyView(MBSheetFooterBar { built }) : nil)
    }

    func mbSheetLocked(_ locked: Bool = true) -> some View {
        preference(key: MBSheetLockKey.self, value: locked)
    }
}

struct MBTaskPage<Content: View>: View {
    var title: String
    var subtitle: String = ""
    @ViewBuilder var content: Content
    @State private var named = ""
    @State private var footerHeight: CGFloat = 0
    @Environment(\.mbPalette) private var palette

    var body: some View {
        MBScroll(lazy: false) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, footerHeight + MB.Space.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .onPreferenceChange(MBSheetTitleKey.self) { named = $0 }
        .overlayPreferenceValue(MBSheetFooterKey.self, alignment: .bottom) { (f: AnyView?) in
            if let f {
                VStack(spacing: 0) {
                    MBHairline()
                    f
                }
                .background(palette.ground)
                .onGeometryChange(for: CGFloat.self, of: { (g: GeometryProxy) -> CGFloat in g.size.height }) { (h: CGFloat) in footerHeight = h }
            } else {
                Color.clear.frame(height: 0).onAppear { footerHeight = 0 }
            }
        }
        .mbScreen(title: named.isEmpty ? title : named, subtitle: subtitle)
    }
}
