import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct CarBrandSummary {
    var currency: Currency
    var terms: [CarBrandContract.Terms]
    var active: CarBrandContract.Active?

    static func make(_ e: GameEngine, _ co: Company) -> CarBrandSummary {
        CarBrandSummary(currency: e.currency(for: co), terms: e.carBrandTerms(companyID: co.id), active: e.carBrandContract(companyID: co.id))
    }
}

struct CarStandardRow: View {
    var standard: CarBrandContract.Standard

    var body: some View {
        MBRow(title: standard.title, subtitle: standard.ok ? "Met" : "Not met",
              leading: { Circle().fill(standard.ok ? MB.gain : MB.inkFaint).frame(width: 10, height: 10) },
              trailing: { Text(standard.have + " of " + standard.need).mbText(.rowFigure, color: standard.ok ? MB.gain : MB.loss) })
    }
}

struct CarBrandScreen: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var justSigned = false
    @State private var picked: String?

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let summary: CarBrandSummary = store.memo("carbrand-\(companyID)") { (engine: GameEngine) -> CarBrandSummary in CarBrandSummary.make(engine, co) }
                ?? CarBrandSummary.make(e, co)
            MBTaskPage(title: "Brand contract", subtitle: co.name) { brandRoot(summary) }
                .navigationDestination(item: $picked) { (brandID: String) in
                    if let t = summary.terms.first(where: { $0.brand.id == brandID }) {
                        CarBrandTermsView(companyID: companyID, terms: t, currency: summary.currency, onSigned: { signed() })
                            .environment(store)
                            .modifier(CompanyColours(companyID: companyID))
                    }
                }
        }
    }

    private func signed() {
        justSigned = true
        Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            justSigned = false
        }
    }

    private func brandRoot(_ summary: CarBrandSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let a = summary.active {
                CarContractView(companyID: companyID, active: a, currency: summary.currency, signed: justSigned)
            } else {
                CarBrandList(terms: summary.terms, open: { (brandID: String) in picked = brandID })
            }
        }
    }
}

struct CarBrandList: View {
    var terms: [CarBrandContract.Terms]
    var open: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("One brand only, at its margin, for the term; leaving early costs a penalty.")
                .mbText(.caption, color: MB.inkSoft)
            ForEach(terms, id: \.brand.id) { (t: CarBrandContract.Terms) in
                Button { MBHaptics.play(.tick); open(t.brand.id) } label: { card(t) }.buttonStyle(MBPressStyle())
            }
        }
    }

    private func card(_ t: CarBrandContract.Terms) -> some View {
        let met: Int = t.standards.filter { $0.ok }.count
        let share: Double = t.standards.isEmpty ? 1 : Double(met) / Double(t.standards.count)
        return HStack(alignment: .center, spacing: MB.Space.m) {
            CompanyCrest(art: .file("trade.cardealer"), size: .s44, label: t.brand.name)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(t.brand.name).mbText(.name, color: MB.ink)
                Text(t.brand.segment + " \u{00B7} \(t.years) years").mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: MB.Space.s)
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                Text(Figures.percent(t.margin + t.bonus, decimals: 1)).mbText(.cardFigure)
                Text("dealer margin").mbText(.micro, color: MB.inkFaint)
            }
            MBRingGauge(value: share, label: "Standards", tone: t.allMet ? .gain : .caution, size: .s28)
        }
        .mbCard()
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct CarBrandTermsView: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var terms: CarBrandContract.Terms
    var currency: Currency
    var onSigned: () -> Void
    @State private var pending: PendingAction?

    var body: some View {
        ScrollView { content }
            
            .scrollIndicators(.hidden)
            .mbScreen(title: terms.brand.name, subtitle: "Brand contract")
            .mbConfirm($pending)
    }

    private var content: some View {
        let t: CarBrandContract.Terms = terms
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            Text(t.brand.blurb).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 0) {
                Text("Terms").mbText(.cardTitle).padding(.bottom, MB.Space.xs)
                MBRow(title: "Term") { Text("\(t.years) years").mbText(.rowFigure) }
                MBRow(title: "Dealer margin", subtitle: "Taken off the list price on every invoice.") { Text(Figures.percent(t.margin, decimals: 1)).mbText(.rowFigure) }
                MBRow(title: "Volume bonus", subtitle: "Of the list value you sold, paid after a yearly review if you reach the target.") { Text(Figures.percent(t.bonus, decimals: 1)).mbText(.rowFigure) }
                MBRow(title: "Yearly target") { Text("\(t.target) cars").mbText(.rowFigure) }
                MBRow(title: "Leaving early", subtitle: "Less the later you leave.") { Text(currency.compact(t.exitPenalty)).mbText(.rowFigure) }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Minimum standards").mbText(.cardTitle).padding(.bottom, MB.Space.xs)
                ForEach(t.standards) { (s: CarBrandContract.Standard) in CarStandardRow(standard: s) }
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Range").mbText(.cardTitle)
                WrapRow(spacing: MB.Space.s) {
                    ForEach(t.brand.models, id: \.name) { m in MBChip(title: m.name, action: {}).allowsHitTesting(false) }
                }
            }
            signButton(t)
        }
        .padding(MB.Space.l)
    }

    @ViewBuilder private func signButton(_ t: CarBrandContract.Terms) -> some View {
        if t.allMet {
            MBConfirmButton(title: "Sign", doneTitle: "Signed", tone: .gold) { sign(t) }
        } else {
            VStack(spacing: MB.Space.xs) {
                MBConfirmButton(title: "Sign", doneTitle: "Signed", tone: .gold) {}
                    .disabled(true)
                    .overlay { Color.clear.contentShape(Rectangle()).onTapGesture { refuse() } }
                Text("Standards not met").mbText(.caption, color: MB.loss)
            }
        }
    }

    private func refuse() {
        MBHaptics.play(.refuse)
        MBSound.play(.refuse)
        store.show("Standards not met", tone: "warn")
    }

    private func sign(_ t: CarBrandContract.Terms) {
        let id: String = terms.brand.id
        let r = store.act { $0.carBrandSign(companyID: companyID, brandID: id) }
        switch r {
        case .applied?:
            store.show("Signed with \(t.brand.name).", tone: "good")
            onSigned()
            dismiss()
        case .refused(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        case .unchanged?, nil:
            break
        }
    }
}

struct CarContractView: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var active: CarBrandContract.Active
    var currency: Currency
    var signed = false
    @State private var pending: PendingAction?

    var body: some View {
        let a = active
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let o = a.offer { renewal(o) }
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Contract").mbText(.cardTitle)
                    Spacer(minLength: MB.Space.s)
                    if signed { MBSeal(text: "Signed") }
                }
                .padding(.bottom, MB.Space.xs)
                MBRow(title: "Brand") { Text(a.brand.name).mbText(.rowFigure) }
                MBRow(title: "Ends", subtitle: "\(a.weeksLeft.weeksText) left") { Text(GameCalendar.dateString(week: a.end, dayOffset: 0)).mbText(.rowFigure) }
                MBRow(title: "Dealer margin") { Text(Figures.percent(a.margin, decimals: 1)).mbText(.rowFigure) }
                MBRow(title: "Volume bonus") { Text(Figures.percent(a.bonus, decimals: 1)).mbText(.rowFigure) }
            }
            results(a)
            VStack(alignment: .leading, spacing: 0) {
                Text("Standards").mbText(.cardTitle).padding(.bottom, MB.Space.xs)
                ForEach(a.standards) { (s: CarBrandContract.Standard) in CarStandardRow(standard: s) }
            }
            Button { askToLeave(a) } label: { Text("Leave the contract").frame(maxWidth: .infinity) }
                .buttonStyle(MBQuietButtonStyle(role: .cancel))
        }
        .mbConfirm($pending)
    }

    private func results(_ a: CarBrandContract.Active) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Results this year").mbText(.cardTitle)
            HStack(spacing: MB.Space.l) {
                MBRingGauge(value: a.pace, label: "Pace", tone: a.pace >= 1 ? .gain : (a.pace >= 0.6 ? .brass : .loss), size: .s64,
                            centre: NumberStyle.home.number(a.pace, decimals: 2))
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Pace").mbText(.name)
                    Text("\(a.sold) of \(a.target) cars this year").mbText(.caption, color: MB.inkSoft)
                }
            }
            ForEach(0..<a.warnings, id: \.self) { (n: Int) in
                MBRow(title: "Warning \(n + 1) of 2", subtitle: "A second warning ends the contract.",
                      leading: { Circle().fill(MB.caution).frame(width: 10, height: 10) })
            }
            if let r = a.last {
                MBRow(title: "Last review", subtitle: r.outcome) { Text(Figures.percent(r.ratio, decimals: 0) + " of target").mbText(.rowFigure) }
                if r.bonus > 0 {
                    MBRow(title: "Bonus paid") { MBMoney(amount: r.bonus, currency: currency, role: .rowFigure, kind: .change) }
                }
            }
        }
    }

    private func renewal(_ o: CarBrandContract.Offer) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Renewal offer").mbText(.cardTitle).padding(.bottom, MB.Space.xs)
            Text("\(active.brand.name) is happy with your results and offers a new term.").mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, MB.Space.s)
            MBRow(title: "New term") { Text("\(o.years) years").mbText(.rowFigure) }
            MBRow(title: "Dealer margin") { Text(Figures.percent(o.margin, decimals: 1)).mbText(.rowFigure) }
            MBRow(title: "Yearly target") { Text("\(o.target) cars").mbText(.rowFigure) }
            HStack(spacing: MB.Space.m) {
                Button("Not now") { decline() }.buttonStyle(MBQuietButtonStyle())
                Button("Renew") { renew() }.buttonStyle(MBPrimaryButtonStyle(size: .regular))
            }
            .padding(.top, MB.Space.m)
        }
        .mbCard()
    }

    private func decline() {
        let r: Void? = store.act { $0.carBrandDeclineRenewal(companyID: companyID) }
        if r != nil { store.show("Renewal declined.", tone: "n") }
        else { MBHaptics.play(.refuse); store.show("The day is turning. Try again in a moment.", tone: "warn") }
    }

    private func renew() {
        let r = store.act { $0.carBrandRenew(companyID: companyID) }
        switch r {
        case .applied?: store.show("Contract renewed.", tone: "good")
        case .refused(let why)?: MBHaptics.play(.refuse); store.show(why, tone: "warn")
        case .unchanged?, nil: break
        }
    }

    private func askToLeave(_ a: CarBrandContract.Active) {
        let amount: String = currency.compact(a.exitPenalty)
        let message: String = "You pay \(amount) and the contract with \(a.brand.name) ends now. Cars you already have stay yours. You can order from the distributor again."
        pending = PendingAction(title: "Leave the brand contract?", message: message, button: "leave \u{00B7} penalty \(amount)", destructive: true, tone: .danger, icon: "xmark.octagon") {
            let r = store.act { $0.carBrandLeave(companyID: companyID) }
            switch r {
            case .applied?: store.show("You left the contract.", tone: "n")
            case .refused(let why)?: MBHaptics.play(.refuse); store.show(why, tone: "warn")
            case .unchanged?, nil: break
            }
        }
    }
}
