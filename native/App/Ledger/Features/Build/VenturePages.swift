import SwiftUI
import GameCore
import Countries
import Property
import Simulation

enum VentureWords {
    static func kind(_ kind: BuildingKind) -> String {
        switch kind {
        case .house: return "House"
        case .apartments: return "Flats"
        case .shop: return "Shops"
        case .office: return "Offices"
        case .warehouse: return "Warehouse"
        default: return kind.rawValue.capitalized
        }
    }
}

struct VenturePage: View {
    var id: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var venture: CityVenture?
    @State private var problem: String?
    @State private var loading = true
    @State private var sending = false
    @State private var pending: PendingAction?
    @State private var paper: SalePaper?

    private var now: Double { Date().timeIntervalSince1970 }

    var body: some View {
        SharedPage(title: venture?.status == .open ? "Build together" : (venture?.address ?? "Build together"), identifier: "venture-page",
                   subtitle: venture.map { subtitle($0) } ?? "") {
            if loading {
                SharedBusy()
            } else if let problem, venture == nil {
                SharedProblem(why: problem) { Task { await load() } }
            } else if let venture {
                content(venture)
                SignedDeedList(key: "venture.\(id)")
            } else {
                BuildNote(text: "This offer has ended.")
                SignedDeedList(key: "venture.\(id)")
            }
        }
        .mbConfirm($pending)
        .fullScreenCover(item: $paper) { (p: SalePaper) in
            SalePaperPage(paper: p) { paper = nil }
                .environment(store)
        }
        .task { await load() }
    }

    private func load() async {
        loading = venture == nil
        problem = nil
        do { venture = try await OnlineBackend.shared.ventureMine().first { $0.id == id } } catch { problem = SharedBuildWords.refusal(error) }
        loading = false
    }

    private func subtitle(_ venture: CityVenture) -> String {
        switch venture.status {
        case .open: return venture.daysOpen(now: now).map { "Offer open \($0) more \($0 == 1 ? "day" : "days")" } ?? ""
        case .building, .built: return "\(VentureWords.kind(venture.kind)), built together"
        case .sold, .cancelled: return ""
        }
    }

    private func money(_ value: Int) -> String { store.sharedCurrency()?.amount(Double(value)) ?? "\(value)" }

    private func short(_ value: Int) -> String { store.sharedCurrency()?.compact(Double(value)) ?? "\(value)" }

    @ViewBuilder private func content(_ venture: CityVenture) -> some View {
        switch venture.status {
        case .open: offer(venture)
        case .building: building(venture)
        case .built: built(venture)
        case .sold: sold(venture)
        case .cancelled: BuildNote(text: "This offer has ended.")
        }
    }

    @ViewBuilder private func offer(_ venture: CityVenture) -> some View {
        Text("\(VentureWords.kind(venture.kind)) on \(venture.address)").mbFace(22, 800, MB.ink, .title).accessibilityAddTraits(.isHeader)
        BuildNote(text: "\(BuildText.floors(venture.floors)). The one who lends is paid back first, then the land. The rest is split by what each put in.")
        let split: CityVentureSplit = venture.split(net: venture.exampleSale)
        party(venture.owner, "Owns the land", status: "Signed", puts: "Land, \(short(venture.landValue))",
              gets: short(split.owner), mine: venture.role == .owner, sale: venture.exampleSale)
        if venture.builder != nil {
            party(venture.builder, "Builds it, fee \(Figures.percent(Double(venture.builderFee) / Double(max(1, venture.cost)), decimals: 0))",
                  status: venture.builderSigned ? "Signed" : (venture.role == .builder ? "Your turn" : "Not signed"),
                  puts: "Work, \(short(venture.cost))", gets: "\(short(split.builder)) + fee", mine: venture.role == .builder, sale: venture.exampleSale)
        }
        if venture.lender != nil {
            party(venture.lender, "Lends the money",
                  status: venture.lenderSigned ? "Signed" : (venture.role == .lender ? "Your turn" : "Not signed"),
                  puts: short(venture.loan), gets: short(split.lender), mine: venture.role == .lender, sale: venture.exampleSale)
        }
        if let ref = venture.fundingID {
            NavigationLink { FundProjectScreen(ref: ref) } label: { Text("Open the collection") }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("venture-funding")
        }
        BuildNote(text: "The server holds your money. The fee, \(short(venture.builderFee)), is paid to the builder when the house is finished.")
        if venture.needsMySignature {
            HStack(spacing: MB.Space.s) {
                Button("Say no") { askCancel(venture) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .disabled(sending)
                    .accessibilityIdentifier("venture-no")
                Button(venture.role == .lender ? "Lend \(short(venture.loan))" : "Sign") { askSign(venture) }
                    .buttonStyle(BuildButtonStyle())
                    .disabled(sending)
                    .accessibilityIdentifier("venture-sign")
            }
        } else if venture.role == .owner {
            Button("Cancel the offer") { askCancel(venture) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .disabled(sending)
                .accessibilityIdentifier("venture-cancel")
        }
    }

    private func party(_ name: String?, _ role: String, status: String, puts: String, gets: String, mine: Bool, sale: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            SharedRow(title: mine ? "You" : (name ?? "A player"), detail: role, face: name ?? "A player", mine: mine) {
                Text(status).mbFace(12, 700, status == "Signed" ? MB.gain : MB.brass)
            }
            HStack(alignment: .top, spacing: MB.Space.m) {
                figure("Puts in", puts, MB.ink)
                figure("Gets if sold for \(short(sale))", gets, MB.gain)
            }
        }
        .padding(MB.Space.m)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .combine)
    }

    private func figure(_ label: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).mbFace(11, 600, MB.inkSoft).lineLimit(2)
            Text(value).mbFace(15, 800, tint, .figure).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func building(_ venture: CityVenture) -> some View {
        SharedHero(trade: nil, progress: venture.builtShare(now: now) ?? 0)
        Text("Walls and floors are going up").mbFace(20, 800, MB.ink, .title)
        if let ready = venture.readyAt {
            let days: Int = max(1, Int(((ready - now) / 86_400).rounded(.up)))
            BuildNote(text: "Ready in \(days) \(days == 1 ? "day" : "days").")
        }
        if let share = venture.builtShare(now: now) {
            HStack {
                Text("Built").mbFace(13, 600, MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(Figures.percent(share, decimals: 0)).mbFace(13, 800, MB.ink, .figure)
            }
            MBProgressBar(fraction: share, height: 8)
            stages(share)
        }
        SharedRow(title: venture.role == .owner ? "You" : (venture.owner ?? "A player"), detail: "Land", face: venture.owner ?? "A player", mine: venture.role == .owner) { Text(short(venture.landValue)).mbFace(13, 700, MB.ink) }
        if venture.builderFee > 0 {
            SharedRow(title: venture.role == .builder ? "You" : (venture.builder ?? "A player"), detail: "Fee held for them", face: venture.builder ?? "A player", mine: venture.role == .builder) { Text(short(venture.builderFee)).mbFace(13, 700, MB.ink) }
        }
        SharedRow(title: venture.role == .lender ? "You" : (venture.lender ?? "Raised from players"), detail: "Lent", face: venture.lender ?? "Players", mine: venture.role == .lender) { Text(short(venture.loan)).mbFace(13, 700, MB.ink) }
        BuildNote(text: "When it is finished, \(venture.role == .owner ? "you" : venture.owner ?? "the owner") can put it up for sale.")
    }

    private func stages(_ share: Double) -> some View {
        let names: [String] = ["Ground", "Frame", "Walls", "Finish"]
        let now: Int = min(names.count - 1, Int(share * Double(names.count)))
        return HStack(spacing: MB.Space.xs) {
            ForEach(Array(names.enumerated()), id: \.offset) { (index: Int, name: String) in
                VStack(spacing: MB.Space.xxs) {
                    SharedHero(trade: nil, progress: (Double(index) + 0.5) / Double(names.count), height: 46)
                    Text(name).mbFace(12, 700, MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                    Text(index < now ? "Done" : (index == now ? "Now" : "Next")).mbFace(11, 600, MB.inkSoft)
                }
                .padding(.vertical, MB.Space.xs)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MBInk(MB.well)))
                .overlay(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(index == now ? MB.brass : Color.clear, lineWidth: MB.Stroke.rim))
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func built(_ venture: CityVenture) -> some View {
        SharedHero(trade: nil, progress: 1)
        Text("Building finished").mbFace(20, 800, MB.ink, .title)
        BuildNote(text: "When it is finished, \(venture.role == .owner ? "you" : venture.owner ?? "the owner") can put it up for sale.")
        if venture.role == .owner {
            Button("Open the plot") { store.push(.cityPlace(countryCode: String(venture.placeID.split(separator: ".").first ?? ""),
                                                            cityID: String(venture.placeID.split(separator: ".").dropFirst().first ?? ""), placeID: venture.placeID)) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("venture-open-place")
        }
        if venture.canBuyOut, let price = venture.buyOut {
            Button("Buy the others out, \(money(price))") { askBuyOut(venture, price: price) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .disabled(sending)
                .accessibilityIdentifier("venture-buy-out")
        }
        if venture.role == .owner && venture.canSellToCity(now: now) {
            Button("Sell to the city") { askSellCity(venture) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .disabled(sending)
                .accessibilityIdentifier("venture-sell-city")
        }
    }

    @ViewBuilder private func sold(_ venture: CityVenture) -> some View {
        Text("Sold").mbFace(20, 800, MB.ink, .title)
        if let net = venture.saleNet { BuildLine(label: "Sold for", value: money(net)) }
        if let got = venture.ownerGot { BuildLine(label: venture.owner ?? "Owner", value: money(got)) }
        if let got = venture.builderGot, venture.builder != nil { BuildLine(label: venture.builder ?? "Builder", value: money(got)) }
        if let got = venture.lenderGot { BuildLine(label: venture.lender ?? "Lender", value: money(got)) }
    }

    private func askSign(_ venture: CityVenture) {
        let lends = venture.role == .lender
        pending = PendingAction(title: lends ? "Lend the money?" : "Sign as builder?",
                                message: lends ? "The server holds it until the plan is built or cancelled." : "You build it and get the fee when it is finished.",
                                button: lends ? "Lend" : "Sign", amount: lends ? Double(venture.loan) : nil, currency: store.sharedCurrency()) {
            run { await store.signVenture(venture, online: online) }
        }
    }

    private func askCancel(_ venture: CityVenture) {
        pending = PendingAction(title: "End this offer?", message: "Held money goes back.", button: "End it", destructive: true) {
            run {
                do { try await OnlineBackend.shared.ventureCancel(venture.id) } catch { return SharedBuildWords.refusal(error) }
                SharedBuildCache.held = [:]
                await online?.syncMarketMoney(store: store)
                return nil
            }
        }
    }

    private func askBuyOut(_ venture: CityVenture, price: Int) {
        paper = SalePaper(title: "Buy the others out", heading: "Buy the others out", message: "The building becomes yours alone.",
                          button: "Sign and buy", amount: store.sharedCurrency()?.amount(Double(price)) ?? "") { (signature: String) in
            run {
                let why: String? = await store.buyOutVenture(venture.id, online: online)
                if why == nil {
                    store.act { (e: inout GameEngine) in
                        e.keepSignedDeed(title: "Contract of sale", heading: "The others' share", party: "Your partners", amount: Double(price), key: "venture.\(venture.id)", signature: signature)
                    }
                }
                return why
            }
        }
    }

    private func askSellCity(_ venture: CityVenture) {
        pending = PendingAction(title: "Sell to the city?", message: "The city pays less than a buyer would. The money is split between you.", button: "Sell") {
            run { await store.sellVentureToCity(venture.id, online: online) }
        }
    }

    private func run(_ work: @escaping @MainActor () async -> String?) {
        guard !sending else { return }
        sending = true
        Task { @MainActor in
            defer { sending = false }
            if let why = await work() {
                store.show(why, tone: "warn")
            } else {
                MBHaptics.play(.outcomeGood)
                await load()
            }
        }
    }
}

struct VentureStartPage: View {
    var key: CityKey
    var placeID: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @Environment(\.dismiss) private var dismiss
    @State private var friendsShown = false
    @State private var kind: BuildingKind?
    @State private var floors = 3
    @State private var friends: [PlayerProfile]?
    @State private var builder: String?
    @State private var lender: String?
    @State private var quote: CityVentureQuote?
    @State private var problem: String?
    @State private var sending = false
    @State private var raising: String?
    @State private var friendsFailure: String?

    private static let kinds: [BuildingKind] = [.house, .apartments, .shop, .office, .warehouse]

    var body: some View {
        SharedPage(title: "Build together", identifier: "venture-start-page") {
            BuildNote(text: "You give the land, a friend builds and a friend lends. When it is sold, the lender is paid back first, then your land. The rest is split by what each put in.")
            MBSegmented(selection: $kind, items: Self.kinds.map { Optional($0) }, title: { (item: BuildingKind?) -> String in item.map(VentureWords.kind) ?? "" }, label: "What to build")
                .accessibilityIdentifier("venture-kind")
            HStack {
                Text(BuildText.floors(floors)).mbFace(14, 700, MB.ink)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: Binding<Double>(get: { Double(floors) }, set: { (next: Double) in floors = Int(next) }), range: 1...11, label: "Floors")
                    .accessibilityIdentifier("venture-floors")
            }
            if let problem {
                BuildNote(text: problem, color: MB.loss)
            } else if let quote {
                BuildLine(label: "Building work", value: money(quote.cost))
                BuildLine(label: "Builder fee, \(Figures.percentPoints(Double(quote.feePercent)))", value: money(quote.builderFee))
                BuildLine(label: "To be lent", value: money(quote.loan))
                BuildLine(label: "Your land counts as", value: money(quote.landValue))
            } else if kind == nil {
                BuildNote(text: "Choose what to build.")
            } else {
                SharedBusy()
            }
            people
            Button("Send the offer") { send() }
                .buttonStyle(BuildButtonStyle())
                .disabled(sending || quote == nil || builder == nil || lender == nil || builder == lender)
                .accessibilityIdentifier("venture-send")
            raiseDoor
        }
        .task(id: "\(kind?.rawValue ?? "").\(floors)") { await price() }
        .task { await loadFriends() }
    }

    @ViewBuilder private var raiseDoor: some View {
        HomeHeading(text: "Or collect the money")
        if let raising {
            BuildNote(text: "Your project is collecting. Invite people. The work starts when the money is in.")
            NavigationLink { FundProjectScreen(ref: raising) } label: { Text("Open the project") }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("venture-funding-open")
        } else {
            BuildNote(text: builder == nil ? "Friends or other players lend the cost. Pick a builder above to build it together." : "Friends or other players lend the cost, and your builder builds it.")
            HStack(spacing: MB.Space.s) {
                Button("From friends") { raise("friends") }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("venture-raise-friends")
                Button("From everyone") { raise("open") }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("venture-raise-everyone")
            }
            .disabled(sending || quote == nil)
        }
    }

    private func raise(_ audience: String) {
        guard !sending, let kind else { return }
        sending = true
        Task { @MainActor in
            defer { sending = false }
            do {
                let made: CityVenture = try await OnlineBackend.shared.ventureFund(place: placeID, kind: kind.rawValue, floors: floors, builder: builder, audience: audience)
                SharedBuildCache.held = [:]
                raising = made.fundingID
                MBHaptics.play(.outcomeGood)
                store.show("The project is collecting.", tone: "good")
            } catch {
                store.show(SharedBuildWords.refusal(error), tone: "warn")
            }
        }
    }

    @ViewBuilder private var people: some View {
        if let friendsFailure, friends == nil {
            MBEmptyState.error(title: friendsFailure, retry: { Task { await loadFriends() } })
        } else if let friends {
            if friends.count < 2 {
                BuildNote(text: "You need two friends: one to build and one to lend.")
                Button("Friends") { friendsShown = true }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .navigationDestination(isPresented: $friendsShown) { FriendsScreen() }
            } else {
                choose("Who builds it", friends: friends, selection: $builder, taken: lender, identifier: "venture-builder")
                choose("Who lends the money", friends: friends, selection: $lender, taken: builder, identifier: "venture-lender")
            }
        } else {
            SharedBusy()
        }
    }

    private func choose(_ title: String, friends: [PlayerProfile], selection: Binding<String?>, taken: String?, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HomeHeading(text: title)
            ForEach(friends.filter { $0.id != taken }) { (friend: PlayerProfile) in
                Button { selection.wrappedValue = friend.id } label: {
                    SharedRow(title: friend.displayName, detail: friend.code, face: friend.displayName) {
                        if selection.wrappedValue == friend.id { MBIconView(.check, size: MB.Icon.s, color: MB.gain) }
                    }
                }
                .buttonStyle(MBPressStyle())
                .accessibilityAddTraits(selection.wrappedValue == friend.id ? [.isSelected] : [])
                .accessibilityIdentifier("\(identifier)-\(friend.code)")
            }
        }
    }

    private func money(_ value: Int) -> String { store.sharedCurrency()?.amount(Double(value)) ?? "\(value)" }

    private func price() async {
        quote = nil
        problem = nil
        guard let kind else { return }
        do { quote = try await OnlineBackend.shared.ventureQuote(place: placeID, kind: kind.rawValue, floors: floors, builder: true) } catch {
            if !Task.isCancelled { problem = SharedBuildWords.refusal(error) }
        }
    }

    private func loadFriends() async {
        do {
            friends = try await online?.service.friends().friends ?? []
            friendsFailure = nil
        } catch {
            friendsFailure = OnlineWords.friendly(error)
        }
    }

    private func send() {
        guard !sending, let kind, let builder, let lender else { return }
        sending = true
        Task { @MainActor in
            defer { sending = false }
            do {
                _ = try await OnlineBackend.shared.ventureOffer(place: placeID, kind: kind.rawValue, floors: floors, builder: builder, lender: lender)
                SharedBuildCache.held = [:]
                MBHaptics.play(.outcomeGood)
                store.show("The offer is sent.", tone: "good")
                dismiss()
            } catch {
                store.show(SharedBuildWords.refusal(error), tone: "warn")
            }
        }
    }
}
