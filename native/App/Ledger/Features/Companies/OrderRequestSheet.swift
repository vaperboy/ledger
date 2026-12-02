import SwiftUI
import GameCore
import Businesses
import Simulation

struct OrderRequestTarget: Equatable {
    var ownerID: String
    var companyKey: String
    var companyName: String
    var product: String
}

struct OrderRequestSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var target: OrderRequestTarget
    @State private var buyerID: Int?
    @State private var units = 10.0
    @State private var discount = 5.0
    @State private var weeks = 8.0
    @State private var sending = false
    @State private var problem: String?

    private var buyers: [Company] { store.engine?.state.companies.filter { (c: Company) -> Bool in c.status.isLive } ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(target.companyName.tidyText).mbText(.cardTitle).lineLimit(2)
            if buyers.isEmpty {
                Text("You need a company of your own to place an order.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            } else {
                if buyers.count > 1 {
                    MBSegmented(selection: buyerBinding, items: buyers.map { (c: Company) -> Int in c.id }, title: { (id: Int) -> String in name(id) }, style: .tabs, label: "Ordering company")
                }
                row("Product", detail: target.product.tidyText)
                stepperRow("Per week", value: $units, range: 1...500, unit: " units", label: "Units per week")
                stepperRow("Price", value: $discount, range: 0...40, unit: "% off list", label: "Discount on the list price")
                stepperRow("For", value: $weeks, range: 1...52, unit: " weeks", label: "Weeks")
                if let problem { Text(problem).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
                Button("Send request") { send() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .environment(\.mbButtonLoading, sending)
                    .disabled(sending)
                    .accessibilityIdentifier("order-request-send")
            }
        }
        .mbSheetTitle("Request an order")
        .onAppear { if buyerID == nil { buyerID = buyers.first?.id } }
    }

    private var buyerBinding: Binding<Int> {
        Binding<Int>(get: { buyerID ?? buyers.first?.id ?? 0 }, set: { (v: Int) in buyerID = v })
    }

    private func name(_ id: Int) -> String { buyers.first(where: { (c: Company) -> Bool in c.id == id })?.name ?? "" }

    private func row(_ label: String, detail: String) -> some View {
        HStack {
            Text(label).mbText(.body, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(detail).mbText(.bodyStrong).lineLimit(1)
        }
    }

    private func stepperRow(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String, label accessibility: String) -> some View {
        HStack {
            Text(label).mbText(.body, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            MBStepper(value: value, range: range, step: 1, unit: unit, label: accessibility)
        }
    }

    private func send() {
        guard let id = buyerID ?? buyers.first?.id, !sending else { return }
        let draft = OrderRequestDraft(kind: "volume", companyKey: SupabaseSupply.companyKey(id), targetID: target.ownerID, targetCompanyKey: target.companyKey,
                                      units: units, discount: discount / 100, weeks: Int(weeks), payWeeks: 0, reliability: 0.8)
        let name: String = target.companyName
        sending = true
        problem = nil
        Task {
            do {
                try await PlayerDealsStore.shared.sendOrderRequest(draft)
                MBHaptics.play(.tick)
                store.tell("Order requested", "Your request went to \(name).", tone: "good")
                dismiss()
            } catch {
                sending = false
                problem = error.localizedDescription
            }
        }
    }
}
