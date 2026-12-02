import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct GivingView: View {
    @Environment(GameStore.self) var store
    @State private var pending: PendingAction?
    @State private var placeKey = ""
    @State private var endowment = 0

    var body: some View {
        ScrollView {
            if let e = store.engine {
                let places = e.givingPlaces
                let place = places.first { $0.key == placeKey } ?? places.first
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
    HStack(spacing: MB.Space.m) {
        MBIconView(.diamond, size: MB.Icon.m, color: MB.brass)
        Text("Giving back").mbText(.cardTitle)
    }
    Text("Gifts buy standing in a city; the foundation and your marks last.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
}
                    summary(e)
                    if let place {
                        MBCardSection(title: "Gifts", trailing: { cityPicker(places, current: place) }) {
                            VStack(alignment: .leading, spacing: 0) {
                                MBInfoLine("Standing in \(place.name): \(Words.level(place.standing, scale: .quality).lowercased()). It fades slowly.", title: "Standing",
                                         full: "More standing brings a little more demand to your companies in \(place.name). It fades slowly.")
                                    .padding(.bottom, MB.Space.s)
                                ForEach(Array(e.giftOptions.enumerated()), id: \.element.id) { n, g in
                                    if n > 0 { MBHairline() }
                                    giftRow(e, g, place)
                                }
                            }
                        }
                    } else {
                        MBCardSection("Gifts") {
                            Text("You need a city to give to: open a company or choose a home city first.").mbText(.caption, color: MB.inkFaint)
                        }
                    }
                    foundationSection(e)
                    marksSection(e)
                }
                .padding(.horizontal, MB.Space.page).padding(.top, MB.Space.s).padding(.bottom, MB.Space.page)
                .frame(maxWidth: 900).frame(maxWidth: .infinity)
            }
        }
        .scrollIndicators(.hidden)
        
        .mbScreen(title: "Giving back", subtitle: "Gifts, sponsorships and your foundation")
        .mbConfirm($pending)
    }

    private func summary(_ e: GameEngine) -> some View {
        let cur = e.homeCurrency
        let f = e.foundation
        return MBFigureGrid(items: [
            MBFigureItem(label: "Your cash", value: cur.tidyShort(e.state.cash), note: "gifts come from you, not a company"),
            MBFigureItem(label: "Gifts made", value: "\(e.givingMarks.count)", note: "\(e.givingMarks.filter { $0.yearly }.count) renew each year"),
            MBFigureItem(label: "Foundation", value: f.map { cur.tidyShort($0.capital) } ?? "None", note: f.map { "gave \(cur.tidyShort($0.given)) so far" } ?? "not started"),
        ])
        .mbCard()
    }

    private func cityPicker(_ places: [Giving.Place], current: Giving.Place) -> some View {
        Group {
            if places.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: MB.Space.xs) {
                        ForEach(places, id: \.key) { p in
                            MBChip(title: p.name, isSelected: p.key == current.key) { placeKey = p.key }
                        }
                    }
                }
            } else {
                Text(current.name).mbText(.caption, color: MB.inkFaint)
            }
        }
    }

    private static func liftWord(_ v: Double) -> String { v < 5 ? "a little" : v < 10 ? "some" : v < 20 ? "a good deal" : "a great deal" }

    private static func legacyWord(_ v: Double) -> String { v < 20 ? "A short" : v < 100 ? "A lasting" : "A lasting, great" }

    private func giftRow(_ e: GameEngine, _ g: Giving.Gift, _ place: Giving.Place) -> some View {
        let cur = e.homeCurrency
        let cost = e.giftCost(g.id)
        let done = e.giftDone(g.id, place: place)
        let short = e.state.cash < cost
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(g.name).mbText(.body, color: MB.ink)
                if g.yearly { MBStatusDot(text: "Every year", tint: MB.brass) }
                Spacer(minLength: 8)
                Text(cur.tidyShort(cost) + (g.yearly ? " / yr" : "")).mbText(.rowFigure, color: short && !done ? MB.loss : MB.ink)
            }
            Text(g.detail.tidyMoney).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            Text("Adds \(Self.liftWord(g.standing)) to your standing in \(place.name) · \(Self.legacyWord(g.legacy)) legacy").mbText(.caption, color: MB.inkSoft)
            if done {
                Text("Done in \(place.name).").mbText(.caption, color: MB.gain)
            } else {
                Button(g.yearly ? "Sponsor" : "Give") {
                    pending = PendingAction(
                        title: "\(g.name) in \(place.name)?",
                        message: "Costs \(cur.tidyDisplay(cost)) from your own cash" + (g.yearly ? ", and again every year; if you cannot pay one year the sponsorship ends." : ", once.")
                            + " Your standing in \(place.name) rises \(Self.liftWord(g.standing)) and it adds to your legacy. It cannot be undone, and there is no financial return except the small demand lift in that city.",
                        button: g.yearly ? "Sponsor" : "Give", destructive: true) { give(g, place) }
                }.buttonStyle(MBSecondaryButtonStyle()).disabled(short)
                if short { Text("Short by \(cur.tidyShort(cost - e.state.cash)).").mbText(.caption, color: MB.inkFaint) }
            }
        }.padding(.vertical, MB.Space.m)
    }

    private func give(_ g: Giving.Gift, _ place: Giving.Place) {
        guard let r = store.act({ $0.give(giftID: g.id, countryCode: place.countryCode, cityID: place.cityID) }) else { return }
        switch r {
        case .ok: store.show("\(store.engine?.givingMarks.first?.name ?? g.name). Standing in \(place.name) rose.", tone: "good")
        case .notEnoughCash: MBHaptics.play(.refuse); store.show("Not enough cash for that gift.", tone: "warn")
        case .alreadyDone: store.show("Already done there.", tone: "warn")
        case .unknown: store.show("That gift is not available.", tone: "warn")
        }
    }

    @ViewBuilder private func foundationSection(_ e: GameEngine) -> some View {
        let cur = e.homeCurrency
        MBCardSection("Foundation") {
            if let f = e.foundation {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    FlatRow(label: "Endowment", value: cur.tidyShort(f.capital), rule: false)
                    FlatRow(label: "Given so far", value: cur.tidyShort(f.given))
                    FlatRow(label: "Next yearly grant", value: cur.tidyShort(f.capital * 0.04), sub: "about 4% of the endowment, spread over the cities you work in")
                    Text("The capital stays; only the yearly grant is given. It adds legacy and goodwill every year and cannot be withdrawn.").mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                let steps = [1.0, 5, 20, 50].map { e.homeCurrency.scaledPrice($0 * 1e6) }.map { ($0 / 1000).rounded() * 1000 }
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    MBInfoLine("Give once; about 4% of it goes out every year, for good.", title: "Endowment",
                             full: "Put money in once and it gives about 4% of the endowment every year, for good. Your name goes on it, and your legacy and image grow. The money is gone from your cash for good.", tint: MB.inkSoft)
                    MBSegmented(selection: $endowment, items: Array(steps.indices), title: { cur.tidyShort(steps[$0]) }, label: "Endowment")
                    let amount = steps[min(endowment, steps.count - 1)]
                    Text("Yearly grant: about \(cur.tidyShort(amount * 0.04)).").mbText(.caption, color: MB.inkFaint)
                    Button("Start the foundation") {
                        pending = PendingAction(
                            title: "Endow a foundation with \(cur.tidyShort(amount))?",
                            message: "\(cur.tidyDisplay(amount)) leaves your cash for good. It then gives about \(cur.tidyDisplay(amount * 0.04)) a year to schools, clubs and people in need in the cities you work in. It adds legacy and improves your public image. You cannot take the money back or add to it later.",
                            button: "Start the foundation", destructive: true) {
                            switch store.act({ $0.startFoundation(amount: amount) }) {
                            case .ok?: store.show("The foundation is started with \(cur.tidyShort(amount)).", tone: "good")
                            case .notEnoughCash?: MBHaptics.play(.refuse); store.show("Not enough cash for that endowment.", tone: "warn")
                            case .alreadyDone?: store.show("You already have a foundation.", tone: "warn")
                            default: store.show("It could not be started.", tone: "warn")
                            }
                        }
                    }.buttonStyle(MBSecondaryButtonStyle()).disabled(e.state.cash < amount)
                    if e.state.cash < amount { Text("Short by \(cur.tidyShort(amount - e.state.cash)).").mbText(.caption, color: MB.inkFaint) }
                }
            }
        }
    }

    @ViewBuilder private func marksSection(_ e: GameEngine) -> some View {
        let marks = e.givingMarks
        MBCardSection("Your marks") {
            if marks.isEmpty {
                Text("Nothing yet. Each gift leaves a named mark here and in your legacy.").mbText(.caption, color: MB.inkFaint)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(marks.enumerated()), id: \.offset) { n, m in
                        if n > 0 { MBHairline() }
                        HStack(alignment: .firstTextBaseline) {
                            Text(m.name).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Text((m.yearly ? "Yearly · " : "") + GameCalendar.dateString(week: m.week)).mbText(.caption, color: MB.inkFaint)
                        }.padding(.vertical, MB.Space.s)
                    }
                }
            }
        }
    }
}
