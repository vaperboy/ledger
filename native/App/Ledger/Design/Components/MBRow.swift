import SwiftUI

struct MBRow<Leading: View, Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var chevron = false
    var isNew = false
    private let leading: Leading
    private let trailing: Trailing
    @Environment(\.isEnabled) private var isEnabled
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
        leading.frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if isNew { Circle().fill(MB.brassHi).frame(width: 6, height: 6) }
                Text(title).mbText(.name, color: MB.ink).lineLimit(2)
            }
            if let subtitle {
                Text(subtitle).mbText(.caption, color: MB.inkSoft).lineLimit(2)
            }
        }
    }

    @ViewBuilder private var chevronMark: some View {
        if chevron { MBIconView(.chevron, size: 14, color: MB.inkFaint) }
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
            .background(configuration.isPressed ? MB.well : Color.clear)
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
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
