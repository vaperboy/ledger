import SwiftUI
import UIKit

enum PopupCategory: Equatable, CaseIterable {
    case compact
    case medium
    case detail
}

enum PopupTone: Equatable, CaseIterable {
    case neutral
    case success
    case danger
    case warning
    case info
    case investment
    case prestige

    var color: Color {
        switch self {
        case .neutral: return Color(white: 0.82)
        case .success: return Theme.gain
        case .danger: return Color(red: 0.93, green: 0.36, blue: 0.40)
        case .warning: return Theme.warn
        case .info: return Color(red: 0.45, green: 0.64, blue: 0.98)
        case .investment: return Theme.accent
        case .prestige: return Color(red: 0.70, green: 0.55, blue: 0.98)
        }
    }

    var glow: Double { self == .neutral ? 0.10 : 0.30 }

    init(variant: PopupVariant) {
        switch variant {
        case .alert, .destructive: self = .danger
        case .expensive, .reward: self = .investment
        case .report: self = .info
        case .standard: self = .neutral
        }
    }
}

enum PopupLayout {
    static let radius: CGFloat = 28
    static let inset: CGFloat = 20
    static let screenMargin: CGFloat = 16
    /// Space between the title row and the first line of content.
    static let topGap: CGFloat = Theme.Space.s

    static func maxHeight(_ c: PopupCategory, screenHeight: CGFloat) -> CGFloat {
        switch c {
        case .compact: return screenHeight * 0.6
        case .medium: return screenHeight * 0.7
        case .detail: return screenHeight * 0.92
        }
    }

    static func maxCardWidth(_ c: PopupCategory) -> CGFloat {
        switch c {
        case .compact: return 340
        case .medium: return 440
        case .detail: return 600
        }
    }

    static func cardWidth(_ c: PopupCategory, screenWidth: CGFloat) -> CGFloat {
        min(maxCardWidth(c), screenWidth - 2 * screenMargin)
    }

    static func category(for size: CenterSheetSize) -> PopupCategory {
        size.isTall ? .detail : .medium
    }
}

private struct PopupToneKey: EnvironmentKey { static let defaultValue: PopupTone = .neutral }
private struct PopupCategoryKey: EnvironmentKey { static let defaultValue: PopupCategory? = nil }

extension EnvironmentValues {
    var popupTone: PopupTone {
        get { self[PopupToneKey.self] }
        set { self[PopupToneKey.self] = newValue }
    }
    var popupCategory: PopupCategory? {
        get { self[PopupCategoryKey.self] }
        set { self[PopupCategoryKey.self] = newValue }
    }
}

/// The popup card: an opaque tinted fill with a soft glow at the top and a thin edge.
/// No material, Liquid Glass or shadow, so popups open without a heavy first frame.
struct PopupGlass: ViewModifier {
    var tone: PopupTone
    var light: Bool
    var radius: CGFloat = PopupLayout.radius

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape: RoundedRectangle = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let base: Color = light ? Color(white: 0.97) : Color(red: 0.09, green: 0.095, blue: 0.105)
        let edgeTop: Color = Color.white.opacity(light ? 0.7 : 0.18)
        let edgeBottom: Color = Color.white.opacity(light ? 0.3 : 0.05)
        return content
            .background {
                ZStack {
                    shape.fill(base)
                    shape.fill(RadialGradient(colors: [tone.color.opacity(light ? tone.glow * 0.5 : tone.glow * 0.8), Color.clear],
                                              center: .top, startRadius: 0, endRadius: 340))
                }
            }
            .clipShape(shape)
            .overlay {
                if reduceTransparency {
                    shape.strokeBorder(Color.primary.opacity(0.25), lineWidth: 1)
                } else {
                    shape.strokeBorder(LinearGradient(colors: [edgeTop, edgeBottom], startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
                }
            }
    }
}

struct PopupIconRing: View {
    var systemName: String
    var tone: PopupTone

    var body: some View {
        ZStack {
            Circle().fill(tone.color.opacity(0.12))
            Circle().strokeBorder(tone.color.opacity(0.35), lineWidth: 1)
            // "art:<name>" shows a picture from the art folder, such as the chest of the box being bought.
            glyph
        }
        .frame(width: 72, height: 72)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var glyph: some View {
        #if canImport(UIKit)
        if systemName.hasPrefix("art:") {
            ArtLoaded(source: StoreArt.source(String(systemName.dropFirst(4))), size: CGSize(width: 72, height: 72)) { phase in
                switch phase {
                case .image(let picture): picture.resizable().scaledToFit().padding(6)
                case .loading: ArtPlaceholder(shape: .rounded(0.22)).frame(width: 72, height: 72)
                case .missing: symbol("shippingbox")
                }
            }
        } else {
            symbol(systemName)
        }
        #else
        symbol(systemName.hasPrefix("art:") ? "shippingbox" : systemName)
        #endif
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 28, weight: .semibold)).foregroundStyle(tone.color)
    }
}

extension PopupTone {
    var defaultSymbol: String {
        switch self {
        case .neutral: return "questionmark"
        case .success: return "checkmark"
        case .danger: return "exclamationmark.triangle"
        case .warning: return "exclamationmark"
        case .info: return "info"
        case .investment: return "sparkles"
        case .prestige: return "crown"
        }
    }
}

struct PopupPrimaryCapsuleStyle: ButtonStyle {
    var tone: PopupTone
    var light = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = RoundedRectangle(cornerRadius: LedgerButtonMetrics.radius, style: .continuous)
        let pressed: Bool = configuration.isPressed && isEnabled
        let fill: Color = tone == .neutral ? (light ? Color.black.opacity(0.88) : Color.white) : tone.color
        let ink: Color = tone == .neutral ? (light ? Color.white : Color.black) : Color.black.opacity(0.88)
        return configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, minHeight: LedgerButtonMetrics.regularHeight)
            .background(shape.fill(fill))
            .overlay(shape.fill(Color.white.opacity(pressed ? 0.18 : 0)))
            .opacity(isEnabled ? 1 : 0.4)
            .modifier(MBPressEffect(pressed: pressed))
            .contentShape(shape)
            .onChange(of: configuration.isPressed) { old, new in
                guard old, !new, isEnabled else { return }
                MBHaptics.play(.pressMain)
                MBSound.play(.tapMain)
            }
    }
}

struct PopupTextActionStyle: ButtonStyle {
    var tint: Color
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
            .modifier(MBPressEffect(pressed: configuration.isPressed))
            .onChange(of: configuration.isPressed) { old, new in
                guard old, !new, isEnabled else { return }
                MBHaptics.play(.tick)
                MBSound.play(.tap)
            }
    }
}

struct HoldToConfirmButton: View {
    var title: String
    var tint: Color = PopupTone.danger.color
    var duration: Double = 1.1
    var identifier = "confirm-go"
    var action: () -> Void

    var body: some View {
        MBHoldButton(title: "Hold to \(title)", doneTitle: "Done", tone: .danger, duration: duration, identifier: identifier, action: action)
    }
}
