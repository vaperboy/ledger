import SwiftUI

/// The three button heights; the hit area is at least 44 in every size.
enum MBButtonSize {
    case large, regular, small

    var height: CGFloat {
        switch self {
        case .large: return 44
        case .regular: return 40
        case .small: return 32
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
        case .small: return 16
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
    case primary, secondary, negative, postpone, quiet

    func play() {
        switch self {
        case .primary: MBHaptics.play(.pressMain); MBSound.play(.tapMain)
        case .secondary, .negative, .postpone: MBHaptics.play(.press); MBSound.play(.tap)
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
            .opacity(isEnabled ? 1 : 0.3)
    }
}

private enum MBButtonKind {
    case main, secondary, negative, postpone, neutral

    var outline: Color {
        switch self {
        case .main, .secondary: return MB.brass
        case .negative: return MB.loss
        case .postpone: return MB.info
        case .neutral: return MB.ink.opacity(0.55)
        }
    }

    var outlineWidth: CGFloat { self == .main ? 1.5 : 1 }

    var tint: Color {
        switch self {
        case .main: return MB.buttonTint
        case .secondary: return MB.buttonTintSoft
        case .negative: return MB.loss.opacity(0.06)
        case .postpone: return MB.info.opacity(0.06)
        case .neutral: return MB.ink.opacity(0.04)
        }
    }

    var pressedTint: Color {
        switch self {
        case .main: return MB.brass.opacity(0.18)
        case .secondary: return MB.brass.opacity(0.12)
        case .negative: return MB.loss.opacity(0.12)
        case .postpone: return MB.info.opacity(0.12)
        case .neutral: return MB.ink.opacity(0.12)
        }
    }

    var text: Color {
        switch self {
        case .main, .secondary: return MB.brass
        case .negative: return MB.loss
        case .postpone: return MB.info
        case .neutral: return MB.ink
        }
    }
}

private struct OutlineBody: View {
    let configuration: ButtonStyleConfiguration
    let size: MBButtonSize
    let kind: MBButtonKind
    var textColor: Color? = nil
    var outlined = true
    @Environment(\.mbButtonLoading) private var loading

    var body: some View {
        let pressed = configuration.isPressed
        let color = textColor ?? kind.text
        ZStack {
            configuration.label
                .mbText(size.role, color: color)
                .lineLimit(1)
                .opacity(loading ? 0 : 1)
            if loading { MBLoadingDots(color: color) }
        }
        .padding(.horizontal, size.sidePadding)
        .frame(maxWidth: size == .large ? .infinity : nil, minHeight: size.height)
        .background {
            Capsule()
                .fill(Color.clear)
                .mbGlass(Capsule(), tint: pressed ? kind.pressedTint : kind.tint)
                .animation(.easeOut(duration: 0.09), value: pressed)
        }
        .overlay {
            if outlined {
                Capsule()
                    .strokeBorder(kind.outline, lineWidth: kind.outlineWidth)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityValue(loading ? "Working" : "")
    }
}

struct MBPrimaryButtonStyle: ButtonStyle {
    var size: MBButtonSize = .large

    func makeBody(configuration: Configuration) -> some View {
        OutlineBody(configuration: configuration, size: size, kind: .main)
            .modifier(MBButtonFeel(pressed: configuration.isPressed, feedback: .primary, scales: true))
    }
}

struct MBSecondaryButtonStyle: ButtonStyle {
    var size: MBButtonSize = .regular
    var onGold = false

    func makeBody(configuration: Configuration) -> some View {
        OutlineBody(configuration: configuration, size: size, kind: .secondary, textColor: onGold ? MB.brassPale : nil)
            .modifier(MBButtonFeel(pressed: configuration.isPressed, feedback: .secondary, scales: true))
    }
}

struct MBNegativeButtonStyle: ButtonStyle {
    var size: MBButtonSize = .regular

    func makeBody(configuration: Configuration) -> some View {
        OutlineBody(configuration: configuration, size: size, kind: .negative)
            .modifier(MBButtonFeel(pressed: configuration.isPressed, feedback: .negative, scales: true))
    }
}

struct MBPostponeButtonStyle: ButtonStyle {
    var size: MBButtonSize = .regular

    func makeBody(configuration: Configuration) -> some View {
        OutlineBody(configuration: configuration, size: size, kind: .postpone)
            .modifier(MBButtonFeel(pressed: configuration.isPressed, feedback: .postpone, scales: true))
    }
}

/// A text-only action such as Cancel or Later.
struct MBQuietButtonStyle: ButtonStyle {
    var role: ButtonRole? = nil
    var textOnly = false

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        Group {
            if textOnly {
                QuietLabel(label: configuration.label, color: role == .cancel ? MB.inkSoft : MB.brass)
                    .opacity(pressed ? 0.6 : 1)
            } else {
                OutlineBody(configuration: configuration, size: .regular, kind: .neutral)
            }
        }
        .modifier(MBButtonFeel(pressed: pressed, feedback: .quiet, scales: !textOnly))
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

/// A round icon button, 32 or 40 across inside a 44 hit area; `lit` outlines it in gold.
struct MBRoundButton: View {
    let icon: MBIcon
    let label: String
    var size: CGFloat = 40
    var lit = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if lit {
                    Circle().fill(MB.buttonTint)
                    Circle().strokeBorder(MB.brass, lineWidth: 1.5)
                } else {
                    Circle().fill(Color.clear).mbGlass(Circle())
                    Circle().strokeBorder(MB.hairStrong, lineWidth: MB.Stroke.hair)
                }
                MBIconView(icon, size: size >= 40 ? MB.Icon.m : MB.Icon.s, color: lit ? MB.brass : MB.ink)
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
            .opacity(isEnabled ? 1 : 0.3)
            .onChange(of: pressed) { old, new in
                guard old, !new, isEnabled else { return }
                MBHaptics.play(.tick)
                MBSound.play(.tap)
            }
    }
}
