import SwiftUI

enum MBButtonSize {
    case large, compact

    static let regular = MBButtonSize.compact
    static let small = MBButtonSize.compact

    var height: CGFloat {
        switch self {
        case .large: return 40
        case .compact: return 30
        }
    }

    var role: MBTextRole {
        switch self {
        case .large: return .buttonL
        case .compact: return .button
        }
    }

    var sidePadding: CGFloat {
        switch self {
        case .large: return 18
        case .compact: return 12
        }
    }

    var touchInset: CGFloat { max(0, (MB.Space.touch - height) / 2) }
}

private struct MBButtonLoadingKey: EnvironmentKey { static let defaultValue = false }
private struct MBButtonWrapsKey: EnvironmentKey { static let defaultValue = false }
private struct MBBlockedReasonKey: EnvironmentKey { static let defaultValue: String? = nil }

extension EnvironmentValues {
    var mbButtonLoading: Bool {
        get { self[MBButtonLoadingKey.self] }
        set { self[MBButtonLoadingKey.self] = newValue }
    }

    var mbButtonWraps: Bool {
        get { self[MBButtonWrapsKey.self] }
        set { self[MBButtonWrapsKey.self] = newValue }
    }

    fileprivate var mbBlockedReason: String? {
        get { self[MBBlockedReasonKey.self] }
        set { self[MBBlockedReasonKey.self] = newValue }
    }
}

extension View {
    func mbBlockedReason(_ text: String?) -> some View {
        environment(\.mbBlockedReason, text)
    }
}

struct MBLoadingDots: View {
    var color: Color
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { i in
                if MBAmbient.shared.loops {
                    let pulse = MBMotion.timed(.easeInOut, MBMotion.medium).delay(MBMotion.quick * Double(i))
                    Circle()
                        .fill(palette.ink(color, accent))
                        .frame(width: 6, height: 6)
                        .phaseAnimator([0.3, 1.0]) { dot, opacity in
                            dot.opacity(opacity)
                        } animation: { _ in
                            pulse
                        }
                } else {
                    Circle()
                        .fill(palette.ink(color, accent))
                        .frame(width: 6, height: 6)
                        .opacity(i == 1 ? 1 : 0.5)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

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

private struct MBButtonFeel: ViewModifier {
    let pressed: Bool
    let feedback: MBButtonFeedback
    let scales: Bool
    var touchInset: CGFloat = 4
    var onRelease: () -> Void = {}
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.mbBlockedReason) private var reason

    func body(content: Content) -> some View {
        content
            .modifier(MBPressEffect(pressed: scales && pressed && isEnabled))
            .padding(.vertical, touchInset)
            .contentShape(Rectangle())
            .padding(.vertical, -touchInset)
            .mbPressSource(pressed, radius: MB.Radius.stage)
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

    var glassAccent: Color {
        switch self {
        case .main: return MB.brass
        case .secondary: return MB.brass
        case .negative: return MB.loss
        case .postpone: return MB.info
        case .neutral: return MB.ink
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
    var breathes = false
    @Environment(\.mbButtonLoading) private var loading
    @Environment(\.mbButtonWraps) private var wraps
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.mbPaper) private var paper
    @Environment(\.mbArea) private var area
    @Environment(\.mbScreenBackground) private var wallpaper
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        if palette.isPhone { phone } else if let player = palette.player { dressed(player) } else if paper && kind == .main && isEnabled { solid } else { outline }
    }

    private func dressed(_ player: PlayerLook) -> some View {
        let pressed = configuration.isPressed
        let filled = kind == .main && isEnabled
        let color: Color = !isEnabled ? player.soft : (filled ? player.buttonInk : palette.onPage(textColor ?? kind.text))
        return ZStack {
            configuration.label
                .mbText(size.role, color: color)
                .lineLimit(wraps ? nil : 1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: wraps)
                .opacity(loading ? 0 : 1)
            if loading { MBLoadingDots(color: color) }
        }
        .padding(.horizontal, size.sidePadding)
        .padding(.vertical, wraps ? MB.Space.s : 0)
        .frame(maxWidth: size == .large ? .infinity : nil, minHeight: size.height)
        .background(Capsule().fill(filled ? player.button : player.tile).opacity(pressed ? MBPhoneGlass.pressed : 1))
        .overlay { if !filled { Capsule().strokeBorder(player.line, lineWidth: MB.Stroke.hair).allowsHitTesting(false) } }
        .accessibilityValue(loading ? "Working" : "")
    }

    private var phone: some View {
        let pressed = configuration.isPressed
        let filled = kind == .main && isEnabled
        let height: CGFloat = size == .large ? MBPhoneGlass.largeButtonHeight : size.height
        let shape = RoundedRectangle(cornerRadius: Self.corner(palette.look.radii.button, height: height), style: Self.isPill(palette.look.radii.button, height: height) ? .circular : .continuous)
        let color: Color = !isEnabled ? palette.look.inkSoft : (filled ? accent.ink : phoneText)
        return ZStack {
            configuration.label
                .mbText(size.role, color: color)
                .mbOneLine()
                .multilineTextAlignment(.center)
                .opacity(loading ? 0 : 1)
            if loading { MBLoadingDots(color: color) }
        }
        .padding(.horizontal, size.sidePadding)
        .padding(.vertical, MB.Space.xs)
        .frame(maxWidth: size == .large ? .infinity : nil, minHeight: size == .large ? MBPhoneGlass.largeButtonHeight : size.height)
        .background(shape.fill(filled ? accent.color : palette.surface).opacity(pressed ? MBPhoneGlass.pressed : 1))
        .overlay { if !filled { shape.strokeBorder(palette.edge, lineWidth: MB.Stroke.hair).allowsHitTesting(false) } }
        .accessibilityValue(loading ? "Working" : "")
    }

    static func isPill(_ radius: CGFloat, height: CGFloat) -> Bool { radius * 2 >= height }

    static func corner(_ radius: CGFloat, height: CGFloat) -> CGFloat { min(radius, height / 2) }

    private var phoneText: Color {
        switch kind {
        case .main, .secondary: return accent.color
        case .negative: return palette.look.loss
        case .postpone: return accent.color
        case .neutral: return palette.look.ink
        }
    }

    private var solid: some View {
        let pressed = configuration.isPressed
        return ZStack {
            configuration.label
                .mbText(size.role, color: MB.paperOnButton)
                .lineLimit(wraps ? nil : 1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: wraps)
                .opacity(loading ? 0 : 1)
            if loading { MBLoadingDots(color: MB.paperOnButton) }
        }
        .padding(.horizontal, size.sidePadding)
        .padding(.vertical, wraps ? MB.Space.s : 0)
        .frame(maxWidth: size == .large ? .infinity : nil, minHeight: size.height)
        .background {
            MBPaperButtonGlassSurface(shape: Capsule(), color: area.paperButton, pressed: pressed)
                .animation(MBMotion.pressDown, value: pressed)
        }
        .accessibilityValue(loading ? "Working" : "")
    }

    private var outline: some View {
        let pressed = configuration.isPressed
        let onGlass = !paper && isEnabled
        let color = isEnabled ? (onGlass ? MB.inkBright : (textColor ?? kind.text)) : MB.inkFaint
        return ZStack {
            configuration.label
                .mbText(size.role, color: color)
                .fontWeight(onGlass ? .bold : nil)
                .shadow(color: MB.ground.opacity(onGlass ? 0.45 : 0), radius: 2, y: 1)
                .lineLimit(wraps ? nil : 1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: wraps)
                .opacity(loading ? 0 : 1)
            if loading { MBLoadingDots(color: color) }
        }
        .padding(.horizontal, size.sidePadding)
        .padding(.vertical, wraps ? MB.Space.s : 0)
        .frame(maxWidth: size == .large ? .infinity : nil, minHeight: size.height)
        .background {
            Group {
                if paper {
                    Capsule().fill(Color.clear).mbGlass(Capsule(), tint: isEnabled ? (pressed ? kind.pressedTint : kind.tint) : nil)
                } else {
                    MBButtonGlassSurface(shape: Capsule(), tint: MBGlassTint.color(for: wallpaper?.id), accent: isEnabled ? kind.glassAccent : .clear, pressed: pressed)
                        .opacity(isEnabled ? 1 : 0.55)
                }
            }
            .animation(MBMotion.pressDown, value: pressed)
        }
        .overlay {
            if outlined, paper || kind == .main {
                Capsule()
                    .strokeBorder(MBInk(isEnabled ? kind.outline : MB.hairStrong), lineWidth: kind.outlineWidth)
                    .mbBreathe(opacity: 0.85...1.0, enabled: breathes && !pressed && isEnabled)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityValue(loading ? "Working" : "")
    }
}

struct MBPrimaryButtonStyle: ButtonStyle {
    var size: MBButtonSize = .large

    func makeBody(configuration: Configuration) -> some View {
        OutlineBody(configuration: configuration, size: size, kind: .main, breathes: size == .large)
            .modifier(MBButtonFeel(pressed: configuration.isPressed, feedback: .primary, scales: true, touchInset: size.touchInset))
    }
}

struct MBGoldButtonStyle: ButtonStyle {
    var height: CGFloat = MB.Space.touch
    var pill = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .mbText(.buttonL, color: MB.brassInk)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, MB.Space.xl)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: height)
            .modifier(MBGoldFill(pill: pill))
            .modifier(MBButtonFeel(pressed: configuration.isPressed, feedback: .primary, scales: true, touchInset: 0))
    }
}

private struct MBGoldFill: ViewModifier {
    var pill = false
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    func body(content: Content) -> some View {
        content.background(RoundedRectangle(cornerRadius: pill ? MB.Space.xxl : (palette.isPhone ? palette.look.radii.button : MB.Radius.control), style: .continuous).fill(palette.ink(MB.brass, accent)))
    }
}

struct MBSecondaryButtonStyle: ButtonStyle {
    var size: MBButtonSize = .compact
    var onGold = false

    func makeBody(configuration: Configuration) -> some View {
        OutlineBody(configuration: configuration, size: size, kind: .secondary, textColor: onGold ? MB.brassPale : nil)
            .modifier(MBButtonFeel(pressed: configuration.isPressed, feedback: .secondary, scales: true, touchInset: size.touchInset))
    }
}

struct MBNegativeButtonStyle: ButtonStyle {
    var size: MBButtonSize = .compact

    func makeBody(configuration: Configuration) -> some View {
        OutlineBody(configuration: configuration, size: size, kind: .negative)
            .modifier(MBButtonFeel(pressed: configuration.isPressed, feedback: .negative, scales: true, touchInset: size.touchInset))
    }
}

struct MBPostponeButtonStyle: ButtonStyle {
    var size: MBButtonSize = .compact

    func makeBody(configuration: Configuration) -> some View {
        OutlineBody(configuration: configuration, size: size, kind: .postpone)
            .modifier(MBButtonFeel(pressed: configuration.isPressed, feedback: .postpone, scales: true, touchInset: size.touchInset))
    }
}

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
                OutlineBody(configuration: configuration, size: .compact, kind: .neutral)
            }
        }
        .modifier(MBButtonFeel(pressed: pressed, feedback: .quiet, scales: !textOnly, touchInset: textOnly ? 0 : MBButtonSize.compact.touchInset))
    }
}

private struct QuietLabel: View {
    let label: ButtonStyleConfiguration.Label
    let color: Color
    @Environment(\.mbButtonLoading) private var loading
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        ZStack {
            label.mbText(.button, color: isEnabled ? color : MB.inkFaint).lineLimit(1).minimumScaleFactor(0.7).opacity(loading ? 0 : 1)
            if loading { MBLoadingDots(color: color) }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: MB.Space.touch)
        .accessibilityValue(loading ? "Working" : "")
    }
}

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
            .modifier(MBPressEffect(pressed: pressed))
            .mbPressSource(pressed)
            .onChange(of: pressed) { old, new in
                if old, !new, isEnabled { MBHaptics.play(.tick) }
            }
    }
}

struct MBRoundButton: View {
    let icon: MBIcon
    let label: String
    var size: CGFloat = 40
    var lit = false
    let action: () -> Void
    @Environment(\.mbScreenBackground) private var wallpaper
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        if palette.isPhone { phone } else { game }
    }

    private var phone: some View {
        let shape = RoundedRectangle(cornerRadius: palette.look.radii.button, style: .continuous)
        return Button(action: action) {
            ZStack {
                shape.fill(lit ? accent.color.opacity(MBPhoneGlass.selected) : palette.surface)
                shape.strokeBorder(lit ? accent.color : palette.edge, lineWidth: MB.Stroke.hair)
                MBIconView(icon, size: MB.Icon.m, color: lit ? accent.color : palette.look.ink)
            }
            .frame(width: MBPhoneGlass.iconWellSize, height: MBPhoneGlass.iconWellSize)
            .frame(width: MB.Space.touch, height: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBTouchPressStyle(scale: 0.94))
        .accessibilityLabel(label)
    }

    private var game: some View {
        Button(action: action) {
            ZStack {
                if lit {
                    Circle().fill(MBPageInk(MB.buttonTint))
                    Circle().strokeBorder(MBInk(MB.brass), lineWidth: 1.5)
                } else if let player = palette.player {
                    Circle().fill(player.tile)
                    Circle().strokeBorder(player.line, lineWidth: MB.Stroke.hair)
                } else {
                    MBButtonGlassSurface(shape: Circle(), tint: MBGlassTint.color(for: wallpaper?.id))
                }
                MBIconView(icon, size: size >= 40 ? MB.Icon.m : MB.Icon.s, color: lit ? MB.brass : MB.ink)
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(MBTouchPressStyle(scale: 0.94))
        .accessibilityLabel(label)
    }
}

struct MBScalePressStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
            .mbPressSource(configuration.isPressed)
    }
}

struct MBTouchPressStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .scaleEffect(pressed ? scale : 1)
            .animation(pressed ? MBMotion.pressDown : MBMotion.release, value: pressed)
            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
            .modifier(MBTouchFeedback(pressed: pressed))
            .mbPressSource(pressed, radius: MB.Radius.control)
    }
}

private struct MBTouchFeedback: ViewModifier {
    let pressed: Bool
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .opacity(isEnabled ? 1 : 0.4)
            .onChange(of: pressed) { old, new in
                guard old, !new, isEnabled else { return }
                MBHaptics.play(.tick)
                MBSound.play(.tap)
            }
    }
}
