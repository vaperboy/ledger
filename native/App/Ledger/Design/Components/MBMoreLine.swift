import SwiftUI

struct MBMoreLine: View {
    var detail: String
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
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
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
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
        Text(detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
    }
}

struct MBFeedbackRow: View {
    var place: String
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var model: FeedbackModel?
    private let access = FeedbackAccess.shared

    var body: some View {
        if let online, access.canSend {
            Button {
                model = FeedbackModel(service: online.service, device: FeedbackDevice.current(), screenshot: FeedbackScreenMemory.shared.take(), place: place)
            } label: {
                MBRow(title: "Send feedback", subtitle: "About this page", chevron: true)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("more-feedback")
            .mbFeedbackHost($model)
        }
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
