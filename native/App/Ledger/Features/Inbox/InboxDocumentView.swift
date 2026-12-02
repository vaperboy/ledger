import SwiftUI
import GameCore
import Simulation
import Countries

struct InboxDocumentView: View {
    var doc: InboxDocument
    var close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            letterhead
            Text(doc.title).mbText(.screenTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            metaLine
            ForEach(Array(doc.sections.enumerated()), id: \.offset) { (i: Int, sec: InboxDocument.Section) in
                sectionView(sec)
            }
            footer
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var refPrefix: String { doc.reference.isEmpty ? "" : "Ref \(doc.reference)  \u{00B7}  " }

    private var letterhead: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(doc.issuer).mbText(.overline, color: MB.inkSoft)
            Rectangle().fill(MB.brass.opacity(0.6)).frame(height: 1)
        }
    }

    private var metaLine: some View {
        Text(refPrefix + doc.date).mbText(.caption, color: MB.inkFaint)
    }

    private func sectionView(_ sec: InboxDocument.Section) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBHairline()
            Text(sec.heading).mbText(.name, color: MB.ink)
            ForEach(Array(sec.lines.enumerated()), id: \.offset) { (i: Int, line: String) in
                Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if !sec.points.isEmpty { pointList(sec.points) }
        }
    }

    private func pointList(_ pts: [InboxDocument.Point]) -> some View {
        let biggest: Double = pts.map { abs($0.value) }.max() ?? 1
        let top: Double = max(biggest, 0.0001)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            ForEach(Array(pts.enumerated()), id: \.offset) { (i: Int, pt: InboxDocument.Point) in
                pointRow(pt, top: top)
            }
        }
        .padding(.top, MB.Space.xxs)
    }

    private func pointRow(_ pt: InboxDocument.Point, top: Double) -> some View {
        let frac: Double = min(1, abs(pt.value) / top)
        return VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack {
                Text(pt.label).mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(Self.figure(pt.value)).mbText(.smallFigure, color: MB.ink)
            }
            GeometryReader { (g: GeometryProxy) in
                ZStack(alignment: .leading) {
                    Capsule().fill(MB.hair.opacity(0.6))
                    Capsule().fill(MB.brass).frame(width: g.size.width * CGFloat(frac))
                }
            }
            .frame(height: 3)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBHairline()
            Text(refPrefix + "Ledger").mbText(.caption, color: MB.inkFaint)
        }
    }

    static func figure(_ v: Double) -> String {
        if v == v.rounded() && abs(v) < 1_000_000 { return String(Int(saturating: v)) }
        return NumberStyle.home.number(v, decimals: 1)
    }
}
