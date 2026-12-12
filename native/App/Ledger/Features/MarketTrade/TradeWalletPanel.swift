import SwiftUI
import GameCore
import Simulation

struct TradeWalletPanel: View {
    @Environment(GameStore.self) private var store
    @State private var wallet = WalletGateway.shared

    var body: some View {
        TradePanel(title: "Your online account") {
            TradeFigure(label: "Money online", value: store.priced(wallet.state?.balance ?? 0))
            TradeFigure(label: "Cash on this phone", value: store.priced(store.engine?.state.cash ?? 0))
            if let room = wallet.state?.depositRoom { TradeFigure(label: "You can add today", value: store.priced(room)) }
            HStack(spacing: MB.Space.s) {
                Button("Add a quarter") { add(0.25) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("wallet-add-quarter")
                Button("Add all") { add(1) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("wallet-add-all")
                Button("Take all out") { takeOut() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("wallet-take-out")
            }
            if let note = wallet.note { Text(note).mbText(.caption, color: MB.caution) }
        }
        .task { await wallet.refresh() }
    }

    private func add(_ share: Double) {
        let cash = store.engine?.state.cash ?? 0
        let room = wallet.state?.depositRoom ?? cash
        let amount = (min(cash * share, room) * 100).rounded(.down) / 100
        Task { await wallet.deposit(amount, store: store) }
    }

    private func takeOut() {
        let amount = wallet.state?.balance ?? 0
        Task { await wallet.withdraw(amount, store: store) }
    }
}
