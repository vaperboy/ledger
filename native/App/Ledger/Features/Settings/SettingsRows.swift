import SwiftUI

enum SettingsRowMetrics {
    static let well: CGFloat = 30
    static let inset: CGFloat = well + MB.Space.l
    static let avatar: CGFloat = 58
}

struct SettingsGroup<Content: View>: View {
    var title: String = ""
    var inset: CGFloat = SettingsRowMetrics.inset
    @ViewBuilder var content: () -> Content
    @Environment(\.mbPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.snug) {
            if !title.isEmpty {
                Text(title).mbText(.caption, color: MB.inkSoft)
                    .padding(.horizontal, MB.Space.l)
                    .accessibilityAddTraits(.isHeader)
            }
            MBRowStack(inset: inset) { content() }
                .padding(.horizontal, MB.Space.l)
                .background(RoundedRectangle(cornerRadius: palette.look.radii.card, style: .continuous).fill(palette.surface))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SettingsIcon: View {
    let icon: MBIcon
    let tint: Color

    var body: some View {
        MBIconView(icon, size: MB.Icon.m, color: MB.glint)
            .frame(width: SettingsRowMetrics.well, height: SettingsRowMetrics.well)
            .background(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous).fill(tint))
            .accessibilityHidden(true)
    }
}

struct SettingsRow<Trailing: View>: View {
    var icon: MBIcon? = nil
    var tint: Color = MBSettingsTint.spending
    let title: String
    var detail: String = ""
    var chevron = false
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: MB.Space.l) {
            if let icon { SettingsIcon(icon: icon, tint: tint) }
            arranged
            if chevron { MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft).accessibilityHidden(true) }
        }
        .padding(.vertical, MB.Space.s)
        .frame(minHeight: MB.Space.touch + MB.Space.snug)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var arranged: some View {
        if type.isAccessibilitySize {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                words
                trailing()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: MB.Space.s) {
                words.frame(maxWidth: .infinity, alignment: .leading)
                trailing()
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
            if !detail.isEmpty { Text(detail).mbText(.caption).fixedSize(horizontal: false, vertical: true) }
        }
        .multilineTextAlignment(.leading)
    }
}

struct SettingsLinkRow: View {
    var icon: MBIcon? = nil
    var tint: Color = MBSettingsTint.spending
    let title: String
    var detail: String = ""
    var value: String = ""
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            SettingsRow(icon: icon, tint: tint, title: title, detail: detail, chevron: true) {
                if !value.isEmpty { Text(value).mbText(.body, color: MB.inkSoft) }
            }
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(identifier)
    }
}

struct SettingsSwitch: View {
    @Binding var isOn: Bool
    let label: String

    var body: some View {
        MBSwitch(isOn: $isOn, label: label)
            .environment(\.mbAccent, MBAccent(color: MBSettingsTint.on, ink: MB.glint, light: MBSettingsTint.on))
    }
}

struct SettingsTitle: View {
    let title: String
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Text(title)
            .font(MBFont.custom(size: 22, weight: 700, figure: false, relativeTo: .title2, type: type, family: palette.fonts.title))
            .foregroundStyle(palette.look.ink)
            .lineLimit(type.isAccessibilitySize ? 2 : 1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}
