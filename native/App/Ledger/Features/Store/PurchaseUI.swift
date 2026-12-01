import SwiftUI
import Simulation

struct StoreAppStoreButton: View {
    enum Style { case pill, onGold, regular }

    @Environment(PurchaseManager.self) private var purchases
    var item: PurchaseItem
    var title: String = ""
    var identifier: String = ""
    var style: Style = .pill

    var body: some View {
        let manager: PurchaseManager = purchases
        let price: String? = manager.price(item)
        let busy: Bool = manager.inFlight == item
        let loadingPrices: Bool = price == nil && !manager.catalogLoaded
        let unavailable: Bool = price == nil && manager.catalogLoaded
        return Button { manager.request(item) } label: {
            Text(label(price))
        }
        .modifier(PurchaseButtonLook(style: style))
        .environment(\.mbButtonLoading, busy)
        .disabled(manager.isBusy || price == nil)
        .accessibilityHint(unavailable ? (manager.catalogError ?? "Not available right now.") : "")
        .accessibilityIdentifier(identifier)
        .opacity(loadingPrices ? 0.6 : 1)
    }

    private func label(_ price: String?) -> String {
        guard let price else { return purchases.catalogLoaded ? "Unavailable" : "\u{2026}" }
        return title.isEmpty ? price : title
    }
}

private struct PurchaseButtonLook: ViewModifier {
    var style: StoreAppStoreButton.Style

    func body(content: Content) -> some View {
        switch style {
        case .pill: content.buttonStyle(MBSecondaryButtonStyle(size: .regular))
        case .onGold: content.buttonStyle(MBSecondaryButtonStyle(size: .regular, onGold: true))
        case .regular: content.buttonStyle(MBPrimaryButtonStyle(size: .regular))
        }
    }
}

struct PurchaseNoticeCard: View {
    var notice: PurchaseNotice
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.popupClose) private var popupClose
    @Environment(\.dismiss) private var systemDismiss

    private var tone: Color {
        switch notice.kind {
        case .success: return MB.gain
        case .info: return MB.info
        case .failure: return MB.loss
        }
    }

    private func close() { if let c = popupClose { c() } else { systemDismiss() } }

    var body: some View {
        VStack(spacing: MB.Space.s) {
            Text(notice.title).mbText(.cardTitle, color: tone).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(notice.lines.enumerated()), id: \.offset) { (_: Int, line: String) in
                Text(line).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("purchase-notice")
        .mbSheetFooter {
            if let item = notice.retry {
                Button("Retry payment") { close(); Task { await purchases.buy(item) } }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("purchase-notice-retry")
                Button("No thanks") { close() }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("purchase-notice-dismiss")
            } else {
                Button("Done") { close() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("purchase-notice-done")
            }
        }
    }
}

private struct LinkNudgeCard: View {
    @Environment(\.popupClose) private var popupClose
    @Environment(\.dismiss) private var systemDismiss

    var body: some View {
        VStack(spacing: MB.Space.m) {
            Text("Your purchases are kept on this account. Link Sign in with Apple so you do not lose them on a new phone.")
                .mbText(.body, color: MB.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            SignInButtons()
        }
        .frame(maxWidth: .infinity)
        .mbSheetFooter {
            Button("Not now") { if let c = popupClose { c() } else { systemDismiss() } }
                .buttonStyle(MBQuietButtonStyle())
        }
    }
}

struct PurchaseHost: ViewModifier {
    @Environment(PurchaseManager.self) private var purchases
    @Environment(OnlineSession.self) private var online
    @State private var shown: PurchaseSummary?
    @State private var visible = false
    @State private var nudges = false
    private static let linkNudgeKey = "ledger.linkNudgeShown"

    func body(content: Content) -> some View {
        let notice: Binding<PurchaseNotice?> = Binding(get: { purchases.notice }, set: { purchases.notice = $0 })
        let nudge: Binding<Bool> = Binding(get: { nudges }, set: { nudges = $0 })
        return content
            .mbSheet(item: notice, title: "Purchase", detent: .fit) { (n: PurchaseNotice) in
                PurchaseNoticeCard(notice: n)
            }
            .mbSheet(isPresented: nudge, title: "Keep your purchases", detent: .fit) { LinkNudgeCard() }
            .overlay { receiptLayer }
            .onChange(of: purchases.receiptShown?.id) { _, _ in
                guard let r = purchases.receiptShown else { return }
                purchases.receiptShown = nil
                shown = r
                withAnimation(MBMotion.enter) { visible = true }
                Task {
                    try? await Task.sleep(nanoseconds: 3_500_000_000)
                    dismissReceipt(r.id)
                }
            }
    }

    @ViewBuilder private var receiptLayer: some View {
        if let r = shown {
            ZStack {
                MB.scrim.ignoresSafeArea().onTapGesture { dismissReceipt(r.id) }
                MBReceipt(summary: summary(r))
                    .scaleEffect(visible ? 1 : 0.96)
            }
            .opacity(visible ? 1 : 0)
            .transition(.opacity)
            .accessibilityAddTraits(.isModal)
        }
    }

    private func summary(_ r: PurchaseSummary) -> MBReceiptSummary {
        MBReceiptSummary(app: .store, appName: "Store", seal: "Paid",
                         lines: r.rows.map { (row: PurchaseSummary.Row) -> MBReceiptLine in MBReceiptLine(name: row.name, value: row.value) },
                         total: r.total, micro: Date().formatted(date: .abbreviated, time: .omitted) + " \u{00B7} " + r.reference)
    }

    private func dismissReceipt(_ id: UUID) {
        guard shown?.id == id else { return }
        withAnimation(MBMotion.fade) { visible = false }
        Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard shown?.id == id else { return }
            shown = nil
            let eligible: Bool = online.isSignedIn && online.provider == nil && !UserDefaults.standard.bool(forKey: Self.linkNudgeKey)
            guard eligible else { return }
            UserDefaults.standard.set(true, forKey: Self.linkNudgeKey)
            try? await Task.sleep(nanoseconds: 400_000_000)
            nudges = true
        }
    }
}
