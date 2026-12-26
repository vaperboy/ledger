import SwiftUI

struct SignatureInk: Equatable, Sendable {
    static let realLength: Double = 0.25
    static let realWidth: Double = 0.25
    private static let units: Double = 1000

    var strokes: [[CGPoint]] = []

    var length: Double {
        strokes.reduce(0) { (total: Double, stroke: [CGPoint]) -> Double in
            total + zip(stroke, stroke.dropFirst()).reduce(0) { (sum: Double, pair: (CGPoint, CGPoint)) -> Double in
                sum + Double(hypot(pair.1.x - pair.0.x, pair.1.y - pair.0.y))
            }
        }
    }

    var width: Double {
        let across: [Double] = strokes.flatMap { (stroke: [CGPoint]) -> [Double] in stroke.map { Double($0.x) } }
        return (across.max() ?? 0) - (across.min() ?? 0)
    }

    var isReal: Bool { length >= Self.realLength && width >= Self.realWidth }
    var isEmpty: Bool { strokes.isEmpty }

    var encoded: String {
        strokes.map { (stroke: [CGPoint]) -> String in
            stroke.map { (p: CGPoint) -> String in "\(Int((Double(p.x) * Self.units).rounded())),\(Int((Double(p.y) * Self.units).rounded()))" }.joined(separator: " ")
        }.joined(separator: ";")
    }

    init(strokes: [[CGPoint]] = []) { self.strokes = strokes }

    init(encoded: String) {
        strokes = encoded.split(separator: ";").map { (stroke: Substring) -> [CGPoint] in
            stroke.split(separator: " ").compactMap { (pair: Substring) -> CGPoint? in
                let parts: [Double] = pair.split(separator: ",").compactMap { Double($0) }
                guard parts.count == 2 else { return nil }
                return CGPoint(x: parts[0] / Self.units, y: parts[1] / Self.units)
            }
        }.filter { !$0.isEmpty }
    }

    static var spoken: SignatureInk {
        let points: [CGPoint] = (0...40).map { (i: Int) -> CGPoint in
            let t: Double = Double(i) / 40
            return CGPoint(x: 0.12 + 0.76 * t, y: 0.55 + 0.18 * sin(t * 6 * Double.pi) * (1 - t * 0.5))
        }
        return SignatureInk(strokes: [points])
    }
}

struct MBSignatureInk: View {
    var ink: SignatureInk

    var body: some View {
        Canvas { (context: inout GraphicsContext, size: CGSize) in
            for stroke in ink.strokes {
                guard let first = stroke.first else { continue }
                var path = Path()
                path.move(to: CGPoint(x: first.x * size.width, y: first.y * size.height))
                for point in stroke.dropFirst() { path.addLine(to: CGPoint(x: point.x * size.width, y: point.y * size.height)) }
                context.stroke(path, with: .style(MBInk(MB.ink)), style: StrokeStyle(lineWidth: MB.Stroke.chart, lineCap: .round, lineJoin: .round))
            }
        }
        .allowsHitTesting(false)
    }
}

struct MBSignatureBox: View {
    var ink: SignatureInk
    var height: CGFloat = MBSignaturePad.height

    var body: some View {
        MBSignatureInk(ink: ink)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MB.paperOnButton))
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(MBInk(MB.hairStrong), lineWidth: MB.Stroke.hair))
            .mbPaperInk()
    }
}

struct MBSignaturePad: View {
    static let height: CGFloat = 152

    @Binding var ink: SignatureInk
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var drawing = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBSignatureBox(ink: ink)
                .overlay {
                    GeometryReader { (geo: GeometryProxy) in
                        Color.clear
                            .contentShape(Rectangle())
                            .highPriorityGesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { (drag: DragGesture.Value) in add(drag.location, in: geo.size) }
                                    .onEnded { (_: DragGesture.Value) in drawing = false }
                            )
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Signature box")
                .accessibilityValue(ink.isReal ? "Signed" : "Empty")
                .accessibilityAction(named: "Sign without drawing") { ink = .spoken }
                .accessibilityIdentifier("signature-pad")
            if voiceOver {
                Button("Sign without drawing") { ink = .spoken }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("signature-spoken")
            }
            Button("Clear and draw again") { ink = SignatureInk() }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .frame(minHeight: MB.Space.touch)
                .disabled(ink.isEmpty)
                .accessibilityIdentifier("signature-clear")
        }
    }

    private func add(_ location: CGPoint, in size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let point = CGPoint(x: min(max(location.x / size.width, 0), 1), y: min(max(location.y / size.height, 0), 1))
        if drawing, let last = ink.strokes.indices.last {
            ink.strokes[last].append(point)
        } else {
            drawing = true
            ink.strokes.append([point])
        }
    }
}
