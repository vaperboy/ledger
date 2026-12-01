import SwiftUI

struct MBChatTyping: View {
    @Environment(\.mbMotion) private var motion
    @State private var lit = false

    private var pulses: Bool { motion.decorates }

    var body: some View {
        HStack {
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { (i: Int) in
                    Circle()
                        .fill(MB.inkSoft)
                        .frame(width: 5, height: 5)
                        .opacity(pulses ? (lit ? 1 : 0.3) : 0.6)
                        .animation(pulses ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true).delay(Double(i) * 0.15) : nil, value: lit)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18, style: .continuous).fill(MB.cardFill))
            .overlay(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18, style: .continuous).strokeBorder(MB.cardHair, lineWidth: MB.Stroke.hair))
            .padding(.leading, 30)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { lit = true }
        .accessibilityHidden(true)
    }
}
