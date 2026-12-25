import SwiftUI

struct MBMoreLine: View {
    var detail: String
    private var id: String?
    private var action: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var type

    init(detail: String) { self.detail = detail }

    init(hint: String, id: String, action: @escaping () -> Void) {
        detail = hint
        self.id = id
        self.action = action
    }

    var body: some View {
        if let action, let id {
            Button { MBHaptics.play(.select); action() } label: { row }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier(id)
        } else {
            row
        }
    }

    private var row: some View {
        VStack(spacing: 0) {
            MBHairline()
            HStack(spacing: MB.Space.s) {
                if type.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) { title; line }
                    Spacer(minLength: MB.Space.s)
                } else {
                    title
                    Spacer(minLength: MB.Space.s)
                    line
                }
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
            }
            .padding(.vertical, MB.Space.m)
            .frame(minHeight: MB.Space.row)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var title: some View { Text("More").mbText(.name, color: MB.ink) }

    private var line: some View {
        Text(detail).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(type.isAccessibilitySize ? .leading : .trailing).fixedSize(horizontal: false, vertical: true)
    }
}

struct MBFact: Identifiable {
    var value: String
    var label: String
    var note: String? = nil
    var tone: Color = MB.inkBright
    var noteTone: Color = MB.inkSoft
    var id: String { label + value }
}

struct MBFacts: View {
    var facts: [MBFact]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if type.isAccessibilitySize {
            VStack(alignment: .leading, spacing: MB.Space.m) { ForEach(facts) { (f: MBFact) in one(f) } }
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .top, spacing: MB.Space.m) {
                ForEach(facts) { (f: MBFact) in one(f).frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
    }

    private func one(_ f: MBFact) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(f.value).mbText(.cardTitle, color: f.tone).lineLimit(1).minimumScaleFactor(0.6)
            Text(f.label).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if let note = f.note {
                Text(note).mbText(.caption, color: f.noteTone).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension EnvironmentValues {
    @Entry var mbFeedbackBelow = false
}
