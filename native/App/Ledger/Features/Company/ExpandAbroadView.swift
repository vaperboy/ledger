import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Simulation

struct AbroadSummary: ScreenSummary {
    struct OptionLine: Equatable, Sendable, Identifiable {
        var code: String
        var name: String
        var costText: String
        var cost: Double
        var weeks: Int
        var note: String
        var affordable: Bool
        var hasDesk: Bool
        var currencyCode: String
        var id: String { code }
    }

    var found: Bool
    var companyName: String
    var weakBrand: Bool
    var liquid: Double
    var homeCurrencyCode: String
    var options: [OptionLine]

    static func make(_ e: GameEngine, companyID: Int) -> AbroadSummary {
        guard let co = e.state.company(companyID), co.status == .open else {
            return AbroadSummary(found: false, companyName: "", weakBrand: false, liquid: 0, homeCurrencyCode: "", options: [])
        }
        let liquid = Payments.liquid(e.state)
        let have = Set(Abroad.foreignCountries(e.state))
        let options = e.abroadOptions(companyID: companyID).map { (o: Abroad.Option) -> OptionLine in
            let cur = e.context.currency(o.countryCode, e.state)
            return OptionLine(
                code: o.countryCode,
                name: o.name,
                costText: cur.compact(o.estimatedStartCost),
                cost: o.estimatedStartCost,
                weeks: Int(o.registrationWeeks),
                note: have.contains(o.countryCode) ? "You operate here" : (o.hasDesk ? "Head-office desk" : ""),
                affordable: o.estimatedStartCost <= liquid,
                hasDesk: o.hasDesk,
                currencyCode: cur.country.code
            )
        }
        return AbroadSummary(
            found: true,
            companyName: co.name,
            weakBrand: co.reputation < 35,
            liquid: liquid,
            homeCurrencyCode: e.homeCurrency.country.code,
            options: options
        )
    }
}

struct AbroadOptionsView: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var chosen: String?
    @State private var pending: PendingAction?
    @State private var showsInfo = false

    init(companyID: Int, country: String? = nil) {
        self.companyID = companyID
        _chosen = State(initialValue: country)
    }

    private var summary: AbroadSummary? {
        store.summary("abroad.\(companyID)") { (e: GameEngine) -> AbroadSummary in AbroadSummary.make(e, companyID: companyID) }
    }

    var body: some View {
        MBScroll {
            if let s = summary, s.found, let e = store.engine {
                content(s, e)
            } else {
                MBEmptyState.nothingFound(title: "This company is no longer open, so it cannot expand.")
            }
        }
        .mbScreen(title: "Where to?", subtitle: summary.map { "Pick the country for \($0.companyName)" } ?? "", accent: MBAccent.brass, showsBack: true)
        .mbConfirm($pending)
        .mbSheet(isPresented: $showsInfo, title: "Expanding abroad") {
            Text("\(summary?.companyName ?? "")'s brand carries over in part. Each country sets new rules from time to time; a head-office desk for that country handles them. Without one, a late change is fined.")
                .mbText(.body, color: MB.inkSoft)
                .padding(MB.Space.m)
        }
    }

    private func content(_ s: AbroadSummary, _ e: GameEngine) -> some View {
        let cur = e.homeCurrency
        let picked = s.options.first { $0.code == chosen }
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBHeroFigure(label: "Cash and savings", amount: s.liquid, currency: cur, unit: s.homeCurrencyCode, delta: nil,
                         deltaCaption: "Registration and share capital come from this.")
                .padding(MB.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()

            if s.weakBrand {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    MBStatusPill(text: "Brand too weak", state: .tight)
                    Text("Build \(s.companyName)'s reputation at home first. A new company starts low, so this usually clears after its first weeks of trading.")
                        .mbText(.body, color: MB.inkSoft)
                }
                .padding(MB.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
            }

            VStack(alignment: .leading, spacing: 0) {
                if s.options.isEmpty {
                    MBEmptyState.nothingYet(title: "This trade cannot be opened in any other country.")
                } else {
                    ForEach(s.options) { o in
                        countryRow(o, selected: chosen == o.code)
                    }
                }
            }
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()

            if let p = picked {
                detail(s, e, p)
                    .id(p.code)
                    .transition(.mbCard)
            }

            HStack(alignment: .center, spacing: MB.Space.s) {
                Text("Part of your good name and how well known you are comes with you.")
                    .mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: 0)
                MBRoundButton(icon: .info, label: "Expanding abroad") { showsInfo = true }
            }
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.bottom, MB.Space.m)
    }

    private func countryRow(_ o: AbroadSummary.OptionLine, selected: Bool) -> some View {
        Button {
            withAnimation(MBMotion.enter) { chosen = o.code }
            MBHaptics.play(.select)
            MBSound.play(.select)
        } label: {
            MBRow(title: o.name, subtitle: "\(o.weeks.weeksText) to register" + (o.note.isEmpty ? "" : " · " + o.note)) {
                Text(o.costText).mbText(.rowFigure, color: o.affordable ? MB.ink : MB.caution)
            }
            .padding(MB.Space.s)
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: MB.Radius.card)
                    .fill(selected ? MB.selectedTop : Color.clear)
                    .overlay {
                        RoundedRectangle(cornerRadius: MB.Radius.card)
                            .strokeBorder(selected ? MB.selectedEdge : Color.clear, lineWidth: MB.Stroke.hair)
                    }
            }
            .animation(MBMotion.enter, value: selected)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("abroad-country-\(o.code)")
    }

    private func detail(_ s: AbroadSummary, _ e: GameEngine, _ o: AbroadSummary.OptionLine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Open in \(o.name)").mbText(.cardTitle, color: MB.ink)
            MBRow(title: "Registration about \(o.weeks) weeks",
                  subtitle: o.hasDesk ? "Your head-office desk there speeds registration up." : "Slower without a head-office desk there.") {
                MBIconView(.hourglass, size: 20, color: MB.inkSoft)
            }
            MBRow(title: "Cost about \(o.costText)",
                  subtitle: o.affordable ? "Covered by your cash and savings." : "More than your cash and savings today.") {
                MBIconView(o.affordable ? .check : .warning, size: 20, color: o.affordable ? MB.gain : MB.caution)
            }
            Button("Register in \(o.name)") { register(s, e, o) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(s.weakBrand || !o.affordable)
                .accessibilityIdentifier("abroad-register")
            if s.weakBrand {
                Text("Build the brand's reputation at home first.").mbText(.caption, color: MB.inkSoft)
            } else if !o.affordable {
                Text("Not enough cash and savings yet. Registration needs about \(o.costText).")
                    .mbText(.caption, color: MB.caution)
                    .accessibilityIdentifier("abroad-blocked")
            }
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func register(_ s: AbroadSummary, _ e: GameEngine, _ o: AbroadSummary.OptionLine) {
        let cur = e.context.currency(o.code, e.state)
        pending = PendingAction(title: "Register \(s.companyName) in \(o.name)?",
                                message: "Start-up cost about \(cur.amount(o.cost)), taken from your own cash and savings once the company is registered. It is a separate limited company that must finish the foreign registration (about \(o.weeks) weeks) and get local permits before it opens. " + (o.hasDesk ? "" : "Without a head-office desk for \(o.name), new local rules can bring fines. ") + "Most new foreign operations run at a loss for a while.",
                                button: "Register", amount: o.cost, currency: cur) {
            switch store.act({ $0.expandAbroad(companyID: companyID, countryCode: o.code) }) {
            case .success?: store.show("Registered in \(o.name). It opens once the registration is complete.", tone: "good")
            case .failure(.brandTooWeak)?: store.show("The brand is too weak to go abroad yet.", tone: "warn")
            case .failure(.banned(let why))?: store.show(why, tone: "bad")
            case .failure(.cannotStart(_))?: store.show("It could not be started: check your cash for the registration costs.", tone: "warn")
            case .failure(.notOpen)?: store.show("The company must be open to expand.", tone: "warn")
            default: store.show("Not possible there.", tone: "warn")
            }
        }
    }
}
