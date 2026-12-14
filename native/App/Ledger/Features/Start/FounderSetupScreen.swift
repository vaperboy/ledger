import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum FounderStep: Int, CaseIterable {
    case face, name, country, trade, company, sign

    var title: String {
        switch self {
        case .face: return "Your face"
        case .name: return "Your name"
        case .country: return "Where you live"
        case .trade: return "What you open"
        case .company: return "Your company"
        case .sign: return "Sign your card"
        }
    }
}

enum FounderPart: String, CaseIterable, Identifiable {
    case face, hair, outfit

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct FounderDraft: Equatable {
    var look = AvatarLook()
    var username = ""
    var countryCode = ""
    var tradeID = ""
    var companyName = ""
    var channel: SalesChannel = .consumers
    var termsCash: Double?
    var termsLoan: Double?
    var termsCost: Double?
}

struct FounderSetupScreen: View {
    var onClose: () -> Void

    @Environment(GameStore.self) private var store
    @Environment(AdCoordinator.self) private var ads
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbMotion) private var motion
    @StateObject private var checker = UsernameChecker()
    @State private var step: FounderStep
    @State private var forward = true
    @State private var draft = FounderDraft()
    @State private var part: FounderPart = .face
    @State private var wardrobe: WardrobeSummary?
    @State private var query = ""
    @State private var country: Country?
    @State private var currency: Currency?
    @State private var tradesByCountry: [String: [StarterTrade]] = [:]
    @State private var tradeName = ""
    @State private var suggestion = ""
    @State private var termsFailed = false
    @State private var termsTask: Task<Void, Never>?
    @State private var cardStage: MBFounderCard.Stage
    @State private var leaving = false
    @State private var startFailed = false
    @State private var signing = false

    private let startStep: FounderStep
    private static let since: String = GameCalendar.dateString(week: 0)
    private static let deviceRegion: String = Locale.current.region?.identifier ?? ""
    private static let countries: [Country] = {
        let all: [Country] = GameEngine.countriesBySize()
        guard let home = all.first(where: { (c: Country) -> Bool in c.code == deviceRegion }) else { return all }
        return [home] + all.filter { (c: Country) -> Bool in c.code != home.code }
    }()

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
        let local: ProfileLocal = ProfileLocal.shared
        let known: Bool = local.hasAvatar && ProfileRules.problem(with: local.name) == nil
        let first: FounderStep = known ? .country : .face
        startStep = first
        _step = State(initialValue: first)
        _cardStage = State(initialValue: known ? .filling : .blank)
        var d = FounderDraft()
        d.look = local.avatar
        d.username = local.name.isEmpty ? Self.suggestedName() : local.name
        _draft = State(initialValue: d)
    }

    private static func suggestedName() -> String {
        for _ in 0..<20 {
            let name: String = "Trader" + String(Int.random(in: 1000...9999))
            if ProfileRules.problem(with: name) == nil { return name }
        }
        return "Trader"
    }

    private var nameOK: Bool {
        checker.canUse || (checker.verdict == .unchanged && ProfileRules.problem(with: draft.username) == nil)
    }

    private var trades: [StarterTrade]? { tradesByCountry[draft.countryCode] }
    private var asksChannel: Bool { SalesChannel.options(tradeID: draft.tradeID).count > 1 }

    private var card: MBFounderCard.Summary {
        MBFounderCard.Summary(
            name: step.rawValue >= FounderStep.name.rawValue || startStep != .face ? ProfileRules.clean(draft.username) : "",
            look: cardStage == .blank ? nil : draft.look,
            flag: country?.flag ?? "",
            country: country?.name ?? "",
            tradeLine: draft.tradeID.isEmpty ? "" : tradeName + " owner",
            founderSince: Self.since,
            netWorth: nil, currencyCode: nil, level: nil, trophies: [])
    }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            header
            MBFounderCard(summary: card, stage: cardStage)
                .frame(maxWidth: 300)
                .padding(.horizontal, MB.Space.page)
                .scaleEffect(leaving && !motion.reduceMotion ? 0.96 : 1)
                .offset(y: leaving && !motion.reduceMotion ? -24 : 0)
                .opacity(leaving ? 0 : 1)
            MBScroll(lazy: false) { content.id(step).transition(slide) }
                .scrollDismissesKeyboard(.interactively)
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: MB.Space.m)
                        Rectangle()
                    }
                }
                .animation(MBMotion.enter, value: step)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { MBGround().ignoresSafeArea() }
        .safeAreaInset(edge: .bottom) {
            action.padding(.horizontal, MB.Space.page).padding(.vertical, MB.Space.m)
                .background {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [MB.ground.opacity(0), MB.ground], startPoint: .top, endPoint: .bottom).frame(height: MBDockBackdrop.fade)
                        MB.ground
                    }
                    .padding(.top, -MBDockBackdrop.fade)
                    .ignoresSafeArea(edges: .bottom)
                    .allowsHitTesting(false)
                }
        }
        .keyboardDismissable(showsDone: false)
        .submitLabel(.done)
        .onSubmit { KeyboardDismiss.hide() }
        .task(id: draft.countryCode) { await loadTrades(draft.countryCode) }
        .mbSheet(isPresented: $startFailed, title: "Could not start") {
            VStack(spacing: MB.Space.l) {
                Text("Your career could not be started. Nothing was saved.").mbText(.body, color: MB.inkSoft)
                Button("Try again") { startFailed = false; sign() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
            }
        }
    }

    private var slide: AnyTransition {
        if motion.reduceMotion { return .opacity }
        return .asymmetric(insertion: .offset(x: forward ? 12 : -12).combined(with: .opacity), removal: .opacity)
    }

    private var header: some View {
        HStack(spacing: MB.Space.m) {
            MBRoundButton(icon: .back, label: "Back") { back() }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(step.title).mbText(.screenTitle)
                Text("Step \(step.rawValue + 1) of 6").mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.s)
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .face: faceStep
        case .name: nameStep
        case .country: countryStep
        case .trade: tradeStep
        case .company: companyStep
        case .sign: signStep
        }
    }

    @ViewBuilder private var action: some View {
        switch step {
        case .face:
            Button("Next") { MBHaptics.play(.tick); advance(to: .name) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("avatar-continue")
        case .name:
            Button("Next") { MBHaptics.play(.tick); commitName(); advance(to: .country) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(!nameOK)
                .accessibilityIdentifier("founder-next-name")
        case .country:
            Button("Next") { MBHaptics.play(.tick); advance(to: .trade) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(country == nil)
                .accessibilityIdentifier("founder-next-country")
        case .trade:
            VStack(spacing: MB.Space.s) {
                if !draft.tradeID.isEmpty { termsSummary }
                Button("Next") { MBHaptics.play(.tick); advance(to: .company) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(draft.termsCash == nil)
                    .accessibilityIdentifier("trade-open")
            }
        case .company:
            Button("Next") { MBHaptics.play(.tick); advance(to: .sign) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("setup-next")
        case .sign:
            MBHoldButton(title: "Hold to sign", doneTitle: "Signed", tone: .gold, duration: 1.1, identifier: "setup-start") { sign() }
                .disabled(signing)
        }
    }

    private var faceStep: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            MBSegmented(selection: $part, items: FounderPart.allCases, title: { (p: FounderPart) -> String in p.title }, style: .tabs, label: "Look")
            switch part {
            case .face: AvatarFacePicker(look: draft.look, skins: owned(wardrobe?.skins), faces: owned(wardrobe?.faces), onPick: pickLook)
            case .hair: AvatarHairPicker(look: draft.look, styles: owned(wardrobe?.hairStyles), colours: owned(wardrobe?.hairColours), onPick: pickLook)
            case .outfit: AvatarOutfitPicker(look: draft.look, outfits: owned(wardrobe?.outfits), onPick: pickLook)
            }
        }
        .task(id: draft.look.skin) {
            wardrobe = WardrobeSummary.make(local: ProfileLocal.shared, season: SeasonModel.shared, avatars: AvatarModel.shared, cabinet: Cabinet(), look: draft.look)
        }
    }

    private func owned(_ items: [WardrobeItem]?) -> [WardrobeItem] {
        (items ?? []).filter { (i: WardrobeItem) -> Bool in i.owned }
    }

    private func pickLook(_ p: AvatarPick) {
        p.apply(&draft.look)
        if cardStage == .blank { cardStage = .filling }
    }

    private var nameStep: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBField(text: $draft.username, placeholder: "Username")
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("avatar-username")
            UsernameStatusLine(checker: checker)
            Text("At least 3 letters. Other players see it, and no one else can use it.").mbText(.caption, color: MB.inkSoft)
        }
        .onAppear { checker.check(draft.username, current: ProfileLocal.shared.name, online: online) }
        .onChange(of: draft.username) { _, new in checker.check(new, current: ProfileLocal.shared.name, online: online) }
    }

    private func commitName() {
        ProfileLocal.shared.setAvatar(draft.look)
        let name: String = ProfileRules.clean(draft.username)
        if name != ProfileLocal.shared.name, ProfileRules.problem(with: name) == nil { ProfileLocal.shared.setName(name) }
    }

    private var countryStep: some View {
        let q: String = query.trimmingCharacters(in: .whitespaces).lowercased()
        let shown: [Country] = q.isEmpty ? Self.countries : Self.countries.filter { (c: Country) -> Bool in c.name.lowercased().contains(q) }
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBField(text: $query, placeholder: "Search countries").accessibilityIdentifier("country-search")
            if shown.isEmpty {
                MBEmptyState.nothingFound(title: "No country matches \u{201C}\(query)\u{201D}.")
            } else {
                LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                    ForEach(shown) { (c: Country) in countryCard(c) }
                }
            }
        }
    }

    private var columns: [GridItem] { [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)] }

    private func countryCard(_ c: Country) -> some View {
        let on: Bool = draft.countryCode == c.code
        return Button { chooseCountry(c) } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(c.flag).mbText(.momentTitle)
                Text(c.name).mbText(.name)
                Text(c.code == Self.deviceRegion ? "Your region" : "Prices in \(c.currencyCode)").mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .mbCard()
            .overlay { if on { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.selectedEdge, lineWidth: MB.Stroke.rim) } }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("country-" + c.code)
    }

    private func chooseCountry(_ c: Country) {
        MBHaptics.play(.select)
        MBSound.play(.select)
        if draft.countryCode != c.code {
            draft.tradeID = ""
            draft.termsCash = nil
            draft.termsLoan = nil
            draft.termsCost = nil
        }
        draft.countryCode = c.code
        country = c
        currency = Currency(country: c, rates: ExchangeRates())
        withAnimation(MBMotion.enter) { cardStage = .filling }
    }

    private func loadTrades(_ code: String) async {
        guard !code.isEmpty, tradesByCountry[code] == nil else { return }
        let list: [StarterTrade] = await Task.detached { GameEngine.startableTrades(countryCode: code) }.value
        tradesByCountry[code] = list
    }

    private var tradeStep: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let list = trades {
                if list.isEmpty {
                    MBEmptyState.nothingFound(title: "No trade can open in this country yet.", actionTitle: "Choose another country", action: { go(to: .country) })
                } else {
                    LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                        ForEach(list) { (t: StarterTrade) in tradeCard(t) }
                    }
                    Text("Bigger trades open as you level up.").mbText(.caption, color: MB.inkFaint)
                }
            } else {
                LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                    ForEach(0..<6, id: \.self) { _ in MBSkeletonCard(kind: .half) }
                }
            }
        }
    }

    private func tradeCard(_ t: StarterTrade) -> some View {
        let on: Bool = draft.tradeID == t.id
        return Button { chooseTrade(t) } label: {
            VStack(spacing: MB.Space.xs) {
                MBCrestWell(art: .file("trade.\(t.id)"), size: .s78, label: t.name)
                Text(t.name).mbText(.name)
                Text(t.line).mbText(.caption, color: MB.inkSoft).lineLimit(4).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.center)
                if let cost = t.startUpCost, let currency {
                    MBRollingFigure(value: cost, currency: currency, role: .rowFigure, kind: .cost)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 204, alignment: .top)
            .mbCard()
            .overlay { if on { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.selectedEdge, lineWidth: MB.Stroke.rim) } }
        }
        .buttonStyle(MBPressStyle())
        .disabled(t.startUpCost == nil)
        .accessibilityHint(t.startUpCost == nil ? "This trade cannot be priced here." : "")
        .accessibilityIdentifier("trade-" + t.id)
    }

    private func chooseTrade(_ t: StarterTrade) {
        MBHaptics.play(.select)
        MBSound.play(.select)
        draft.tradeID = t.id
        tradeName = t.name
        loadTerms()
    }

    private func loadTerms() {
        let code: String = draft.countryCode
        let id: String = draft.tradeID
        draft.termsCash = nil
        draft.termsLoan = nil
        draft.termsCost = nil
        termsFailed = false
        termsTask?.cancel()
        termsTask = Task {
            let found: (terms: (cash: Double, loan: Double, cost: Double)?, name: String) = await Task.detached { () -> (terms: (cash: Double, loan: Double, cost: Double)?, name: String) in
                (GameEngine.startingTerms(countryCode: code, tradeID: id), GameEngine.suggestedCompanyName(countryCode: code, tradeID: id))
            }.value
            guard !Task.isCancelled, id == draft.tradeID else { return }
            if let terms = found.terms {
                draft.termsCash = terms.cash
                draft.termsLoan = terms.loan
                draft.termsCost = terms.cost
                if draft.companyName.isEmpty || draft.companyName == suggestion { draft.companyName = found.name }
                suggestion = found.name
            } else {
                termsFailed = true
            }
        }
    }

    private var termsSummary: some View {
        VStack(spacing: MB.Space.s) {
            if termsFailed {
                Text("This trade could not be priced. Try again.").mbText(.caption, color: MB.loss)
                Button("Try again") { loadTerms() }.buttonStyle(MBSecondaryButtonStyle(size: .small))
            } else if let cost = draft.termsCost, let cash = draft.termsCash, let currency {
                MBRow(title: "Start-up cost") { MBRollingFigure(value: cost, currency: currency, role: .rowFigure, kind: .cost) }
                if let loan = draft.termsLoan, loan > 0 {
                    MBRow(title: "The bank lends") { MBMoney(amount: loan, currency: currency) }
                }
                MBRow(title: "Left in your account") { MBMoney(amount: cash, currency: currency) }
            } else {
                MBSkeletonCard(kind: .strip)
            }
        }
        .padding(MB.Space.m)
        .mbWell()
        .transition(.mbCard)
    }

    private var companyStep: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBField(text: $draft.companyName)
                .textInputAutocapitalization(.words)
                .accessibilityIdentifier("setup-company-name")
            Text("Leave it as it is, or type your own.").mbText(.caption, color: MB.inkSoft)
            if asksChannel { SalesChannelPicker(tradeID: draft.tradeID, channel: $draft.channel) }
        }
    }

    private var signStep: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: 0) {
                Text("What happens next").mbText(.cardTitle).padding(.bottom, MB.Space.s)
                MBRow(title: "Your first company") { Text(finalName).mbText(.body, color: MB.inkSoft) }
                if let currency {
                    MBRow(title: "Start-up cost") { MBMoney(amount: draft.termsCost ?? 0, currency: currency) }
                    if let loan = draft.termsLoan, loan > 0 {
                        MBRow(title: "The bank lends") { MBMoney(amount: loan, currency: currency) }
                    }
                    MBRow(title: "Left in your account") { MBMoney(amount: draft.termsCash ?? 0, currency: currency) }
                }
                if asksChannel { MBRow(title: "How you sell") { Text(draft.channel.title).mbText(.body, color: MB.inkSoft) } }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            Text("You can change your face and name later in Profile.").mbText(.caption, color: MB.inkFaint)
        }
    }

    private var finalName: String {
        let n: String = draft.companyName.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? suggestion : n
    }

    private func back() {
        if step == startStep || step == .face { onClose(); return }
        go(to: FounderStep(rawValue: step.rawValue - 1) ?? .face)
    }

    private func advance(to next: FounderStep) { go(to: next) }

    private func go(to next: FounderStep) {
        forward = next.rawValue > step.rawValue
        withAnimation(MBMotion.enter) { step = next }
    }

    private func sign() {
        guard !signing else { return }
        signing = true
        let name: String = finalName
        let channel: SalesChannel = asksChannel ? draft.channel : (SalesChannel.options(tradeID: draft.tradeID).first ?? .consumers)
        cardStage = .signed
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(750))
            cardStage = .stamped
            FoundingCenter.shared.engineReady = false
            store.errorText = nil
            try? await Task.sleep(for: .milliseconds(550))
            if let currency {
                withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.exit) { leaving = true }
                FoundingCenter.shared.begin(FoundingMoment.Summary(
                    companyName: name, tradeID: draft.tradeID, tradeName: tradeName,
                    cityName: country?.cities.first?.name ?? "your city",
                    cost: draft.termsCost ?? 0, cashBefore: (draft.termsCash ?? 0) + (draft.termsCost ?? 0), cashAfter: draft.termsCash ?? 0,
                    loan: draft.termsLoan ?? 0, currency: currency, dateText: Self.since, first: true, companyID: nil, opensLine: "Opens today"),
                    events: store.events)
            }
            let ok: Bool = await store.newGame(name: ProfileLocal.shared.name, countryCode: draft.countryCode, story: .fresh, tradeID: draft.tradeID, companyName: name, channel: channel)
            FoundingCenter.shared.engineReady = true
            if ok {
                if let id = store.engine?.state.companies.first?.id { FoundingCenter.shared.attach(companyID: id) }
                ads.resetForNewSave()
            } else {
                store.errorText = nil
                if FoundingCenter.shared.isActive { FoundingCenter.shared.landed() }
                leaving = false
                cardStage = .filling
                signing = false
                startFailed = true
            }
        }
    }
}
