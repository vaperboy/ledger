import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct FirstItemPicker: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var noun: String
    var onAddOwn: () -> Void
    var onChosen: (String) -> Void = { _ in }
    @State private var choices: [SalesItem]?
    @State private var picked: String?
    @State private var leaving = false

    private let columns: [GridItem] = [GridItem(.flexible(), spacing: MB.Space.m), GridItem(.flexible(), spacing: MB.Space.m)]

    var body: some View {
        Group {
            if let choices, !leaving {
                if choices.isEmpty {
                    MBEmptyState(drawing: .nothingYet, title: "There is nothing ready to sell yet. Add your own \(noun).", actionTitle: "Add your own", action: onAddOwn)
                } else {
                    content(choices)
                }
            }
        }
        .transition(.mbCard)
        .task(id: company.id) { choices = engine.firstItemChoices(companyID: company.id) }
    }

    private func content(_ choices: [SalesItem]) -> some View {
        let cur: Currency = engine.currency(for: company)
        let selected: String? = picked ?? choices.first?.id
        return VStack(spacing: MB.Space.m) {
            Text("Pick the \(noun) you start with. You can add more later.").mbText(.caption, color: MB.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
            LazyVGrid(columns: columns, spacing: MB.Space.m) {
                ForEach(choices) { (it: SalesItem) in
                    let on: Bool = it.id == selected
                    let id: String = it.id
                    Button {
                        MBHaptics.play(.select)
                        MBSound.play(.select)
                        withAnimation(MBMotion.pill) { picked = id }
                    } label: {
                        VStack(alignment: .leading, spacing: MB.Space.xs) {
                            Text(it.name).mbText(.name, color: MB.ink).lineLimit(2)
                            Text(it.isService ? "Service" : "Product").mbText(.caption, color: MB.inkSoft)
                            Spacer(minLength: 0)
                            MBMoney(amount: it.marketPrice, currency: cur, role: .rowFigure, kind: .amount)
                            Text("market price").mbText(.micro, color: MB.inkFaint)
                        }
                        .padding(MB.Space.m)
                        .frame(maxWidth: .infinity, minHeight: 112, maxHeight: 112, alignment: .leading)
                        .mbCard()
                        .overlay(RoundedRectangle(cornerRadius: MB.Radius.card).stroke(on ? MB.selectedEdge : Color.clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("first-item-\(id)")
                }
            }
            .coachAnchor(.firstPick)
            Button("Start with this \(noun)") { confirm(selected) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(selected == nil)
                .accessibilityIdentifier("first-item-confirm")
            Button("Or add your own \(noun)") { MBHaptics.play(.tick); onAddOwn() }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("sales-add-item")
        }
    }

    private func confirm(_ itemID: String?) {
        guard let itemID else { return }
        let id: Int = company.id
        let r = store.act { $0.chooseFirstItem(companyID: id, itemID: itemID) }
        if case .refused(let why)? = r {
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
            store.tell("", why, tone: "warn")
            return
        }
        MBHaptics.play(.stamp)
        MBSound.play(.stamp)
        let name: String = choices?.first { $0.id == itemID }?.name ?? noun
        store.tell("", "\(name) is on sale.", tone: "good")
        withAnimation(MBMotion.exit) { leaving = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            onChosen(itemID)
        }
    }
}
