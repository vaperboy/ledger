import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct AgencyOfferPage: View {
    var companyID: Int
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var nerve: Agencies.Nerve?
    @State private var price: Double?
    @State private var jobs: Int?

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let currency: Currency = e.currency(for: co)
            let listed: Agencies.Listing? = e.agencyListing(agencyID: companyID)
            let most: Int = e.agencyCapacity(agencyID: companyID)
            let style: Agencies.Nerve = nerve ?? listed?.nerve ?? .safe
            let choices: [Double] = Agencies.priceChoices(currency)
            let asked: Double = price ?? listed?.price ?? choices[1]
            let count: Int = min(most, jobs ?? listed?.jobs ?? most)
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    Text(listed == nil ? "No offer up" : "Your offer is up").mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                    Text("You get \(Figures.percent(Agencies.agencyShare, decimals: 0)) of the price each time a player picks your ad. Your staff are paid either way.")
                        .mbText(.body, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    section("Ad style") {
                        WrapRow(spacing: MB.Space.s) {
                            ForEach(Agencies.Nerve.allCases, id: \.self) { (n: Agencies.Nerve) in
                                MBChip(title: MarketingPage.boldness(n).word, isSelected: n == style) { nerve = n }
                                    .accessibilityIdentifier("offer-style-\(n.rawValue)")
                            }
                        }
                        Text(style.hint).mbText(.caption, color: MB.inkSoft)
                    }
                    section("Price for \(style.weeks.weeksText)") {
                        WrapRow(spacing: MB.Space.s) {
                            ForEach(choices, id: \.self) { (p: Double) in
                                MBChip(title: currency.amount(p), isSelected: p == asked) { price = p }
                            }
                        }
                    }
                    section("Jobs a week") {
                        WrapRow(spacing: MB.Space.s) {
                            ForEach(1...max(1, most), id: \.self) { (n: Int) in
                                MBChip(title: "\(n)", isSelected: n == count) { jobs = n }
                                    .accessibilityIdentifier("offer-jobs-\(n)")
                            }
                        }
                        Text("Your team can do \(most) a week. More marketers and designers can do more.")
                            .mbText(.caption, color: MB.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button(listed == nil ? "Put my offer up" : "Save the changes") { save(Agencies.Listing(nerve: style, price: asked, jobs: count), "Your offer is up.") }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .disabled(listed == Agencies.Listing(nerve: style, price: asked, jobs: count))
                        .accessibilityIdentifier("offer-save")
                    if listed != nil {
                        Button("Take it down") { save(nil, "Your offer is down.") }
                            .buttonStyle(MBQuietButtonStyle(role: .cancel))
                            .accessibilityIdentifier("offer-remove")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .mbScreen(title: "Your ad offer", subtitle: co.name)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .mbScreen(title: "Your ad offer")
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.name).accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func save(_ listing: Agencies.Listing?, _ done: String) {
        let id: Int = companyID
        let res = store.act { $0.setAgencyListing(agencyID: id, listing: listing) }
        if case .refused(let why)? = res {
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
            return
        }
        if res != nil { store.show(done) }
    }
}
