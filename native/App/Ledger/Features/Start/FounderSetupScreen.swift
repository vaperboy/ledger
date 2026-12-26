import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum FounderStep: Int, CaseIterable {
    case face, name, country

    var title: String {
        switch self {
        case .face: return "Your face"
        case .name: return "Your name"
        case .country: return "Where you live"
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

    private var card: MBFounderCard.Summary {
        MBFounderCard.Summary(
            name: step.rawValue >= FounderStep.name.rawValue || startStep != .face ? ProfileRules.clean(draft.username) : "",
            look: draft.look,
            flag: country?.flag ?? "",
            country: country?.name ?? "",
            tradeLine: nil,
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
        .mbSheet(isPresented: $startFailed, title: "Could not start", detent: .card) {
            VStack(spacing: MB.Space.l) {
                Text("Your career could not be started. Nothing was saved.").mbText(.body, color: MB.inkSoft)
                Button("Try again") { startFailed = false; begin() }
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
                Text("Step \(step.rawValue + 1) of \(FounderStep.allCases.count)").mbText(.caption, color: MB.inkSoft)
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
        }
    }

    @ViewBuilder private var action: some View {
        switch step {
        case .face:
            Button("Next") { MBHaptics.play(.tick); Analytics.shared.funnel(.funnelFace); advance(to: .name) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .coachAnchor(.founderFace)
                .accessibilityIdentifier("avatar-continue")
        case .name:
            Button("Next") { MBHaptics.play(.tick); Analytics.shared.funnel(.funnelName); commitName(); advance(to: .country) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(!nameOK)
                .coachAnchor(.founderName)
                .accessibilityIdentifier("founder-next-name")
        case .country:
            Button("Start") { MBHaptics.play(.tick); begin() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(country == nil || signing)
                .coachAnchor(.founderCountry)
                .accessibilityIdentifier("founder-start")
        }
    }

    private var faceStep: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            MBSegmented(selection: $part, items: FounderPart.allCases, title: { (p: FounderPart) -> String in p.title }, style: .tabs, label: "Look",
                        identifier: { (p: FounderPart) -> String in "avatar-part-" + p.rawValue })
            MBTabPages(items: FounderPart.allCases, selection: $part) { (p: FounderPart) in
                switch p {
                case .face: AvatarFacePicker(look: draft.look, skins: owned(wardrobe?.skins), faces: owned(wardrobe?.faces), onPick: pickLook)
                case .hair: AvatarHairPicker(look: draft.look, styles: owned(wardrobe?.hairStyles), colours: owned(wardrobe?.hairColours), onPick: pickLook)
                case .outfit: AvatarOutfitPicker(look: draft.look, outfits: owned(wardrobe?.outfits), onPick: pickLook)
                }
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
                if draft.countryCode.isEmpty {
                    Text("Tap your country").mbText(.name).frame(maxWidth: .infinity, alignment: .leading)
                }
                LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                    ForEach(shown) { (c: Country) in countryCard(c) }
                }
            }
        }
    }

    static func priceLine(code: String, currency: String, region: String?) -> String {
        code == region ? "Your region, prices in \(currency)" : "Prices in \(currency)"
    }

    private var columns: [GridItem] { [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)] }

    private func countryCard(_ c: Country) -> some View {
        let on: Bool = draft.countryCode == c.code
        return Button { chooseCountry(c) } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(c.flag).mbText(.momentTitle)
                Text(c.name).mbText(.name)
                Text(Self.priceLine(code: c.code, currency: c.currencyCode, region: Self.deviceRegion)).mbText(.caption, color: MB.inkSoft)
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
        draft.countryCode = c.code
        country = c
        withAnimation(MBMotion.enter) { cardStage = .filling }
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

    private func begin() {
        guard !signing else { return }
        signing = true
        Analytics.shared.funnel(.funnelCountry)
        cardStage = .signed
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(750))
            cardStage = .stamped
            store.errorText = nil
            try? await Task.sleep(for: .milliseconds(550))
            withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.exit) { leaving = true }
            let ok: Bool = await store.newGame(name: ProfileLocal.shared.name, countryCode: draft.countryCode, story: .fresh)
            if ok {
                ads.resetForNewSave()
            } else {
                store.errorText = nil
                leaving = false
                cardStage = .filling
                signing = false
                startFailed = true
            }
        }
    }
}
