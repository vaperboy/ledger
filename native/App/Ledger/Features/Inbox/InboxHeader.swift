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
    var logo: MBArtKey? = nil
    var filled = true
    let action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.select)
            MBSound.play(.select)
            action()
        } label: {
            HStack(spacing: MB.Space.s) {
                if let logo {
                    MBArt(logo)
                        .frame(width: MB.Icon.l, height: MB.Icon.l)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
                        .accessibilityHidden(true)
                }
                Text(title).mbText(.buttonS, color: isOn ? MB.brassInk : MB.ink)
            }
                .fixedSize()
                .padding(.horizontal, MB.Space.l)
                .padding(.vertical, MB.Space.snug + MB.Space.xs)
                .frame(minHeight: MB.Space.touch)
                .background { if filled || !isOn { InboxChipFill(isOn: isOn).padding(.vertical, MB.Space.xs) } }
                .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct InboxChipFill: View {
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
    var centered: Bool = false
    @ViewBuilder var actions: () -> Actions
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            MBAppBack(color: MB.brass)
                .background { if centered { Circle().fill(palette.well) } }
            if !centered { heading.layoutPriority(1) }
            Spacer(minLength: MB.Space.xs)
            actions()
            if !centered { MBAppTools(place: title) }
        }
        .overlay { if centered { heading.padding(.horizontal, MB.Space.touch + MB.Space.s) } }
        .mbHeaderRow(inset: MB.Space.l)
    }

    private var heading: some View {
        Text(title)
            .mbText(.screenTitle)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityAddTraits(.isHeader)
    }
}

struct InboxHeader: View {
    @Binding var tab: InboxFilter
    let headline: String
    let line: String
    let waiting: Int
    let isFiltering: Bool
    let chips: [InboxFilterChip]
    let onShowAll: () -> Void
    let onFilter: () -> Void
    let onOptions: () -> Void

    @Environment(PhoneTabSelection.self) private var selection
    @Environment(\.mbPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            InboxTitleBar(title: PhoneApp.inbox.title, centered: true) { optionsButton }
            InboxOverviewLine(headline: headline, line: line)
                .padding(.horizontal, MB.Space.stageSide)
            controls
            if isFiltering && !chips.isEmpty { chipLine }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, MB.Space.s)
    }

    private var controls: some View {
        let large: Bool = type.isAccessibilitySize
        return Group {
            if large {
                InboxChipStrip(label: "Inbox filter", selected: "inbox-filter-" + tab.rawValue) {
                    segments
                    filterButton
                }
            } else {
                HStack(spacing: MB.Space.s) {
                    HStack(spacing: 0) { segments }
                        .mbTabHighlight(pages: InboxView.swipeTabs.map { "inbox-filter-" + $0.rawValue }, selected: "inbox-filter-" + tab.rawValue, progress: MBPageProgress.channel(InboxFilter.self)) {
                            Capsule().fill(MBInk(MB.brass)).padding(MB.Space.xs)
                        }
                        .frame(maxWidth: .infinity)
                        .background(Capsule().fill(palette.well))
                    filterButton
                }
                .padding(.horizontal, MB.Space.stageSide)
            }
        }
    }

    @ViewBuilder private var segments: some View {
        segment(InboxFilter.all.rawValue, on: tab == .all, id: "inbox-filter-" + InboxFilter.all.rawValue) { tab = .all }
        segment(waiting > 0 ? "\(InboxFilter.needsYou.rawValue) \(waiting)" : InboxFilter.needsYou.rawValue,
                on: tab == .needsYou, id: "inbox-filter-" + InboxFilter.needsYou.rawValue) { tab = .needsYou }
        segment(PhoneTab.news.title, on: false, id: "phone-tab-" + PhoneTab.news.title) { selection.tab = .news }
    }

    private func segment(_ title: String, on: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.select)
            MBSound.play(.select)
            withAnimation(MBMotion.pill) { action() }
        } label: {
            Text(title)
                .mbText(.buttonS, color: on ? MB.brassInk : MB.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, MB.Space.s)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .background { if on && type.isAccessibilitySize { Capsule().fill(MBInk(MB.brass)).padding(MB.Space.xs) } }
                .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(on ? .isSelected : [])
        .id(id)
        .mbTabMarked(id)
    }

    private var filterButton: some View {
        Button {
            MBHaptics.play(.tick)
            onFilter()
        } label: {
            HStack(spacing: MB.Space.xs) {
                MBIconView(.settings, size: MB.Icon.s, color: isFiltering ? MB.brass : MB.ink)
                Text("Filter").mbText(.buttonS, color: isFiltering ? MB.brass : MB.ink).fixedSize()
            }
            .padding(.horizontal, MB.Space.m)
            .frame(minHeight: MB.Space.touch)
            .background(Capsule().fill(palette.well))
            .overlay(Capsule().strokeBorder(isFiltering ? palette.look.accent : Color.clear, lineWidth: MB.Stroke.rim))
            .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityValue(isFiltering ? "On" : "")
        .accessibilityIdentifier("inbox-filter-button")
    }

    private var chipLine: some View {
        InboxChipStrip(label: "Filters in use") {
            ForEach(chips) { (c: InboxFilterChip) in
                InboxChip(title: c.title + "  \u{00D7}", identifier: "inbox-active-filter", action: c.clear)
            }
            InboxTextButton(title: "Show all", action: onShowAll)
        }
    }

    private var optionsButton: some View {
        Button {
            MBHaptics.play(.tick)
            onOptions()
        } label: {
            MBIconView(.more, size: MB.Icon.l, color: MB.brass)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .background(Circle().fill(palette.well))
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("Inbox options")
    }
}

struct InboxFilterChip: Identifiable {
    let id: String
    let title: String
    let clear: () -> Void
}
