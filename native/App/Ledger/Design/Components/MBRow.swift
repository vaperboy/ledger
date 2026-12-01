import SwiftUI

/// The single list row inside a card or sheet: leading slot, title and subtitle, trailing figure, and a chevron only when it pushes a screen.
struct MBRow<Leading: View, Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var chevron = false
    var isNew = false
    private let leading: Leading
    private let trailing: Trailing
    @Environment(\.isEnabled) private var isEnabled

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
        HStack(spacing: MB.Space.m) {
            leading.frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if isNew { Circle().fill(MB.brassHi).frame(width: 6, height: 6) }
                    Text(title).mbText(.name, color: MB.ink).lineLimit(2)
                }
                if let subtitle {
                    Text(subtitle).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
            }
            Spacer(minLength: MB.Space.s)
            trailing
            if chevron { MBIconView(.chevron, size: 14, color: MB.inkFaint) }
        }
        .padding(.vertical, MB.Space.m)
        .frame(minHeight: MB.Space.row)
        .contentShape(Rectangle())
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chevron ? .isButton : [])
    }
}

extension MBRow where Leading == EmptyView {
    init(title: String, subtitle: String? = nil, chevron: Bool = false, isNew: Bool = false, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: title, subtitle: subtitle, chevron: chevron, isNew: isNew, leading: { EmptyView() }, trailing: trailing)
    }
}

extension MBRow where Trailing == EmptyView {
    /// Disfavoured so an unlabeled trailing closure binds to the trailing slot.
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
    /// Width of the leading slot, used to inset the separators to the title.
    static let slot: CGFloat = 40
    static let separatorInset: CGFloat = slot + MB.Space.m
}

/// Pressed look for a row that is a button or link: a well behind it and a 1% shrink.
struct MBRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? MB.well : Color.clear)
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
    }
}

/// A vertical stack of rows with a hairline between neighbours, inset to the title's leading edge.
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
