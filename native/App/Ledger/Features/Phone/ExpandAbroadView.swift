import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Simulation

struct AbroadOptionsView: View {
    @EnvironmentObject var store: GameStore
    var companyID: Int
    @State private var chosen: String?
    @State private var pending: PendingAction?

    init(companyID: Int, country: String? = nil) {
        self.companyID = companyID
        _chosen = State(initialValue: country)
    }

    private let columns: [TableColumn] = [
        TableColumn(title: "Country"), TableColumn(title: "Start-up", width: 84), TableColumn(title: "Weeks", width: 46)
    ]

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let options = e.abroadOptions(companyID: companyID)
            let have = Set(Abroad.foreignCountries(e.state))
            let weak = co.reputation < 35
            let liquid = Payments.liquid(e.state)
            let pick: Abroad.Option? = options.first { $0.countryCode == chosen }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HeroFigure(label: "Cash and savings", value: e.homeCurrency.tidyDisplay(liquid), note: "Registration and share capital come from this.")
                    if weak {
                        InfoLine("The brand is too weak to start abroad yet.", title: "Brand too weak",
                                 full: "Build \(co.name)'s reputation at home first. A new company starts low, so this usually clears after its first weeks of trading.", tint: Theme.caution)
                    }
                    countryTable(e, options, have, liquid)
                    if let pick { detail(e, co, pick, liquid: liquid, weak: weak) }
                    InfoLine("Brand carried over: about 55% of reputation, 40% of awareness.", title: "Expanding abroad",
                             full: "\(co.name)'s brand carries over in part. Each country sets new rules from time to time; a head-office desk for that country handles them. Without one, a late change is fined.")
                }
                .padding(.horizontal, 18).padding(.top, 4).padding(.bottom, 20)
                .frame(maxWidth: 760).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .appScreen(title: "Where to?", subtitle: "Pick the country for \(co.name)", tab: .company)
            .confirmAction($pending)
        } else {
            EmptyState(glyph: Glyph.world, title: "Nothing to expand yet", message: "Your first week's data arrives on Monday. Then you can pick a country here.")
                .padding(.horizontal, 18).frame(maxWidth: .infinity, maxHeight: .infinity).ledgerBackground()
        }
    }

    @ViewBuilder private func countryTable(_ e: GameEngine, _ options: [Abroad.Option], _ have: Set<String>, _ liquid: Double) -> some View {
        if options.isEmpty {
            EmptyState(glyph: Glyph.world, title: "This trade cannot be opened in any other country.", centered: false)
        } else {
            SharpTable {
                TableHeader(columns: columns)
                ForEach(options, id: \.countryCode) { o in
                    let cur = e.context.currency(o.countryCode, e.state)
                    let short: Bool = o.estimatedStartCost > liquid
                    TableRow(columns: columns, title: o.name, note: have.contains(o.countryCode) ? "You operate here" : (o.hasDesk ? "Head-office desk" : ""),
                             values: [cur.tidyShort(o.estimatedStartCost), "\(Int(o.registrationWeeks))"],
                             valueTints: [short ? Theme.caution : Theme.ivory, Theme.ivoryMuted],
                             selected: chosen == o.countryCode) { chosen = o.countryCode }
                }
            }
        }
    }

    private func detail(_ e: GameEngine, _ co: Company, _ o: Abroad.Option, liquid: Double, weak: Bool) -> some View {
        let cur = e.context.currency(o.countryCode, e.state)
        let affordable = o.estimatedStartCost <= liquid
        let deskNote = o.hasDesk ? "Your head-office desk there speeds registration up." : "Slower without a head-office desk there."
        return CardSection("Open in \(o.name)") {
            RowLine(glyph: Glyph.clock, title: "Registration about \(Int(o.registrationWeeks)) weeks", subtitle: deskNote)
            CardLine()
            RowLine(glyph: affordable ? Glyph.check : Glyph.warning, tint: affordable ? Theme.gain : Theme.caution,
                    title: affordable ? "Covered by cash and savings" : "More than your cash and savings today",
                    subtitle: affordable ? "" : "Registration would fail until you have the money.")
            PrimaryAction(title: "Register in \(o.name) for about \(cur.tidyShort(o.estimatedStartCost))",
                          blockedReason: weak ? "Build the brand's reputation at home first." : nil) { register(co, o, cur) }
        }
    }

    private func register(_ co: Company, _ o: Abroad.Option, _ cur: Currency) {
        pending = PendingAction(title: "Register \(co.name) in \(o.name)?",
                                message: "Start-up cost about \(cur.tidyDisplay(o.estimatedStartCost)), taken from your own cash and savings once the company is registered. It is a separate limited company that must finish the foreign registration (about \(Int(o.registrationWeeks)) weeks) and get local permits before it opens. " + (o.hasDesk ? "" : "Without a head-office desk for \(o.name), new local rules can bring fines. ") + "Most new foreign operations run at a loss for a while.",
                                button: "Register", amount: o.estimatedStartCost, currency: cur) {
            switch store.act({ $0.expandAbroad(companyID: co.id, countryCode: o.countryCode) }) {
            case .success(let id)?: Haptics.success(); store.show("Registered in \(o.name). Complete the registration, then open.", tone: "good"); store.openCompany(id)
            case .failure(.brandTooWeak)?: Haptics.warning(); store.show("The brand is too weak to go abroad yet.", tone: "warn")
            case .failure(.banned(let why))?: store.show(why, tone: "bad")
            case .failure(.cannotStart(_))?: Haptics.warning(); store.show("It could not be started: check your cash for the registration costs.", tone: "warn")
            case .failure(.notOpen)?: store.show("The company must be open to expand.", tone: "warn")
            default: store.show("Not possible there.", tone: "warn")
            }
        }
    }
}
