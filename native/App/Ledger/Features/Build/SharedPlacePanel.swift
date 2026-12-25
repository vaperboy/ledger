import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import Simulation

enum PopupWords {
    static func name(_ kind: CityPopupKind) -> String {
        switch kind {
        case .foodtruck: return "Food truck"
        case .stall: return "Stall"
        case .christmas: return "Christmas"
        }
    }

    static func art(_ kind: CityPopupKind) -> String {
        switch kind {
        case .foodtruck: return "trade.foodtruck"
        case .stall: return "trade.kiosk"
        case .christmas: return "icon.gift"
        }
    }

    static func left(_ popup: CityPopup) -> String {
        let days: Int = max(1, Int((popup.secondsLeft(now: Date().timeIntervalSince1970) / 86_400).rounded(.up)))
        return "\(days) \(days == 1 ? "day" : "days") left"
    }
}

struct SharedPlacePanel<Standard: View>: View {
    var key: CityKey
    var place: CityPlaceRead
    var currency: Currency
    var close: () -> Void
    var showsExtras = true
    @ViewBuilder var standard: Standard
    @Environment(GameStore.self) private var store
    @State private var city: SharedBuildCity?
    @State private var centre: CityCentre?

    private var options: [SharedPlaceOption] { city.map { SharedPlaceOption.make(place, city: $0) } ?? [] }

    private var seen: CityCentreRow? {
        for option in options {
            if case .seeCentre(let row) = option { return row }
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let seen {
                centrePanel(seen)
            } else {
                standard
                if showsExtras { ForEach(Array(options.enumerated()), id: \.offset) { (_: Int, option: SharedPlaceOption) in extra(option) } }
            }
        }
        .task(id: place.id) { await load() }
    }

    private func load() async {
        city = nil
        centre = nil
        if case .loaded(let found) = await store.sharedBuildCity(key, cached: true) {
            city = found
            if found.centres.contains(where: { $0.placeID == place.id }) { centre = try? await OnlineBackend.shared.centreRead(place: place.id) }
        }
    }

    @ViewBuilder private func centrePanel(_ row: CityCentreRow) -> some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(row.name).mbFace(17, 800, MB.ink, .title).lineLimit(2)
                Text("Owned by \(row.mine ? "you" : row.owner ?? "a player"), \(place.place.floorM2 > 0 ? "\(place.place.floorM2)" : "\(place.place.landM2)") m\u{00B2}, \(row.units) units")
                    .mbFace(12, 500, MB.inkSoft).lineLimit(2)
            }
            Spacer(minLength: MB.Space.s)
            Button(action: close) {
                MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Close")
            .accessibilityIdentifier("city-place-close")
        }
        if !row.mine { AuthorSafetyButton(author: ContentAuthor(kind: .centre, ref: place.id, name: row.owner ?? "this player")) }
        if let anchor = centre?.units.first(where: { $0.anchor && !$0.free }) {
            SharedRow(title: anchor.company ?? "A company", detail: "Anchor shop, brings people in", trade: anchor.trade) { EmptyView() }
        }
        if row.free > 0, let unit = centre?.units.first(where: { $0.free && !$0.anchor }) {
            SharedRow(title: "\(row.free) \(row.free == 1 ? "unit" : "units") to rent", detail: "\(unit.m2) m\u{00B2} each, \(currency.amount(Double(unit.rent))) a month", dashed: true) { EmptyView() }
        }
        Button("Step inside") { store.push(.sharedBuild(.centre(countryCode: key.countryCode, cityID: key.cityID, placeID: place.id))) }
            .buttonStyle(BuildButtonStyle())
            .accessibilityIdentifier("city-centre-inside")
        Button("See the place") { store.push(.cityPlace(countryCode: key.countryCode, cityID: key.cityID, placeID: place.id)) }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier("city-see")
    }

    @ViewBuilder private func extra(_ option: SharedPlaceOption) -> some View {
        switch option {
        case .openCentre:
            button("Open a shopping centre", "city-centre-open", .centreSetup(countryCode: key.countryCode, cityID: key.cityID, placeID: place.id))
        case .seeCentre:
            EmptyView()
        case .startVenture:
            button("Build together", "city-venture-start", .ventureStart(countryCode: key.countryCode, cityID: key.cityID, placeID: place.id))
        case .seeVenture(let venture):
            button(venture.needsMySignature ? "Build together: your turn" : "Built together", "city-venture", .venture(id: venture.id))
        case .openPopup:
            if place.place.floorM2 == 0 {
                PopupPicker(key: key, placeID: place.id)
            } else {
                button("Open a pop-up", "city-popup-open", .popup(countryCode: key.countryCode, cityID: key.cityID, placeID: place.id))
            }
        case .seePopup(let popup):
            button("\(PopupWords.name(popup.kind)), \(PopupWords.left(popup))", "city-popup", .popup(countryCode: key.countryCode, cityID: key.cityID, placeID: place.id))
        }
    }

    private func button(_ title: String, _ identifier: String, _ route: SharedBuildRoute) -> some View {
        Button(title) { store.push(.sharedBuild(route)) }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier(identifier)
    }
}

struct PopupPicker: View {
    var key: CityKey
    var placeID: String
    var opened: () -> Void = {}
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var quotes: [CityPopupQuote]?
    @State private var problem: String?
    @State private var chosen: CityPopupKind?
    @State private var weeks = 1
    @State private var sending = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let problem {
                SharedProblem(why: problem) { Task { await load() } }
            } else if let quotes {
                picker(quotes)
            } else {
                SharedBusy()
            }
        }
        .task(id: placeID) { await load() }
    }

    private func load() async {
        problem = nil
        do { quotes = try await OnlineBackend.shared.popupQuote(place: placeID) } catch { problem = SharedBuildWords.refusal(error) }
    }

    private func money(_ value: Int) -> String { store.sharedCurrency()?.amount(Double(value)) ?? "\(value)" }

    @ViewBuilder private func picker(_ quotes: [CityPopupQuote]) -> some View {
        let open: [CityPopupQuote] = quotes.filter { $0.refusal == nil }
        let picked: CityPopupQuote? = open.first { $0.kind == chosen } ?? open.first
        HStack(spacing: MB.Space.s) {
            ForEach(quotes) { (quote: CityPopupQuote) in
                Button { chosen = quote.kind } label: {
                    VStack(spacing: MB.Space.xxs) {
                        MBArt(.file(PopupWords.art(quote.kind)), contentMode: .fit).frame(height: 44).accessibilityHidden(true)
                        Text(PopupWords.name(quote.kind)).mbFace(12, 700, MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                        Text(quote.refusal == nil ? "\(money(quote.weekly)) for \(RealTimeWords.days(1))" : "Not now").mbFace(11, 600, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .padding(MB.Space.xs)
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                    .overlay(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(quote.kind == picked?.kind ? MB.brass : MB.inkSoft.opacity(0.3), lineWidth: MB.Stroke.rim))
                }
                .buttonStyle(MBPressStyle())
                .disabled(quote.refusal != nil)
                .accessibilityAddTraits(quote.kind == picked?.kind ? [.isSelected] : [])
                .accessibilityIdentifier("popup-kind-\(quote.kind.rawValue)")
            }
        }
        if let picked {
            RealTimeLabel("How long, in \(RealTimeWords.days(1)) steps")
            HStack(spacing: MB.Space.s) {
                ForEach(1...max(1, picked.maxWeeks), id: \.self) { (count: Int) in
                    BuildChip(title: "\(count)", selected: min(weeks, picked.maxWeeks) == count, identifier: "popup-weeks-\(count)") { weeks = count }
                }
            }
            Button("Open for \(money(picked.price(weeks: weeks)))") { self.open(picked) }
                .buttonStyle(BuildButtonStyle())
                .disabled(sending)
                .accessibilityIdentifier("popup-pay")
        } else {
            BuildNote(text: "No pop-up can open here now.")
        }
    }

    private func open(_ quote: CityPopupQuote) {
        guard !sending else { return }
        sending = true
        let count: Int = min(weeks, quote.maxWeeks)
        Task { @MainActor in
            defer { sending = false }
            if let why = await store.openPopup(place: placeID, kind: quote.kind, weeks: count, companyID: nil, atMost: quote.price(weeks: count), online: online) {
                store.show(why, tone: "warn")
            } else {
                MBHaptics.play(.outcomeGood)
                store.show("Your pop-up is open.", tone: "good")
                opened()
            }
        }
    }
}

struct PopupPage: View {
    var key: CityKey
    var placeID: String
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var popup: CityPopup?
    @State private var problem: String?
    @State private var loading = true
    @State private var pending: PendingAction?

    var body: some View {
        SharedPage(title: "Pop-up place", identifier: "popup-page") {
            if loading {
                SharedBusy()
            } else if let problem {
                SharedProblem(why: problem) { Task { await load() } }
            } else if let popup {
                MBArt(.file(PopupWords.art(popup.kind)), contentMode: .fit).frame(height: 120).frame(maxWidth: .infinity).accessibilityHidden(true)
                Text(PopupWords.name(popup.kind)).mbFace(20, 800, MB.ink, .title)
                BuildNote(text: "\(popup.mine ? "Yours" : popup.owner ?? "A player"). \(PopupWords.left(popup)).")
                if !popup.mine { AuthorSafetyButton(author: ContentAuthor(kind: .popup, ref: popup.id, name: popup.owner ?? "this player")) }
                if popup.mine {
                    Button("Close it") { askClose(popup) }
                        .buttonStyle(BuildButtonStyle(kind: .outline))
                        .accessibilityIdentifier("popup-close")
                }
            } else {
                PopupPicker(key: key, placeID: placeID) { Task { await load() } }
            }
        }
        .mbConfirm($pending)
        .task { await load() }
    }

    private func load() async {
        problem = nil
        do {
            popup = try await OnlineBackend.shared.citySpecials(country: key.countryCode, city: key.cityID).popups.first { $0.placeID == placeID }
        } catch {
            problem = SharedBuildWords.refusal(error)
        }
        loading = false
    }

    private func askClose(_ popup: CityPopup) {
        pending = PendingAction(title: "Close the pop-up?", message: "It closes now.", button: "Close", destructive: true) {
            Task { @MainActor in
                do {
                    try await OnlineBackend.shared.popupClose(popup.id)
                    SharedBuildCache.held = [:]
                    dismiss()
                } catch {
                    store.show(SharedBuildWords.refusal(error), tone: "warn")
                }
            }
        }
    }
}
