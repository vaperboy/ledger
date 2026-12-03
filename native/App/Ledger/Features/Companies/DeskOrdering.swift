import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct DeskRequestTarget: Equatable {
    var sellerID: String
    var companyKey: String
    var companyName: String
    var product: String
}

struct RegularOrderRequest: View {
    @Environment(GameStore.self) private var store
    var target: DeskRequestTarget
    @State private var requesting = false

    var body: some View {
        Button("Request regular orders") { requesting = true }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            .accessibilityIdentifier("order-request-open")
            .mbSheet(isPresented: $requesting, detent: .fit) {
                DeskRequestSheet(target: target).environment(store)
            }
    }
}

struct DeskRequestSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var target: DeskRequestTarget
    @State private var buyerID: Int?
    @State private var units = 10.0
    @State private var discount = 5.0
    @State private var weeks = 8.0
    @State private var sending = false
    @State private var problem: String?

    private var buyers: [Company] { store.engine?.state.companies.filter { (c: Company) -> Bool in c.status.isLive } ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(target.companyName).mbText(.cardTitle).lineLimit(2)
            if buyers.isEmpty {
                Text("You need a company of your own to place an order.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            } else {
                if buyers.count > 1 {
                    MBSegmented(selection: buyerBinding, items: buyers.map { (c: Company) -> Int in c.id }, title: { (id: Int) -> String in name(id) }, style: .tabs, label: "Ordering company")
                }
                line("Product", PlayerDealsStore.productName(target.product))
                stepper("Per week", value: $units, range: 1...500, unit: " units", label: "Units per week")
                stepper("Price", value: $discount, range: 0...40, unit: "% off list", label: "Discount on the list price")
                stepper("For", value: $weeks, range: 1...52, unit: " weeks", label: "Weeks")
                if let problem { Text(problem).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
                Button("Send request") { send() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .environment(\.mbButtonLoading, sending)
                    .disabled(sending)
                    .accessibilityIdentifier("order-request-send")
            }
        }
        .mbSheetTitle("Request regular orders")
        .onAppear { if buyerID == nil { buyerID = buyers.first?.id } }
    }

    private var buyerBinding: Binding<Int> {
        Binding<Int>(get: { buyerID ?? buyers.first?.id ?? 0 }, set: { (v: Int) in buyerID = v })
    }

    private func name(_ id: Int) -> String { buyers.first(where: { (c: Company) -> Bool in c.id == id })?.name ?? "" }

    private func line(_ label: String, _ detail: String) -> some View {
        HStack {
            Text(label).mbText(.body, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(detail).mbText(.bodyStrong).lineLimit(1)
        }
    }

    private func stepper(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String, label accessibility: String) -> some View {
        HStack {
            Text(label).mbText(.body, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            MBStepper(value: value, range: range, step: 1, unit: unit, label: accessibility)
        }
    }

    private func send() {
        guard let co = store.engine?.state.company(buyerID ?? buyers.first?.id ?? 0), !sending else { return }
        let request = DeskRequestDraft(kind: "volume", sellerID: target.sellerID, sellerKey: target.companyKey, buyerKey: SupabaseSupply.companyKey(co.id),
                                       units: units, discount: discount / 100, weeks: Int(weeks))
        let name: String = target.companyName
        sending = true
        problem = nil
        Task {
            do {
                let deal: String = try await PlayerDealsStore.shared.sendDeskRequest(request)
                MBHaptics.play(.tick)
                store.tell("Request sent", "Your request went to \(name).", tone: "good")
                dismiss()
                if !deal.isEmpty { store.push(.dealChat(deal, name)) }
            } catch {
                sending = false
                problem = error.localizedDescription
            }
        }
    }
}
