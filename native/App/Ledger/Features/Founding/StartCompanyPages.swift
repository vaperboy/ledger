import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

extension StartCompanyScreen {
    private var suggestions: [String] { store.engine?.suggestedCompanyNames(tradeID: tradeID) ?? [] }

    var shownName: String {
        let typed = name.trimmingCharacters(in: .whitespaces)
        return typed.isEmpty ? suggestions.first ?? "Your company" : typed
    }

    private var ownerName: String {
        let own = ProfileLocal.shared.name.trimmingCharacters(in: .whitespaces)
        return own.isEmpty ? store.engine?.state.player.name ?? "You" : own
    }

    @ViewBuilder var nameStep: some View {
        if let q = quote, let t = trade {
            MBScroll {
                CompanyTradeScene(tradeID: tradeID, fallback: .cell(sheet: "premises", cell: ArtLibrary.premisesKey(kind: t.premisesKind, squareMetres: t.premisesM2, variant: 0)))
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                CityPageHeading(title: "Name your \(noun)", text: "You can change it later.")
                MBField(text: $name, placeholder: suggestions.first ?? "Your company", bare: true)
                    .accessibilityIdentifier("new-company-name")
                    .padding(.horizontal, MB.Space.m)
                    .frame(minHeight: MB.Space.row)
                    .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBPaperTone.sheet))
                    .mbPaperInk()
                if NameFilter.isBlocked(name) { Text("That name is not allowed.").mbText(.caption, color: MB.loss) }
                WrapRow(spacing: MB.Space.s) {
                    ForEach(suggestions, id: \.self) { (n: String) in
                        MBChip(title: n, isSelected: shownName == n) { name = n }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .top, spacing: MB.Space.m) {
                    priceBox("Today, for the papers", amount(q.total))
                    priceBox("Later, to open", "about \(amount(q.openingAbout))")
                }
                franchiseRow
            }
        }
    }

    @ViewBuilder private var franchiseRow: some View {
        if LaterFeatures.offers(.franchise), let brands = store.engine?.franchiseBrands().filter({ $0.tradeID == tradeID }).count, brands > 0 {
            NavigationLink { FranchisesView() } label: {
                MBRow(title: "Take a franchise", subtitle: "\(brands) \(brands == 1 ? "brand looks" : "brands look") for people to run this trade", chevron: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("new-company-franchise")
        }
    }

    private func priceBox(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbText(.caption, color: MB.inkSoft)
            Text(value).mbText(.rowFigure).minimumScaleFactor(0.7).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder var signStep: some View {
        if let q = quote {
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Start \(shownName)").mbText(.cardTitle)
                    Text("Owner: \(ownerName). Town: \(cityName).").mbText(.caption, color: MB.inkSoft)
                    MBHairline()
                    paperLine("1", "Application", amount(q.applicationFee))
                    ForEach(q.papers) { (p: RegistrationPaper) in
                        HStack(alignment: .firstTextBaseline) {
                            Text(p.name).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: MB.Space.s)
                            Text(p.fee > 0 ? amount(p.fee) : "Free").mbText(.caption, color: MB.inkSoft)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    MBHairline()
                    paperLine("2", "Registration", amount(q.registrationFee))
                    Text("Your company is written into the register.").mbText(.caption, color: MB.inkSoft)
                    MBHairline()
                    HStack(alignment: .firstTextBaseline) {
                        Text("You pay today").mbText(.name)
                        Spacer(minLength: MB.Space.s)
                        Text(amount(q.total)).mbText(.cardTitle)
                    }
                    .accessibilityElement(children: .combine)
                    ForEach(q.laterPapers) { (p: RegistrationPaper) in
                        Text("\(p.name), \(amount(p.fee)), is paid later, when you have a room.")
                            .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    MBSignaturePad(ink: $signature)
                        .coachAnchor(.foundSign, enabled: !signature.isReal)
                }
                .padding(MB.Space.m)
                .background(RoundedRectangle(cornerRadius: MBLandShape.paper, style: .continuous).fill(MBPaperTone.sheet).mbPaperShadow())
                .mbPaperInk()
            }
        }
    }

    private func paperLine(_ number: String, _ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(number).mbText(.name)
            Text(title).mbText(.name)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.rowFigure)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder var registeredStep: some View {
        if let id = registeredID, let co = store.engine?.state.company(id) {
            MBScroll {
                VStack(spacing: MB.Space.xs) {
                    Text("You own a company").mbText(.pageTitle).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    Text("Well done, \(ownerName.split(separator: " ").first.map(String.init) ?? ownerName). It is yours.").mbText(.body, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity)
                MBPortrait(look: ProfileLocal.shared.avatar, mood: nil, size: .hero, label: ownerName, ring: .none)
                    .frame(maxWidth: .infinity)
                VStack(spacing: MB.Space.s) {
                    Text("Certificate of registration").mbText(.caption, color: MB.inkSoft)
                    Text(co.name).mbText(.pageTitle).multilineTextAlignment(.center)
                    Text("\(trade?.name ?? "") in \(cityName)").mbText(.caption, color: MB.inkSoft)
                    MBHairline()
                    certificateLine("Owner", ownerName)
                    certificateLine("Registered", "Day \(dayNumber)")
                    MBSeal(text: "Registered", feel: nil, cue: .stamp)
                }
                .padding(MB.Space.m)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: MBLandShape.paper, style: .continuous).fill(MBPaperTone.sheet).mbPaperShadow())
                .mbPaperInk()
            }
        }
    }

    private func certificateLine(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).mbText(.caption, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.name)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder var bottomBar: some View {
        if step != .trade {
            VStack(spacing: MB.Space.s) {
                if let refusal, step != .registered {
                    Text(refusal).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("register-refusal")
                }
                switch step {
                case .trade: EmptyView()
                case .name:
                    Button("Write the papers") {
                        store.tutorialSaw(.setupForm)
                        refusal = quote?.refusal
                        go(.sign)
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(NameFilter.isBlocked(name) || quote?.refusal != nil)
                    .coachAnchor(.foundName)
                    .accessibilityIdentifier("new-company-start")
                case .sign:
                    if let q = quote {
                        HStack {
                            Text("Left after you pay").mbText(.caption, color: MB.inkSoft)
                            Spacer(minLength: MB.Space.s)
                            Text(amount(max(0, q.leftAfter))).mbText(.name)
                        }
                        .accessibilityElement(children: .combine)
                        Button("Pay and register") { register() }
                            .buttonStyle(MBPrimaryButtonStyle(size: .large))
                            .disabled(!signature.isReal || q.leftAfter < 0)
                            .coachAnchor(.foundPay, enabled: signature.isReal)
                            .accessibilityIdentifier("new-company-pay")
                        if q.leftAfter < 0 {
                            Text("You need \(amount(-q.leftAfter)) more for the papers.").mbText(.caption, color: MB.caution)
                        } else if !signature.isReal {
                            Text("Sign first.").mbText(.caption, color: MB.inkSoft)
                        }
                    }
                case .registered:
                    Button("Set up my \(noun)") { openCompanyPage() }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .coachAnchor(.registeredSetUp)
                        .accessibilityIdentifier("new-company-set-up")
                }
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity)
            .background { Rectangle().fill(MBInk(MB.ground)).ignoresSafeArea(edges: .bottom) }
        }
    }

    private func register() {
        guard signature.isReal, registeredID == nil else { return }
        if NameFilter.isBlocked(name.trimmingCharacters(in: .whitespaces)) {
            refusal = "That name is not allowed."
            return
        }
        let trade = tradeID, city = cityID, title = shownName
        let first: Bool = store.engine?.nextCompanyIsFirst ?? false
        switch store.act({ $0.register(tradeID: trade, cityID: city, name: title) }) {
        case .success(let id)?:
            if first { Analytics.shared.funnel(.funnelCompany) }
            registeredID = id
            refusal = nil
            MBHaptics.play(.sealThud)
            MBSound.play(.signature)
            withAnimation(MBMotion.enter) { step = .registered }
        case .failure(let why)?:
            refusal = why.message
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
        case nil:
            refusal = "Nothing happened: the game is not ready. Try again."
        }
    }

    private func openCompanyPage() {
        guard let id = registeredID else { return }
        store.selectTab(.company, resetRoot: true)
        store.openCompany(id)
    }
}
