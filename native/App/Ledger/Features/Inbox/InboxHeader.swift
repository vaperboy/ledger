import SwiftUI

struct InboxTextButton: View {
    let title: String
    var icon: MBIcon? = nil
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            label
                .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                .opacity(isEnabled ? 1 : 0.55)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(title)
        .accessibilityShowsLargeContentViewer { Text(title) }
    }

    @ViewBuilder private var label: some View {
        if type.isAccessibilitySize, let icon {
            MBIconView(icon, size: MB.Icon.l, color: MB.brass)
        } else {
            Text(title)
                .mbText(.button, color: MB.brass)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }
}

struct InboxChip: View {
    let title: String
    var isOn = false
    var identifier: String = ""
    let action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.select)
            MBSound.play(.select)
            action()
        } label: {
            Text(title)
                .mbText(.buttonS, color: isOn ? MB.brassInk : MB.ink)
                .fixedSize()
                .padding(.horizontal, MB.Space.l)
                .padding(.vertical, MB.Space.snug + MB.Space.xs)
                .frame(minHeight: MB.Space.touch)
                .background { InboxChipFill(isOn: isOn).padding(.vertical, MB.Space.xs) }
                .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct InboxChipFill: View {
    let isOn: Bool
    @Environment(\.mbPalette) private var palette

    var body: some View {
        if isOn {
            Capsule().fill(MBInk(MB.brass))
        } else {
            Capsule().fill(palette.well)
        }
    }
}

struct InboxChipStrip<Content: View>: View {
    var label: String
    var selected: String = ""
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollViewReader { (proxy: ScrollViewProxy) in
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) { content() }
                    .padding(.horizontal, MB.Space.stageSide)
            }
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo(selected) }
            .onChange(of: selected) { _, id in
                withAnimation(MBMotion.pill) { proxy.scrollTo(id) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

struct InboxTitleBar<Actions: View>: View {
    let title: String
    var titleBelow: Bool = false
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: MB.Space.xs) {
                MBAppBack(color: MB.brass)
                if !titleBelow { heading.layoutPriority(1) }
                Spacer(minLength: MB.Space.xs)
                actions()
                MBAppTools(place: title)
            }
            .mbHeaderRow(inset: MB.Space.l)
            if titleBelow { heading.padding(.horizontal, MB.Space.stageSide) }
        }
    }

    private var heading: some View {
        Text(title)
            .mbText(titleBelow ? .dashFigure : .screenTitle)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityAddTraits(.isHeader)
    }
}

struct InboxHeader: View {
    @Binding var tab: InboxFilter
    let waiting: Int
    let unread: Int
    let searching: Bool
    let onSearch: () -> Void
    let onReadAll: () -> Void
    let onOptions: () -> Void

    @Environment(PhoneTabSelection.self) private var selection

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            InboxTitleBar(title: PhoneApp.inbox.title, titleBelow: true) {
                InboxTextButton(title: searching ? "Done" : "Search", icon: searching ? .close : .search, action: onSearch)
                    .accessibilityIdentifier("inbox-search-toggle")
                InboxTextButton(title: "Read all", icon: .check, action: onReadAll)
                    .disabled(unread == 0)
                optionsButton
            }
            InboxChipStrip(label: "Inbox filter", selected: "inbox-filter-" + tab.rawValue) {
                filterChip(.needsYou)
                filterChip(.people)
                filterChip(.money)
                InboxChip(title: PhoneTab.news.title, identifier: "phone-tab-" + PhoneTab.news.title) { selection.tab = .news }
                filterChip(.all)
                filterChip(.handled)
            }
        }
        .padding(.bottom, MB.Space.s)
    }

    private var optionsButton: some View {
        Button {
            MBHaptics.play(.tick)
            onOptions()
        } label: {
            MBIconView(.settings, size: MB.Icon.l, color: MB.brass)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("Inbox options")
    }

    private func filterChip(_ f: InboxFilter) -> some View {
        let title: String = f == .needsYou && waiting > 0 ? "\(f.rawValue) \(waiting)" : f.rawValue
        return InboxChip(title: title, isOn: tab == f, identifier: "inbox-filter-" + f.rawValue) {
            withAnimation(MBMotion.pill) { tab = f }
        }
        .id("inbox-filter-" + f.rawValue)
    }
}
