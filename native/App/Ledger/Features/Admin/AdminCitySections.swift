import SwiftUI
import Countries

struct AdminCityNotices: View {
    let model: AdminCityModel

    var body: some View {
        if let failure = model.failure { AdminBanner(text: failure, tint: MB.loss) }
        if let saved = model.saved { AdminBanner(text: saved, tint: MB.gain) }
    }
}

struct AdminTownPicker: View {
    @Bindable var model: AdminCityModel

    var body: some View {
        let towns: [AdminCityState.Town] = model.state?.cities ?? []
        if towns.count > 1 {
            MBSegmented(selection: Binding(get: { model.town?.city ?? "" }, set: { model.city = $0 }),
                        items: towns.map(\.city),
                        title: { (id: String) -> String in towns.first { $0.city == id }?.name ?? id },
                        label: "Town")
        }
    }
}

struct AdminFigureRow: View {
    var title: String
    var value: String
    var tint: Color = MB.ink
    var dot: Color? = nil

    var body: some View {
        HStack(spacing: MB.Space.s) {
            if let dot { Circle().fill(dot).frame(width: MB.Space.s, height: MB.Space.s) }
            Text(title).mbText(.caption, color: MB.ink)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.smallFigure, color: tint)
        }
        .padding(.vertical, MB.Space.xxs)
        .accessibilityElement(children: .combine)
    }
}

struct AdminCitySection: View {
    let model: AdminCityModel

    var body: some View {
        AdminCityNotices(model: model)
        AdminTownPicker(model: model)
        if let town = model.town {
            places(town)
            people(town)
            border(town)
        } else {
            AdminCard { Text("No town figures yet.").mbText(.body, color: MB.inkSoft) }
        }
    }

    private func places(_ town: AdminCityState.Town) -> some View {
        AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Places in " + town.name).mbText(.caption, color: MB.inkSoft)
                Text(town.total.formatted()).mbText(.screenTitle)
                split(town)
                AdminFigureRow(title: "Used", value: town.used.formatted(), dot: MB.brass)
                AdminFigureRow(title: "Ready to rent", value: town.ready.formatted(), dot: MB.gain)
                AdminFigureRow(title: "Free plots", value: town.plots.formatted(), dot: MB.inkFaint)
            }
        }
        .accessibilityIdentifier("admin-city-places")
    }

    private func split(_ town: AdminCityState.Town) -> some View {
        GeometryReader { geo in
            let total = Double(max(1, town.used + town.ready + town.plots))
            HStack(spacing: MB.Space.xxs) {
                MB.brass.frame(width: geo.size.width * Double(town.used) / total)
                MB.gain.frame(width: geo.size.width * Double(town.ready) / total)
                MB.inkFaint
            }
        }
        .frame(height: MB.Space.s)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    private func people(_ town: AdminCityState.Town) -> some View {
        AdminCard {
            VStack(spacing: 0) {
                AdminFigureRow(title: "Players in the city", value: town.players.formatted())
                AdminFigureRow(title: "Companies, players", value: town.playerCompanies.formatted())
                AdminFigureRow(title: "Companies, the game", value: town.gameCompanies.formatted())
            }
        }
    }

    private func border(_ town: AdminCityState.Town) -> some View {
        let busy: Int = model.state?.busyPercent ?? 0
        return AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Border limit").mbText(.caption, color: MB.inkSoft)
                AdminFigureRow(title: "Streets built", value: Figures.percentPoints(Double(town.streetsPercent), decimals: 0))
                MBProgressBar(fraction: Double(town.streetsPercent) / 100, tint: MB.brass)
                AdminFigureRow(title: "Places used", value: Figures.percentPoints(Double(town.usedPercent), decimals: 0) + " of " + Figures.percentPoints(Double(busy), decimals: 0))
                MBProgressBar(fraction: Double(town.usedPercent) / 100, tint: MB.brass)
                    .overlay {
                        GeometryReader { geo in
                            Rectangle().fill(MB.ink).frame(width: 2).offset(x: geo.size.width * Double(busy) / 100)
                        }
                    }
                if let weeks = town.weeksToFull, let next = model.state?.candidate, town.usedPercent < busy {
                    Text("At this pace \(town.name) is full in about \(weeks) \(weeks == 1 ? "week" : "weeks"). Then \(next.name) can open.")
                        .mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct AdminTownSection: View {
    let model: AdminCityModel
    @Binding var pending: PendingAction?

    var body: some View {
        AdminCityNotices(model: model)
        if let state = model.state, let next = state.next {
            AdminCard {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(next.name).mbText(.screenTitle)
                    Text("Announced. Opens \(Date(timeIntervalSince1970: next.opensAt).formatted(date: .abbreviated, time: .shortened)).")
                        .mbText(.caption, color: MB.inkSoft)
                }
            }
        } else if let state = model.state, let candidate = state.candidate {
            head(candidate)
            rule(state)
            notice(state, candidate)
            announce(state, candidate)
        } else {
            AdminCard { Text(model.state == nil ? "No town figures yet." : "All towns are open.").mbText(.body, color: MB.inkSoft) }
        }
    }

    private func head(_ candidate: AdminCityState.Candidate) -> some View {
        let size: String = candidate.population >= 500_000 ? "Big city" : candidate.population >= 100_000 ? "City" : "Town"
        return AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                townPicture
                Text(candidate.name).mbText(.screenTitle)
                Text("\(size), about \(candidate.places.formatted()) places").mbText(.caption, color: MB.inkSoft)
            }
        }
    }

    private var townPicture: some View {
        Color.clear
            .frame(height: 120)
            .overlay { GeometryReader { (geo: GeometryProxy) in BrandPhoto(source: ArtAsset.source("account.city"), size: geo.size, icon: .building) } }
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous))
            .accessibilityHidden(true)
    }

    private func newest(_ state: AdminCityState) -> AdminCityState.Town? { state.cities.first { $0.city == state.newest } }

    private func met(_ state: AdminCityState) -> Bool {
        newest(state).map { $0.atBorder && $0.usedPercent >= state.busyPercent } ?? false
    }

    private func rule(_ state: AdminCityState) -> some View {
        let town = newest(state)
        return AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("The rule for opening by itself").mbText(.caption, color: MB.inkSoft)
                if let town {
                    AdminFigureRow(title: town.name + " at its border", value: town.atBorder ? "Yes" : "Not yet, " + Figures.percentPoints(Double(town.streetsPercent), decimals: 0),
                                   tint: town.atBorder ? MB.gain : MB.caution)
                    AdminFigureRow(title: Figures.percentPoints(Double(state.busyPercent), decimals: 0) + " of places used", value: town.usedPercent >= state.busyPercent ? "Yes" : "Not yet, " + Figures.percentPoints(Double(town.usedPercent), decimals: 0),
                                   tint: town.usedPercent >= state.busyPercent ? MB.gain : MB.caution)
                }
                AdminFigureRow(title: "No other town opening", value: "Yes", tint: MB.gain)
            }
        }
    }

    private func notice(_ state: AdminCityState, _ candidate: AdminCityState.Candidate) -> some View {
        AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                AdminFigureRow(title: "Told to players", value: "Today")
                AdminFigureRow(title: candidate.name + " opens in", value: "\(state.noticeDays) game days")
                Text("It cannot be closed again.").mbText(.caption, color: MB.inkSoft)
            }
        }
    }

    private func announce(_ state: AdminCityState, _ candidate: AdminCityState.Candidate) -> some View {
        let early: Bool = !met(state)
        return VStack(spacing: MB.Space.s) {
            Button("Announce \(candidate.name) now") {
                pending = PendingAction.online(title: early ? "Open \(candidate.name) early?" : "Announce \(candidate.name)?",
                                               effect: (early ? "the rule is not met yet. " : "") + "\(candidate.name) opens in \(state.noticeDays) game days for every player and cannot be closed again.",
                                               button: "Announce", destructive: early) { model.announceNextTown(early: early, name: candidate.name) }
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(model.busy)
            .accessibilityIdentifier("admin-town-announce")
            Text("You will be asked once more.").mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity)
    }
}

struct AdminShopTaxSection: View {
    let model: AdminCityModel
    @Binding var pending: PendingAction?
    @State private var chosen: Double?
    @Environment(GameStore.self) private var store

    private func weekly(_ amount: Int?) -> String { amount.map { store.unitPrice(Double($0)) + " a week" } ?? "No payment yet" }

    var body: some View {
        AdminCityNotices(model: model)
        AdminTownPicker(model: model)
        if let town = model.town {
            let current: Int = town.shopNext ?? town.shopPermille
            let permille: Int = Int((chosen ?? Double(current)).rounded())
            AdminCard {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("Share of weekly profit").mbText(.caption, color: MB.inkSoft)
                    Text(percent(permille)).mbText(.screenTitle)
                    MBSlider(value: Binding(get: { chosen ?? Double(current) }, set: { chosen = $0 }), range: 0...80, step: 5,
                             marks: [MBSliderMark(value: 0, label: "0%"), MBSliderMark(value: 80, label: "8%")], label: "Small shop tax")
                        .accessibilityIdentifier("admin-tax-slider")
                }
            }
            AdminCard {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("Small shop means under 200 m\u{00B2}").mbText(.caption, color: MB.inkSoft)
                    AdminFigureRow(title: "Shops of players that pay", value: town.shops.formatted())
                    AdminFigureRow(title: "A normal shop pays", value: weekly(town.shopPays))
                    AdminFigureRow(title: "City budget gets", value: weekly(town.shopBudget))
                }
            }
            AdminCard {
                VStack(spacing: 0) {
                    AdminFigureRow(title: "Now", value: percent(town.shopPermille))
                    if let next = town.shopNext { AdminFigureRow(title: "Already set", value: percent(next)) }
                    AdminFigureRow(title: "New rate starts", value: "in 7 game days")
                    AdminFigureRow(title: "Shop owners are told", value: "Today")
                }
            }
            VStack(spacing: MB.Space.s) {
                Button("Set tax to " + percent(permille)) {
                    pending = PendingAction.online(title: "Set the small shop tax?", effect: "small shops in \(town.name) pay \(percent(permille)) of weekly profit from 7 game days on.",
                                                   button: "Set tax") {
                        model.setShopTax(city: town.city, permille: permille)
                        chosen = nil
                    }
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(model.busy || permille == current)
                .accessibilityIdentifier("admin-tax-set")
                Text("Shops run by the game pay the same.").mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity)
        } else {
            AdminCard { Text("No town figures yet.").mbText(.body, color: MB.inkSoft) }
        }
    }

    private func percent(_ permille: Int) -> String { Figures.percentPoints(Double(permille) / 10, decimals: 1) }
}
