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
        VStack(alignment: .leading, spacing: MB.Space.m) {
            letterhead
            ForEach(Array(doc.sections.enumerated()), id: \.offset) { (_: Int, sec: InboxDocument.Section) in
                sectionView(sec)
            }
            Text(refPrefix + "Magnate").mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var refPrefix: String { doc.reference.isEmpty ? "" : "Ref \(doc.reference)  \u{00B7}  " }

    private var tint: Color { palette.ink(MB.brass, accent) }

    private var letterhead: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(doc.issuer).mbText(.caption, color: MB.inkSoft)
            Text(doc.title).mbText(.screenTitle, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Rectangle().fill(tint).frame(height: MB.Stroke.hair)
            Text(refPrefix + doc.date).mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func sectionView(_ sec: InboxDocument.Section) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(sec.heading).mbText(.cardTitle, color: MB.ink)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(sec.lines.enumerated()), id: \.offset) { (_: Int, line: String) in
                Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if !sec.points.isEmpty { pointList(sec.points) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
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
