import SwiftUI
import Simulation
import StoreKit

struct StoreAppStoreButton: View {
    enum Style { case pill, onGold, regular, large, gold }

    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.popupClose) private var popupClose
    var item: PurchaseItem
    var title: String = ""
    var identifier: String = ""
    var style: Style = .pill
    var buysNow = false

    var body: some View {
        let manager: PurchaseManager = purchases
        let price: String? = manager.price(item)
        let busy: Bool = manager.inFlight == item
        let loadingPrices: Bool = price == nil && !manager.catalogLoaded
        let unavailable: Bool = price == nil && manager.catalogLoaded
        return Button { if buysNow { manager.confirm(item) } else { manager.request(item, leaving: popupClose) } } label: {
            Text(label(price))
        }
        .modifier(PurchaseButtonLook(style: style))
        .environment(\.mbButtonWraps, true)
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
        case .large: content.buttonStyle(MBPrimaryButtonStyle(size: .large))
        case .gold: content.buttonStyle(MBStoreGoldButtonStyle(wide: true))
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
                Button("Retry payment") { close(); purchases.confirm(item) }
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
    @Environment(\.purchase) private var purchase
    @Environment(OnlineSession.self) private var online
    @State private var shownID: String?
    @State private var nudges = false
    private let receipts = MBReceiptCenter.shared
    private static let linkNudgeKey = "ledger.linkNudgeShown"

    func body(content: Content) -> some View {
        let takes: Bool = PurchasePageRule.hostTakesResults(pagesUp: purchases.pagesUp)
        let notice: Binding<PurchaseNotice?> = Binding(get: { takes ? purchases.notice : nil }, set: { purchases.notice = $0 })
        let nudge: Binding<Bool> = Binding(get: { nudges }, set: { nudges = $0 })
        return content
            .onAppear { purchases.purchaseAction = purchase }
            .purchasePages()
            .onChange(of: purchases.linkDue) { _, due in
                guard due else { return }
                purchases.linkDue = false
                offerLink()
            }
            .mbSheet(item: notice, title: { _ in "Purchase" }, detent: .card) { (n: PurchaseNotice) in
                PurchaseNoticeCard(notice: n)
            }
            .mbSheet(isPresented: nudge, title: "Keep your purchases", detent: .card) { LinkNudgeCard() }
            .onChange(of: purchases.receiptShown?.id) { _, _ in showReceipt() }
            .onChange(of: purchases.pagesUp) { _, _ in showReceipt() }
            .onChange(of: receipts.current?.id) { old, new in
                guard let shownID, old == shownID, new != shownID else { return }
                self.shownID = nil
                offerLink()
            }
    }

    private func showReceipt() {
        guard PurchasePageRule.hostTakesResults(pagesUp: purchases.pagesUp), let r = purchases.receiptShown else { return }
        purchases.receiptShown = nil
        let summary: MBReceiptSummary = Self.summary(r)
        shownID = summary.id
        receipts.show(summary)
    }

    static func summary(_ r: PurchaseSummary) -> MBReceiptSummary {
        let lines: [MBReceiptLine] = r.rows.enumerated().map { (i: Int, row: PurchaseSummary.Row) -> MBReceiptLine in
            MBReceiptLine(id: "\(i)", name: row.name, amount: 0, text: row.value)
        }
        return MBReceiptSummary(id: "store." + r.reference, icon: .store, accent: .store, brand: "Store", lines: lines, total: 0, totalCaption: "Total",
                                currencyCode: "", dateText: Date().formatted(date: .abbreviated, time: .omitted), reference: r.reference,
                                targetID: "gold-pill-store", totalText: r.total)
    }

    private func offerLink() {
        let eligible: Bool = online.isSignedIn && online.provider == nil && !UserDefaults.standard.bool(forKey: Self.linkNudgeKey)
        guard eligible else { return }
        UserDefaults.standard.set(true, forKey: Self.linkNudgeKey)
        Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            nudges = true
        }
    }
}
