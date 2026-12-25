import SwiftUI

struct MBRow<Leading: View, Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var chevron = false
    var isNew = false
    var subtitleMark: ClockMark? = nil
    var leadingSize = CGSize(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
    private let leading: Leading
    private let trailing: Trailing
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    @Environment(\.dynamicTypeSize) private var type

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

    var body: some View {
        arranged
            .padding(.vertical, MB.Space.m)
            .frame(minHeight: MB.Space.row)
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.45)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(chevron ? .isButton : [])
    }

    @ViewBuilder private var arranged: some View {
        if type.isAccessibilitySize {
            HStack(spacing: MB.Space.m) {
                leadingSlot
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    words
                    trailing
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                chevronMark
            }
        } else {
            HStack(spacing: MB.Space.m) {
                leadingSlot
                words
                Spacer(minLength: MB.Space.s)
                trailing
                chevronMark
            }
        }
    }

    private var leadingSlot: some View {
        leading.frame(width: leadingSize.width, height: leadingSize.height)
    }

    @ViewBuilder private var chevronMark: some View {
        if chevron { MBIconView(.chevron, size: 14, color: MB.inkFaint) }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if isNew { Circle().fill(palette.ink(MB.brassHi, accent)).frame(width: 6, height: 6) }
                Text(title).mbText(.name, color: MB.ink).lineLimit(type.isAccessibilitySize ? nil : 2)
            }
            if let subtitle {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                    if let subtitleMark { ClockMarkView(mark: subtitleMark) }
                    Text(subtitle).mbText(.caption, color: MB.inkSoft).lineLimit(type.isAccessibilitySize ? nil : 2)
                }
            }
        }
    }
}

extension MBRow {
    func subtitleClock(_ mark: ClockMark?) -> MBRow {
        var copy = self
        copy.subtitleMark = mark
        return copy
    }

    func leadingPicture(width: CGFloat = 56, height: CGFloat = 44) -> MBRow {
        var copy = self
        copy.leadingSize = CGSize(width: width, height: height)
        return copy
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
    static let slot: CGFloat = 30
    static let separatorInset: CGFloat = slot + MB.Space.m
}

struct MBRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(MBRowPressFill(pressed: configuration.isPressed))
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
            .mbPressSource(configuration.isPressed)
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
        let shape = RoundedRectangle(cornerRadius: palette.isPhone ? min(MBPhoneGlass.iconWellRadius, palette.look.radii.control) : MBPhoneGlass.iconWellRadius, style: .continuous)
        MBIconView(icon, size: MB.Icon.m, color: color)
            .frame(width: MBPhoneGlass.iconWellSize, height: MBPhoneGlass.iconWellSize)
            .background(shape.fill(palette.isPhone ? accent.color.opacity(MBPhoneGlass.iconWell) : palette.onPage(MB.well)))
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
