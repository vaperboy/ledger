import SwiftUI

/// The three button heights; the hit area is at least 44 in every size.
enum MBButtonSize {
    case large, regular, small

    var height: CGFloat {
        switch self {
        case .large: return 60
        case .regular: return 48
        case .small: return 36
        }
    }

    var role: MBTextRole {
        switch self {
        case .large: return .buttonL
        case .regular: return .button
        case .small: return .buttonS
        }
    }

    var sidePadding: CGFloat {
        switch self {
        case .large: return 24
        case .regular: return 20
        case .small: return 14
        }
    }
}

private struct MBButtonLoadingKey: EnvironmentKey { static let defaultValue = false }
private struct MBBlockedReasonKey: EnvironmentKey { static let defaultValue: String? = nil }

extension EnvironmentValues {
    /// True while a button's work is running: the label gives way to three pulsing dots.
    var mbButtonLoading: Bool {
        get { self[MBButtonLoadingKey.self] }
        set { self[MBButtonLoadingKey.self] = newValue }
    }

    fileprivate var mbBlockedReason: String? {
        get { self[MBBlockedReasonKey.self] }
        set { self[MBBlockedReasonKey.self] = newValue }
    }
}

extension View {
    /// Names why a button is disabled; a tap on it then refuses with a haptic and a sound.
    func mbBlockedReason(_ text: String?) -> some View {
        environment(\.mbBlockedReason, text)
    }
}

/// Three dots that pulse in turn; the loading look of every button.
struct MBLoadingDots: View {
    var color: Color

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                    .phaseAnimator([0.3, 1.0]) { dot, opacity in
                        dot.opacity(opacity)
                    } animation: { _ in
                        .easeInOut(duration: 0.45).delay(0.15 * Double(i))
                    }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Which feedback a released button plays.
@MainActor
private enum MBButtonFeedback {
    case primary, secondary, quiet

    func play() {
        switch self {
        case .primary: MBHaptics.play(.pressMain); MBSound.play(.tapMain)
        case .secondary: MBHaptics.play(.press); MBSound.play(.tap)
        case .quiet: MBHaptics.play(.tick); MBSound.play(.tap)
        }
    }
}

/// Press scale, feedback on release, the blocked-reason refusal and the 44 pt hit area shared by every style.
private struct MBButtonFeel: ViewModifier {
    let pressed: Bool
    let feedback: MBButtonFeedback
    let scales: Bool
    var onRelease: () -> Void = {}
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.mbBlockedReason) private var reason

    func body(content: Content) -> some View {
        content
            .scaleEffect(scales && pressed && isEnabled ? 0.97 : 1)
            .animation(pressed ? MBMotion.pressDown : MBMotion.release, value: pressed)
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
            .onChange(of: pressed) { old, new in
                guard old, !new, isEnabled else { return }
                feedback.play()
                onRelease()
            }
            .overlay {
                if !isEnabled, reason != nil {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            MBHaptics.play(.refuse)
                            MBSound.play(.refuse)
                        }
                        .accessibilityHidden(true)
                }
            }
            .opacity(isEnabled ? 1 : 0.45)
    }
}

private struct MBLabelBody: View {
    let label: ButtonStyleConfiguration.Label
    let size: MBButtonSize
    let color: Color
    @Environment(\.mbButtonLoading) private var loading

    var body: some View {
        ZStack {
            label
                .mbText(size.role, color: color)
                .lineLimit(1)
                .opacity(loading ? 0 : 1)
            if loading { MBLoadingDots(color: color) }
        }
        .padding(.horizontal, size.sidePadding)
        .frame(maxWidth: size == .large ? .infinity : nil, minHeight: size.height)
        .accessibilityValue(loading ? "Working" : "")
    }
}

/// The main action: a flat gold capsule that brightens under the finger and shines once on release.
struct MBPrimaryButtonStyle: ButtonStyle {
    var size: MBButtonSize = .regular

    func makeBody(configuration: Configuration) -> some View {
        MBPrimaryButtonBody(configuration: configuration, size: size)
    }
}

private struct MBPrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let size: MBButtonSize
    @State private var sheen: CGFloat = 0.25
    @State private var sheenOn = false
    @Environment(\.mbMotion) private var motion

    var body: some View {
        let pressed = configuration.isPressed
        MBLabelBody(label: configuration.label, size: size, color: MB.brassInk)
            .background {
                Capsule()
                    .fill(pressed ? MB.brassHi : MB.brass)
                    .animation(.easeOut(duration: 0.09), value: pressed)
                    .mbLift(size == .large ? .action : .card)
            }
            .overlay {
                GeometryReader { geo in
                    if sheenOn {
                        LinearGradient(colors: [.clear, MB.sheen, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.4)
                            .offset(x: geo.size.width * sheen - geo.size.width * 0.2)
                    }
                }
                .clipShape(Capsule())
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .modifier(MBButtonFeel(pressed: pressed, feedback: .primary, scales: true, onRelease: sweep))
    }

    private func sweep() {
        guard !motion.reduceMotion else { return }
        sheen = 0.25
        sheenOn = true
        withAnimation(.easeOut(duration: 0.45)) { sheen = 1.2 }
        Task {
            try? await Task.sleep(for: .milliseconds(480))
            sheenOn = false
            sheen = 0.25
        }
    }
}

/// Any other action: a glass capsule that lightens under the finger.
struct MBSecondaryButtonStyle: ButtonStyle {
    var size: MBButtonSize = .regular
    var onGold = false

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        MBLabelBody(label: configuration.label, size: size, color: onGold ? MB.brassPale : MB.ink)
            .background {
                if onGold {
                    Capsule().fill(MB.onGoldTop)
                } else {
                    Capsule().fill(Color.clear).mbGlass(Capsule())
                }
            }
            .overlay {
                Capsule().fill(Color(hex: 0xFFFFFF, opacity: pressed ? 0.06 : 0))
                    .animation(.easeOut(duration: 0.09), value: pressed)
                    .allowsHitTesting(false)
            }
            .overlay {
                if !onGold { Capsule().strokeBorder(MB.cardEdge, lineWidth: MB.Stroke.hair).allowsHitTesting(false) }
            }
            .modifier(MBButtonFeel(pressed: pressed, feedback: .secondary, scales: true))
    }
}

/// A text-only action such as Cancel or Later.
struct MBQuietButtonStyle: ButtonStyle {
    var role: ButtonRole? = nil

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        QuietLabel(label: configuration.label, color: role == .cancel ? MB.inkSoft : MB.brass)
            .opacity(pressed ? 0.6 : 1)
            .modifier(MBButtonFeel(pressed: pressed, feedback: .quiet, scales: false))
    }
}

private struct QuietLabel: View {
    let label: ButtonStyleConfiguration.Label
    let color: Color
    @Environment(\.mbButtonLoading) private var loading

    var body: some View {
        ZStack {
            label.mbText(.button, color: color).lineLimit(1).opacity(loading ? 0 : 1)
            if loading { MBLoadingDots(color: color) }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: MB.Space.touch)
        .accessibilityValue(loading ? "Working" : "")
    }
}

/// The press response for a whole tappable card: a small shrink and a tick on release.
struct MBPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(MBPressOnly(pressed: configuration.isPressed))
    }
}

private struct MBPressOnly: ViewModifier {
    let pressed: Bool
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .scaleEffect(pressed ? 0.97 : 1)
            .animation(pressed ? MBMotion.pressDown : MBMotion.release, value: pressed)
            .onChange(of: pressed) { old, new in
                if old, !new, isEnabled { MBHaptics.play(.tick) }
            }
    }
}

/// A round icon button, 30 or 44 across inside a 44 hit area; `lit` makes it flat gold.
struct MBRoundButton: View {
    let icon: MBIcon
    let label: String
    var size: CGFloat = 44
    var lit = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if lit {
                    Circle().fill(MB.litBrass)
                } else {
                    Circle().fill(Color.clear).mbGlass(Circle())
                    Circle().strokeBorder(MB.hairStrong, lineWidth: MB.Stroke.hair)
                }
                MBIconView(icon, size: size >= 44 ? 18 : 13, color: lit ? MB.brassInk : MB.ink)
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(MBRoundStyle())
        .accessibilityLabel(label)
    }
}

private struct MBRoundStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .scaleEffect(pressed ? 0.94 : 1)
            .animation(pressed ? MBMotion.pressDown : MBMotion.release, value: pressed)
            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
            .modifier(MBRoundFeedback(pressed: pressed))
    }
}

private struct MBRoundFeedback: ViewModifier {
    let pressed: Bool
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .opacity(isEnabled ? 1 : 0.45)
            .onChange(of: pressed) { old, new in
                guard old, !new, isEnabled else { return }
                MBHaptics.play(.tick)
                MBSound.play(.tap)
            }
    }
}
