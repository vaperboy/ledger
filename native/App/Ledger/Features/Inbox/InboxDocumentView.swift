import SwiftUI
import GameCore
import Simulation
import Countries

struct InboxDocumentView: View {
    var doc: InboxDocument
    var close: () -> Void

    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            letterhead
            Text(doc.title).mbText(.pageTitle)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(doc.sections.enumerated()), id: \.offset) { (i: Int, sec: InboxDocument.Section) in
                if sec.heading == "Recommendation" { advice(sec) } else { sectionView(sec, lead: i == 0) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var tint: Color { palette.ink(MB.brass, accent) }

    private var letterhead: some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(.newspaper, size: MB.Icon.l, color: tint)
                .frame(width: MB.Space.touch + MB.Space.s, height: MB.Space.touch + MB.Space.s)
                .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(palette.well))
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(doc.issuer).mbText(.name)
                Text(doc.reference.isEmpty ? doc.date : doc.date + ", ref " + doc.reference).mbText(.caption, color: MB.inkSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func sectionView(_ sec: InboxDocument.Section, lead: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(sec.heading).mbText(.bodyStrong, color: MB.inkSoft)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(sec.lines.enumerated()), id: \.offset) { (i: Int, line: String) in
                Text(line).mbText(lead ? .momentTitle : .body).fixedSize(horizontal: false, vertical: true)
                if !lead && i < sec.lines.count - 1 { MBHairline() }
            }
            if !sec.points.isEmpty { pointList(sec.points) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func advice(_ sec: InboxDocument.Section) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(sec.heading).mbText(.bodyStrong, color: MB.brass)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(sec.lines.enumerated()), id: \.offset) { (_: Int, line: String) in
                Text(line).mbText(.body).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous).fill(tint.opacity(0.09)))
    }

    private func pointList(_ pts: [InboxDocument.Point]) -> some View {
        let biggest: Double = pts.map { abs($0.value) }.max() ?? 1
        let top: Double = max(biggest, 0.0001)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            ForEach(Array(pts.enumerated()), id: \.offset) { (_: Int, pt: InboxDocument.Point) in
                pointRow(pt, top: top)
            }
        }
        .padding(.top, MB.Space.xxs)
    }

    private func pointRow(_ pt: InboxDocument.Point, top: Double) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack(alignment: .firstTextBaseline) {
                Text(pt.label).mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(Self.figure(pt.value)).mbText(.smallFigure, color: MB.ink)
            }
            MBProgressBar(fraction: min(1, abs(pt.value) / top), tint: tint)
        }
        .accessibilityElement(children: .combine)
    }

    static func figure(_ v: Double) -> String {
        if v == v.rounded() && abs(v) < 1_000_000 { return String(Int(saturating: v)) }
        return NumberStyle.home.number(v, decimals: 1)
    }
}
