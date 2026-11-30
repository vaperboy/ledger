import SwiftUI

/// The floating tab bar: a glass capsule with one brass pill that glides to the chosen tab.
struct MBTabBar: View {
    struct Item: Identifiable, Equatable {
        var id: String
        var title: String
        var icon: MBIcon?
        /// Path glyph drawn when `icon` is nil.
        var glyph: String = ""
        var badge: Int = 0
        var changeable: Bool = false
        var locked: Bool = false
    }

    static let height: CGFloat = 56

    let items: [Item]
    @Binding var selection: String
    var onReselect: (String) -> Void = { _ in }
    var onLongPress: (String) -> Void = { _ in }

    @Namespace private var ns
    @State private var longPressed: String?
    @Environment(\.mbMotion) private var motion

    init(items: [Item], selection: Binding<String>, onReselect: @escaping (String) -> Void = { _ in },
         onLongPress: @escaping (String) -> Void = { _ in }) {
        self.items = items
        _selection = selection
        self.onReselect = onReselect
        self.onLongPress = onLongPress
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                tab(item)
            }
        }
        .padding(5)
        .frame(height: Self.height)
        .background(Capsule().fill(Color.clear).mbGlass(Capsule()))
        .overlay {
            Capsule().strokeBorder(MB.cardEdge, lineWidth: MB.Stroke.hair).allowsHitTesting(false)
        }
        .overlay {
            Capsule()
                .strokeBorder(LinearGradient(colors: [MB.cardTopLight, .clear], startPoint: .topLeading, endPoint: .center),
                              lineWidth: MB.Stroke.hair)
                .padding(MB.Stroke.hair)
                .allowsHitTesting(false)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.s)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    @ViewBuilder private func tab(_ item: Item) -> some View {
        let on = item.id == selection
        let tint: Color = item.locked ? MB.inkFaint : (on ? MB.brass : MB.ink.opacity(0.66))
        Button {
            if longPressed == item.id { longPressed = nil; return }
            tap(item, selected: on)
        } label: {
            VStack(spacing: 3) {
                icon(item, selected: on, tint: tint)
                    .frame(width: 22, height: 22)
                    .overlay(alignment: .top) {
                        if item.badge > 0 && !item.locked {
                            MBBadge(count: item.badge).offset(x: 14, y: -2)
                        }
                    }
                Text(item.title)
                    .mbText(.micro, color: on ? MB.brass : MB.inkFaint)
                    .fontWeight(on ? .bold : .regular)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if on { pill }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(MBTabPressStyle())
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in
            longPressed = item.id
            MBHaptics.play(.select)
            onLongPress(item.id)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(400))
                longPressed = nil
            }
        }, including: item.changeable ? .all : .subviews)
        .coachAnchor(item.id == AppTab.custom.rawValue ? CoachStop.customTab : CoachStop.tabItem(item.id))
        .accessibilityLabel(item.title)
        .accessibilityValue(item.badge > 0 ? "\(item.badge) new" : "")
        .accessibilityHint(item.locked ? "Locked." : "")
        .accessibilityActions { if item.changeable { Button("Change destination") { onLongPress(item.id) } } }
        .accessibilityIdentifier("tab-\(item.title)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// The one selected capsule; it is the same view under every tab, so it glides between them.
    @ViewBuilder private var pill: some View {
        let shape = Capsule()
        let base = shape.fill(MB.selectedTop)
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [MB.cardTopLight, .clear], startPoint: .topLeading, endPoint: .center),
                                   lineWidth: MB.Stroke.hair)
            }
        if motion.reduceMotion {
            base.transition(.opacity)
        } else {
            base.matchedGeometryEffect(id: "tabPill", in: ns)
        }
    }

    @ViewBuilder private func icon(_ item: Item, selected: Bool, tint: Color) -> some View {
        if item.locked {
            MBIconView(.lock, size: 22, color: tint)
        } else if let icon = item.icon {
            ZStack {
                if selected, let name = icon.symbol {
                    Image(systemName: name + ".fill")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(tint.opacity(0.16))
                }
                MBIconView(icon, size: 22, color: tint)
            }
        } else {
            LedgerGlyph(glyph: item.glyph, size: 22, tint: tint)
        }
    }

    private func tap(_ item: Item, selected: Bool) {
        if item.locked {
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
        } else if selected {
            MBHaptics.play(.tick)
            onReselect(item.id)
        } else {
            MBHaptics.play(.select)
            MBSound.play(.select)
            withAnimation(MBMotion.pill) { selection = item.id }
        }
    }
}

private struct MBTabPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
    }
}
