import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct CompanyRenameHost: ViewModifier {
    var companyID: Int
    @Binding var isPresented: Bool
    @Environment(GameStore.self) var store
    @State private var name = ""
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var showPacks = false
    @State private var shortNeed = 0

    static var skipPrice: Int { GoldPrices.service("companyNameSkip") }

    func body(content: Content) -> some View {
        content
            .mbConfirm($pending)
            .goldPacksPage(isPresented: $showPacks)
            .mbSheet(isPresented: $isPresented, title: "Company name", detent: .page) { card }
            .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .page) { shortCard }
                .onChange(of: isPresented) { _, now in if now { name = "" } }
    }

    @ViewBuilder private var card: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let left: Int = e.renameCooldownLeft(companyID: co.id)
            let cur = e.currency(for: co)
            let cost: Double = e.renameCost(companyID: co.id)
            let clean: String = name.trimmingCharacters(in: .whitespaces)
            Group {
                let note: String = left > 0 ? "The name can change again in \(left) \(left == 1 ? "week" : "weeks"). Costs \(cur.amount(cost))."
                                            : "Costs \(cur.amount(cost)); about a third of customers lose track of you. Then you wait \(GameEngine.renameCooldownWeeks) weeks."
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    MBField(text: $name)
                        .accessibilityIdentifier("company-name-field")
                    Text(note).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    if NameFilter.isBlocked(clean) { Text("That name is not allowed.").mbText(.caption, color: MB.loss) }
                }
                .mbSheetFooter {
                    Button { MBHaptics.play(.tick); if left > 0 { skipAndRename(clean) } else { confirmRename(clean, cost, cur) } } label: {
                        if left > 0 {
                            HStack(spacing: MB.Space.xs) {
                                Text("Change now \u{00B7} \(StoreText.gold(Self.skipPrice))")
                                MBIconView(.coin, size: MB.Icon.s, color: MB.brass)
                            }
                        } else {
                            Text("Rename")
                        }
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .disabled(clean.count < 2 || NameFilter.isBlocked(clean))
                    .accessibilityIdentifier("company-name-save")
                }
            }
        }
    }

    private var shortCard: some View {
        Text("You need \(StoreText.gold(shortNeed)) to change the name now.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            .mbSheetFooter {
                Button("See gold packs") { shortOfGold = false; StorePurchase.afterPopup { showPacks = true } }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            }
    }

    private func confirmRename(_ name: String, _ cost: Double, _ cur: Currency) {
        isPresented = false
        rename(name, skip: false)
    }

    private func skipAndRename(_ name: String) {
        isPresented = false
        StorePurchase.afterPopup {
            StorePurchase.ask(.service("Skip the name wait", Self.skipPrice), pending: $pending, priceShown: true, onShort: { (price: Int) in shortNeed = price; shortOfGold = true }, then: { (done: Bool) in
                if done { rename(name, skip: true) }
            })
        }
    }

    private func rename(_ name: String, skip: Bool) {
        _ = Self.rename(store, companyID, to: name, skip: skip)
    }

    @discardableResult
    static func rename(_ store: GameStore, _ id: Int, to name: String, skip: Bool) -> Bool {
        switch store.act({ $0.renameCompany(companyID: id, to: name, skipCooldown: skip) }) {
        case .ok?: MBHaptics.play(.outcomeGood); store.show("Now called \(name).", tone: "good"); return true
        case .tooShort?: MBHaptics.play(.refuse); store.show("Choose a different name of at least two letters.", tone: "warn")
        case .nameTaken?: MBHaptics.play(.refuse); store.show("Another company already has that name.", tone: "warn")
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("You do not have the cash for new signs.", tone: "warn")
        case .cooldown?: MBHaptics.play(.refuse); store.show("The name cannot change yet.", tone: "warn")
        case nil: break
        default: MBHaptics.play(.refuse); store.show("It cannot be renamed now.", tone: "warn")
        }
        return false
    }
}

extension View {
    func companyRename(companyID: Int, isPresented: Binding<Bool>) -> some View {
        modifier(CompanyRenameHost(companyID: companyID, isPresented: isPresented))
    }
}
