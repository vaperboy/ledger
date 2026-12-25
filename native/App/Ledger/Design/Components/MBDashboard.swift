import SwiftUI

struct MBShortcut: Identifiable {
    var id: String
    var title: String
    var icon: MBIcon
    var action: () -> Void
}

struct MBMeterRow: View {
    let title: String
    let value: String
    var detail: String = ""
    var note: String = ""
    let fraction: Double
    var tint: Color = MB.brass

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.snug) {
            line(Text(title).mbText(.bodyStrong), Text(value).mbText(.rowFigure))
            if !detail.isEmpty || !note.isEmpty {
                line(Text(detail).mbText(.caption, color: MB.inkSoft), Text(note).mbText(.caption, color: MB.inkSoft))
            }
            MBProgressBar(fraction: fraction, tint: tint)
        }
        .padding(.vertical, MB.Space.snug)
        .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func line<Leading: View, Trailing: View>(_ leading: Leading, _ trailing: Trailing) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                leading
                Spacer(minLength: MB.Space.s)
                trailing
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                leading.fixedSize(horizontal: false, vertical: true)
                trailing.fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct MBPhotoTag: View {
    let text: String
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Text(text)
            .mbText(.micro, color: MB.brass)
            .padding(.horizontal, MB.Space.s)
            .padding(.vertical, MB.Space.xs)
            .background(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).fill(palette.ground.opacity(MBPhoneGlass.tagSurface)))
    }
}

struct MBStep: Identifiable, Equatable, Sendable {
    var title: String
    var detail: String
    var isDone: Bool
    var id: String { title }
}

struct MBStepTrack: View {
    let steps: [MBStep]
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { (i: Int, step: MBStep) in
                row(step, next: i + 1 < steps.count ? steps[i + 1] : nil)
            }
        }
    }

    private var tint: Color { palette.ink(MB.brassHi, accent) }

    private func row(_ step: MBStep, next: MBStep?) -> some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            VStack(spacing: 0) {
                marker(step)
                if let next {
                    Rectangle()
                        .fill(next.isDone ? tint : palette.track)
                        .frame(width: MBPhoneGlass.trackLine)
                        .frame(maxHeight: .infinity)
                }
            }
            words(step)
        }
        .frame(minHeight: MBPhoneGlass.stepHeight, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(step.title), \(step.detail)")
        .accessibilityValue(step.isDone ? "Done" : "Not yet")
    }

    private func marker(_ step: MBStep) -> some View {
        ZStack {
            if step.isDone {
                Circle().fill(tint)
                MBIconView(.check, size: MB.Icon.s, color: accent.ink)
            } else {
                Circle().strokeBorder(palette.look.inkSoft.opacity(MBPhoneGlass.cross), lineWidth: MBPhoneGlass.trackLine)
            }
        }
        .frame(width: MBPhoneGlass.stepDot, height: MBPhoneGlass.stepDot)
    }

    @ViewBuilder private func words(_ step: MBStep) -> some View {
        let title = Text(step.title).mbText(.body, color: step.isDone ? MB.ink : MB.inkSoft)
        let detail = Text(step.detail).mbText(.caption, color: MB.inkSoft)
        if type.isAccessibilitySize {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                title
                detail
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                title
                Spacer(minLength: MB.Space.s)
                detail
            }
        }
    }
}
