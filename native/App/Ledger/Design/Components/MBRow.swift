import SwiftUI

struct MBRow<Leading: View, Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var chevron = false
    var isNew = false
    private let leading: Leading
    private let trailing: Trailing
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    init(
        title: String,
        subtitle: String? = nil,
        chevron: Bool = false,
        isNew: Bool = false,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.chevron = chevron
        self.isNew = isNew
        self.leading = leading()
        self.trailing = trailing()
    }

    @Environment(\.dynamicTypeSize) private var type

    private var stacks: Bool { palette.isPhone && type.isAccessibilitySize }

    var body: some View {
        HStack(spacing: MB.Space.m) {
            leading.frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
            if stacks {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    words
                    trailing
                }
                Spacer(minLength: 0)
            } else {
                words
                Spacer(minLength: MB.Space.s)
                trailing
            }
            if chevron { MBIconView(.chevron, size: 14, color: MB.inkFaint) }
        }
        .padding(.vertical, MB.Space.m)
        .frame(minHeight: MB.Space.row)
        .contentShape(Rectangle())
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chevron ? .isButton : [])
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if isNew { Circle().fill(palette.ink(MB.brassHi, accent)).frame(width: 6, height: 6) }
                Text(title).mbText(.name, color: MB.ink).lineLimit(stacks ? nil : 2)
            }
            if let subtitle {
                Text(subtitle).mbText(.caption, color: MB.inkSoft).lineLimit(stacks ? nil : 2)
            }
        }
    }
}

extension MBRow where Leading == EmptyView {
    init(title: String, subtitle: String? = nil, chevron: Bool = false, isNew: Bool = false, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: title, subtitle: subtitle, chevron: chevron, isNew: isNew, leading: { EmptyView() }, trailing: trailing)
    }
}

extension MBRow where Trailing == EmptyView {
    @_disfavoredOverload
    init(title: String, subtitle: String? = nil, chevron: Bool = false, isNew: Bool = false, @ViewBuilder leading: () -> Leading) {
        self.init(title: title, subtitle: subtitle, chevron: chevron, isNew: isNew, leading: leading, trailing: { EmptyView() })
    }
}

extension MBRow where Leading == EmptyView, Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, chevron: Bool = false, isNew: Bool = false) {
        self.init(title: title, subtitle: subtitle, chevron: chevron, isNew: isNew, leading: { EmptyView() }, trailing: { EmptyView() })
    }
}

enum MBRowMetrics {
    static let slot: CGFloat = 34
    static let separatorInset: CGFloat = slot + MB.Space.m
}

struct MBRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(MBRowPressFill(pressed: configuration.isPressed))
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
    }
}

private struct MBRowPressFill: ViewModifier {
    let pressed: Bool
    @Environment(\.mbPalette) private var palette

    func body(content: Content) -> some View {
        content.background(pressed ? palette.well : Color.clear)
    }
}

struct MBIconWell: View {
    let icon: MBIcon
    var color: Color = MB.brass
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MBPhoneGlass.iconWellRadius, style: .continuous)
        MBIconView(icon, size: MB.Icon.m, color: color)
            .frame(width: MBPhoneGlass.iconWellSize, height: MBPhoneGlass.iconWellSize)
            .background(shape.fill(palette.isPhone ? accent.color.opacity(MBPhoneGlass.iconWell) : MB.well))
    }
}

struct MBRowStack<Content: View>: View {
    var inset: CGFloat = MBRowMetrics.separatorInset
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { subviews in
                ForEach(subviews) { subview in
                    subview
                    if subview.id != subviews.last?.id {
                        MBHairline().padding(.leading, inset)
                    }
                }
            }
        }
    }
}
