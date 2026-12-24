import SwiftUI

struct InboxTextButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            Text(title)
                .mbText(.buttonL, color: MB.brass)
                .fixedSize()
                .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                .opacity(isEnabled ? 1 : 0.55)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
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
                .mbText(.button, color: isOn ? MB.brassInk : MB.ink)
                .fixedSize()
                .padding(.horizontal, MB.Space.l + MB.Space.xxs)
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
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) { content() }
                .padding(.horizontal, MB.Space.stageSide)
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

struct InboxTitleBar<Actions: View>: View {
    let title: String
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.s) {
                    MBAppBack(color: MB.brass)
                    Spacer(minLength: MB.Space.s)
                    actions()
                    MBAppTools(place: title)
                }
                VStack(alignment: .trailing, spacing: 0) {
                    HStack(spacing: MB.Space.s) {
                        MBAppBack(color: MB.brass)
                        Spacer(minLength: MB.Space.s)
                        MBAppTools(place: title)
                    }
                    HStack(spacing: MB.Space.page) { actions() }
                }
            }
            Text(title)
                .mbText(.storyTitle)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, MB.Space.stageSide)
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
        VStack(alignment: .leading, spacing: MB.Space.m) {
            InboxTitleBar(title: PhoneApp.inbox.title) {
                InboxTextButton(title: searching ? "Done" : "Search", action: onSearch)
                    .accessibilityIdentifier("inbox-search-toggle")
                InboxTextButton(title: "Read all", action: onReadAll)
                    .disabled(unread == 0)
                optionsButton
            }
            InboxChipStrip(label: "Inbox filter") {
                filterChip(.needsYou)
                filterChip(.all)
                filterChip(.handled)
                InboxChip(title: PhoneTab.news.title, identifier: "phone-tab-" + PhoneTab.news.title) { selection.tab = .news }
            }
        }
        .padding(.top, MB.Space.snug)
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
    }
}
