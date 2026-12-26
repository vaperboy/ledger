import SwiftUI
import GameCore
import Countries

enum MBFullMoney {
    static func text(_ value: Double, _ currency: Currency) -> String {
        MBMoneyFormat.parts(value, currency: currency, signed: false, short: false).text
    }

    static func signed(_ value: Double, _ currency: Currency) -> String {
        (value < 0 ? "\u{2212}" : "+") + text(abs(value), currency)
    }
}

struct MBPageHead: View {
    var title: String
    var line: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.pageTitle, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("page-headline")
            if !line.isEmpty { Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MBPageFact: Identifiable {
    var id: String { label + value }
    var value: String
    var label: String
    var note: String = ""
    var noteTint: Color = MB.gain
}

struct MBFactRow: View {
    var facts: [MBPageFact]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.m))
        layout {
            ForEach(facts) { (f: MBPageFact) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(f.value).mbText(.cardTitle, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
                    Text(f.label).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    if !f.note.isEmpty { Text(f.note).mbText(.caption, color: f.noteTint).fixedSize(horizontal: false, vertical: true) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct MBPageRow: View {
    var icon: MBIcon
    var title: String
    var detail: String = ""
    var value: String = ""
    var danger: Bool = false
    var chevron: Bool = true
    var id: String
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            MBHairline()
            if let action {
                Button { MBHaptics.play(.select); action() } label: { content }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(id)
            } else {
                content
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(id)
            }
        }
    }

    private var content: some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(icon, size: MB.Icon.m, color: MB.brass).frame(width: MB.Icon.m + MB.Space.s)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.name, color: danger ? MB.loss : MB.ink)
                if !detail.isEmpty { Text(detail).mbText(.caption, color: MB.inkSoft) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            if !value.isEmpty {
                Text(value).mbText(.caption, color: danger ? MB.loss : MB.inkSoft).multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if chevron && action != nil { MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint) }
        }
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct MBMarkRow: View {
    enum Mark { case yes, no, waiting }
    var mark: Mark
    var title: String
    var detail: String = ""

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            MBIconView(mark == .yes ? .check : mark == .no ? .close : .hourglass, size: MB.Icon.s,
                       color: mark == .yes ? MB.gain : mark == .no ? MB.loss : MB.brass)
                .frame(width: MB.Icon.m + MB.Space.s)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.name, color: MB.ink)
                if !detail.isEmpty { Text(detail).mbText(.caption, color: MB.inkSoft) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, MB.Space.s)
        .accessibilityElement(children: .combine)
        .accessibilityLabel((mark == .yes ? "Good: " : mark == .no ? "Missing or bad: " : "Waiting: ") + title + ". " + detail)
    }
}

struct MBBigFigure: View {
    var value: String
    var caption: String
    var tint: Color = MB.ink

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.pageTitle, color: tint).lineLimit(1).minimumScaleFactor(0.5).monospacedDigit()
            Text(caption).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
