import SwiftUI
import Simulation

struct StoreCelebrationData: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var items: [GoldCosmetic]
    var boxes: String

    static func == (a: StoreCelebrationData, b: StoreCelebrationData) -> Bool { a.id == b.id }

    var usable: Bool { !items.isEmpty }

    @MainActor static func make(_ good: GoldGood) -> StoreCelebrationData? {
        switch good {
        case .deal(let d): return StoreCelebrationData(title: d.item.item.title, items: [d.item], boxes: "")
        case .limited(let p): return StoreCelebrationData(title: p.item.item.title, items: [p.item], boxes: "")
        case .itemSet(let b): return StoreCelebrationData(title: b.title, items: b.items, boxes: "")
        case .cosmetic(let c): return StoreCelebrationData(title: c.item.title, items: [c], boxes: "")
        case .starter(let s): return StoreCelebrationData(title: "Starter pack", items: [], boxes: StorePurchase.boxText(s))
        default: return nil
        }
    }
}

struct StoreCelebration: View {
    var data: StoreCelebrationData
    var useNow: () -> Void
    var close: () -> Void
    @Environment(\.mbMotion) private var motion
    @State private var burst = false
    @State private var landed = false

    var body: some View {
        ZStack {
            MB.shadowInk.opacity(0.78).ignoresSafeArea().onTapGesture(perform: close)
            VStack(spacing: MB.Space.l) {
                ZStack {
                    if motion.decorates { sparks }
                    HStack(spacing: MB.Space.s) {
                        ForEach(data.items.prefix(4)) { (c: GoldCosmetic) in
                            CosmeticScene(reward: c.item, rarity: MBRarity(c.rarity))
                                .frame(width: data.items.count > 1 ? 72 : 132, height: data.items.count > 1 ? 72 : 132)
                                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                        }
                        if data.items.isEmpty { MBIconView(.gift, size: 64, color: MB.brassHi) }
                    }
                    .scaleEffect(landed ? 1 : 0.6)
                    .opacity(landed ? 1 : 0)
                }
                .frame(height: 170)
                Text("It is yours").mbText(.screenTitle, color: MB.inkBright)
                Text(data.boxes.isEmpty ? data.title : data.title + ": " + data.boxes).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center)
                VStack(spacing: MB.Space.s) {
                    if data.usable {
                        Button { MBHaptics.play(.tick); useNow() } label: { Text("Use now").frame(maxWidth: .infinity) }
                            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("store-use-now")
                    }
                    Button { MBHaptics.play(.tick); close() } label: { Text("Done").frame(maxWidth: .infinity) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("store-celebrate-done")
                }
            }
            .padding(MB.Space.page)
            .frame(maxWidth: 360)
        }
        .onAppear {
            MBHaptics.play(.rewardRise)
            withAnimation(MBMotion.reward) { landed = true }
            withAnimation(MBMotion.reveal) { burst = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("store-celebration")
    }

    private var sparks: some View {
        ZStack {
            ForEach(0..<12, id: \.self) { (i: Int) in
                MBIconView(.star, size: 14, color: MB.brassHi)
                    .offset(x: burst ? cos(Double(i) / 12 * 2 * .pi) * 110 : 0, y: burst ? sin(Double(i) / 12 * 2 * .pi) * 80 : 0)
                    .opacity(burst ? 0 : 1)
                    .scaleEffect(burst ? 0.4 : 1)
            }
        }
        .accessibilityHidden(true)
    }
}
