import SwiftUI

struct MBReceiptLine: Equatable {
    var name: String
    var value: String
}

struct MBReceiptSummary: Equatable {
    var app: PhoneApp
    var appName: String
    var seal: String
    var lines: [MBReceiptLine]
    var total: String
    var micro: String
}

struct MBReceipt: View {
    let summary: MBReceiptSummary

    var body: some View {
        VStack(spacing: MB.Space.m) {
            HStack(spacing: MB.Space.s) {
                MBAppIcon(app: summary.app, size: 44)
                Text(summary.appName).mbText(.name)
            }
            MBSeal(text: summary.seal, feel: .sealThud, cue: .till)
            VStack(spacing: MB.Space.xs) {
                ForEach(Array(summary.lines.enumerated()), id: \.offset) { (_: Int, line: MBReceiptLine) in
                    HStack(alignment: .firstTextBaseline) {
                        Text(line.name).mbText(.caption, color: MB.inkSoft)
                        Spacer(minLength: MB.Space.s)
                        Text(line.value).mbText(.smallFigure)
                    }
                }
            }
            MBHairline()
            HStack {
                Text("Total").mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(summary.total).mbText(.bigFigure)
            }
            Text(summary.micro).mbText(.micro, color: MB.inkFaint)
        }
        .padding(MB.Space.l)
        .frame(width: 280)
        .mbGlassCard(edge: .gold, glow: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Paid " + summary.total + " to " + summary.appName)
    }
}
