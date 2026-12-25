import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct CompanyNamePage: View {
    var companyID: Int
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var pending: PendingAction?
    @State private var askedShort = false
    @State private var showPacks = false

    nonisolated static var skipPrice: Int { GoldPrices.service("companyNameSkip") }

    private var session: StoreSession { StoreSession.shared }

    static func message(blocked: Bool, check: GameEngine.RenameResult) -> String? {
        if blocked { return "That name is not allowed." }
        switch check {
        case .nameTaken: return "Another company already has that name."
        case .tooShort: return "Choose a different name of at least two letters."
        case .notEnoughCash: return "You do not have the cash for new signs."
        case .ok, .cooldown, .unknown: return nil
        }
    }

    var body: some View {
        MBScroll {
            if let e = store.engine, let co = e.state.company(companyID) { content(e, co) }
        }
        .scrollDismissesKeyboard(.interactively)
        .mbScreen(title: "New name") { MBGoldPill(id: "rename") }
        .modifier(CompanyColours(companyID: companyID))
        .mbConfirm($pending)
        .goldPacksPage(isPresented: $showPacks)
    }

    @ViewBuilder private func content(_ e: GameEngine, _ co: Company) -> some View {
        let left: Int = e.renameCooldownLeft(companyID: co.id)
        let cur: Currency = e.currency(for: co)
        let price: String = cur.amount(e.renameCost(companyID: co.id))
        let clean: String = name.trimmingCharacters(in: .whitespaces)
        let problem: String? = clean.isEmpty ? nil : Self.message(blocked: NameFilter.isBlocked(clean),
                                                                  check: e.renameCheck(companyID: co.id, to: clean, skipCooldown: left > 0))
        let gold: Int = session.available
        let short: Bool = askedShort && left > 0 && !session.adminPowers && gold < Self.skipPrice
        let ready: Bool = !clean.isEmpty && problem == nil
        heading(short: short, left: left, problem: problem, cash: cur.amount(e.state.cash))
        picture(e, co, shown: clean.isEmpty || NameFilter.isBlocked(clean) ? co.name : clean)
        MBField(text: $name, placeholder: "New name", suffix: short ? "kept for you" : "now \(co.name)", message: problem)
            .accessibilityIdentifier("company-name-field")
        CompanyFacts(facts: facts(e, price: price, left: left, short: short, gold: gold))
        if short {
            note("The new name also costs \(price), now or later.")
        } else if left > 0 {
            note("You have \(cur.amount(e.state.cash)). A new wait of \(GameEngine.renameCooldownWeeks) weeks starts.")
        }
        VStack(spacing: MB.Space.s) {
            if short {
                Button("See gold packs") { MBHaptics.play(.tick); showPacks = true }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                Button("Wait \(left.weeksText)") { dismiss() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            } else {
                Button { MBHaptics.play(.tick); if left > 0 { skipAndRename(clean) } else { rename(clean, skip: false) } } label: {
                    if left > 0 {
                        HStack(spacing: MB.Space.xs) {
                            Text("Change now: \(price) and")
                            MBCoin(size: 16)
                            Text("\(Self.skipPrice)")
                        }
                    } else {
                        Text("Pay \(price) and change it")
                    }
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(!ready)
                .accessibilityIdentifier("company-name-save")
                Button("Keep the old name") { dismiss() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            }
        }
    }

    private func heading(short: Bool, left: Int, problem: String?, cash: String) -> some View {
        let title: String = short ? "Not enough gold." : problem != nil ? "Pick another name." : left > 0 ? "You changed the name lately." : "Change the name?"
        let line: String = short ? "You need \(StoreText.gold(Self.skipPrice)) to change the name now."
            : left > 0 ? "You can change it again in \(left) game \(left == 1 ? "week" : "weeks")." : "You have \(cash)."
        return VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            note(line)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func note(_ text: String) -> some View {
        Text(text).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func picture(_ e: GameEngine, _ co: Company, shown: String) -> some View {
        let trade = e.tradeInfo(companyID: co.id)
        let kind: String? = e.state.premises(of: co).kind ?? trade?.premisesKind
        if ShopLook.asksForSign(kind) && !FarmFactory.handles(co.type) {
            let style = e.companyStyle(companyID: co.id)
            CompanyPageHero(engine: e, company: co)
                .padding(.horizontal, MB.Space.page)
                .overlay(alignment: .bottom) {
                    CompanySign(name: shown, logoID: e.companyLogoID(companyID: co.id), tradeID: co.type, hue: style.theme, mark: style.badge,
                                style: .board, lettering: .clean)
                        .padding(.horizontal, MB.Space.l)
                }
        } else {
            CompanyPictureCard(face: face(e, co, named: shown), height: 232)
        }
    }

    private func face(_ e: GameEngine, _ co: Company, named: String) -> CompanyFace {
        var out: CompanyFace = CompanyFace.of(e, co)
        out.name = named
        return out
    }

    private func facts(_ e: GameEngine, price: String, left: Int, short: Bool, gold: Int) -> [CompanyFact] {
        if short {
            return [CompanyFact(value: StoreText.gold(gold), label: "you have"),
                    CompanyFact(value: StoreText.gold(max(0, Self.skipPrice - gold)), label: "missing", tone: MB.caution),
                    CompanyFact(value: left.weeksText, label: "then it needs no gold")]
        }
        let lost: Double = 1 - e.data.balance.oneName.rebrandKeeps
        var out: [CompanyFact] = [CompanyFact(value: price, label: "the price")]
        if left > 0 { out.append(CompanyFact(value: StoreText.gold(Self.skipPrice), label: "to skip the wait")) }
        if lost > 0 { out.append(CompanyFact(value: "1 in \(max(1, Int((1 / lost).rounded())))", label: "customers lose track of you")) }
        if left == 0 { out.append(CompanyFact(value: GameEngine.renameCooldownWeeks.weeksText, label: "until you can change it again")) }
        return out
    }

    private func skipAndRename(_ name: String) {
        StorePurchase.ask(.service("Skip the name wait", Self.skipPrice), pending: $pending, priceShown: true, onShort: { (_: Int) in askedShort = true },
                          then: { (done: Bool) in
            if done { rename(name, skip: true) }
        })
    }

    private func rename(_ name: String, skip: Bool) {
        if CompanyRenameHost.rename(store, companyID, to: name, skip: skip) { dismiss() }
    }
}

@MainActor
enum CompanyRenameHost {
    nonisolated static var skipPrice: Int { CompanyNamePage.skipPrice }

    @discardableResult
    static func rename(_ store: GameStore, _ id: Int, to name: String, skip: Bool) -> Bool {
        switch store.act({ $0.renameCompany(companyID: id, to: name, skipCooldown: skip) }) {
        case .ok?:
            MBHaptics.play(.outcomeGood)
            store.show("Now called \(name).", tone: "good")
            return true
        case nil: break
        case let result?:
            MBHaptics.play(.refuse)
            store.show(CompanyNamePage.message(blocked: false, check: result) ?? "The name cannot change yet.", tone: "warn")
        }
        return false
    }
}

private struct CompanyNameDestination: ViewModifier {
    var companyID: Int
    @Binding var isPresented: Bool
    @Environment(GameStore.self) private var store

    func body(content: Content) -> some View {
        content.navigationDestination(isPresented: $isPresented) { CompanyNamePage(companyID: companyID).environment(store) }
    }
}

extension View {
    func companyRename(companyID: Int, isPresented: Binding<Bool>) -> some View {
        modifier(CompanyNameDestination(companyID: companyID, isPresented: isPresented))
    }
}
