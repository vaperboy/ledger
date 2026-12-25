import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

struct HireScreenSummary: ScreenSummary {
    struct Role: Equatable, Sendable, Identifiable {
        let id: String
        var name: String
        var filled: Bool
        var effect: String
        var waiting: Int
        var adFee: Double
        var agencyFee: Double
        var block: String?
        var pay: Double
    }

    struct Run: Equatable, Sendable, Identifiable {
        let id: String
        var isAgency: Bool
        var roleName: String
        var daysLeft: Int
        var totalDays: Int
    }

    var available: Bool
    var companyName: String
    var currencyCode: String
    var roles: [Role]
    var blockAny: String?
    var canMove: Bool
    var freePlaces: Int?
    var formOK: Bool
    var formWho: String
    var runs: [Run]
    var applicants: [ApplicantCardSummary]
    var hours: CustomerHours?

    static func make(_ e: GameEngine, companyID: Int) -> HireScreenSummary {
        guard let co = e.state.company(companyID) else {
            return HireScreenSummary(available: false, companyName: "", currencyCode: "", roles: [], blockAny: nil, canMove: false, freePlaces: nil,
                                     formOK: false, formWho: "", runs: [], applicants: [], hours: nil)
        }
        let options: [RoleOption] = e.recommendedRoles(companyID: companyID)
        let waiting: [Applicant] = e.applicants(companyID: companyID)
        let roles: [Role] = options.map { (r: RoleOption) -> Role in
            Role(id: r.id, name: r.name, filled: r.filled, effect: (r.filled ? "Filled already. " : "") + r.effect,
                 waiting: waiting.filter { (a: Applicant) -> Bool in a.role == r.id }.count,
                 adFee: e.jobAdFee(companyID: companyID, role: r.id), agencyFee: e.agencyFee(companyID: companyID, role: r.id),
                 block: e.hireBlock(companyID: companyID, role: r.id), pay: e.goingRate(for: .worker(role: r.id), companyID: companyID))
        }
        let form = e.jobAdForm(companyID: companyID)
        let who: String = form.map { (f: (companyName: String, orgNumber: String)) -> String in
            " The ad names " + f.companyName + (f.orgNumber.isEmpty ? "." : ", organisation number " + f.orgNumber + ".")
        } ?? ""
        let today: Int = e.state.week * 7 + e.state.day
        var runs: [Run] = []
        for (n, a) in co.value("ads").array.enumerated() {
            let left: Int = JobAds.adDays - (today - a["d0"].int)
            if left > 0 { runs.append(Run(id: "ad\(n)", isAgency: false, roleName: a["role"].string.lowercased(), daysLeft: left, totalDays: JobAds.adDays)) }
        }
        for (n, a) in co.value("agency").array.enumerated() {
            let left: Int = Agency.laterWeeks * 7 - (today - a["d0"].int)
            if left > 0 { runs.append(Run(id: "ag\(n)", isAgency: true, roleName: a["role"].string.lowercased(), daysLeft: left, totalDays: Agency.laterWeeks * 7)) }
        }
        let travel: [Int: Int] = e.cityApplicantMinutes(companyID: companyID, personIDs: waiting.map(\.personID))
        let cards: [ApplicantCardSummary] = waiting.enumerated().map { (n: Int, a: Applicant) -> ApplicantCardSummary in
            return ApplicantCardSummary(
                id: a.personID, name: a.name, age: a.age, role: a.role,
                roleName: options.first(where: { (o: RoleOption) -> Bool in o.id == a.role })?.name ?? (a.role.prefix(1).uppercased() + a.role.dropFirst()),
                face: a.faceKey, cvImpression: a.cvImpression, seems: a.seems, resume: a.resume, referencesChecked: a.referencesChecked,
                trialLines: a.trialObservations,
                ask: e.applicantAskPreview(personID: a.personID, companyID: companyID)?.ask ?? a.marketMonthly,
                market: a.marketMonthly,
                experienceYears: a.claimedExperienceYears, trialCost: a.marketYearly / 12 / 4, order: n,
                stars: StaffProfile.stars(e.state.people[a.personID]?.claimedSkill ?? 0), minutes: travel[a.personID])
        }
        return HireScreenSummary(available: true, companyName: co.name, currencyCode: e.currency(for: co).country.currencyCode, roles: roles,
                                 blockAny: e.hireBlock(companyID: companyID), canMove: e.roomListing(companyID: companyID) != nil,
                                 freePlaces: e.workplaces(companyID: companyID)?.free, formOK: form != nil, formWho: who, runs: runs, applicants: cards,
                                 hours: e.customerHours(companyID: co.id))
    }
}

struct HireWorkersView: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var startRole: String? = nil
    var onHired: ((Int) -> Void)? = nil
    @State private var roleID = ""
    @State private var custom = ""
    @State private var method = Method.ad
    @State private var sort = ApplicantSort.best
    @State private var openID: Int?
    @State private var pending: PendingAction?
    @State private var talk: WorkerRef?
    @State private var typedFee: Double?
    @State private var pickedID: Int?
    @State private var scrolled = false
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbBack) private var back
    @Environment(\.mbHidesBack) private var hidesBack

    init(companyID: Int, startRole: String? = nil, onHired: ((Int) -> Void)? = nil) {
        self.companyID = companyID
        self.startRole = startRole
        self.onHired = onHired
    }

    static let roleCardMinimum: CGFloat = 120
    static let titleAir: CGFloat = MB.Space.l

    static func headline(_ lost: Int) -> String {
        lost > 0 ? "\(lost.countText("customer")) gave up waiting" : "Who do you need?"
    }

    enum Method: String, CaseIterable, Hashable { case ad = "Job ad", agency = "Agency" }

    enum ApplicantSort: String, CaseIterable, Hashable {
        case best = "Best match", ask = "Lowest ask", newest = "Newest"
    }

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID),
           let s = store.summary("hire.\(companyID)", { (g: GameEngine) -> HireScreenSummary in HireScreenSummary.make(g, companyID: companyID) }), s.available {
            let palette: CompanyPalette = CompanyPalette.of(hue: e.companyStyle(companyID: companyID).theme, tradeID: co.type)
            screen(s, e.currency(for: co), face(co, e), palette.appLook)
                .mbPhoneStyle(palette.appLook)
        } else {
            MBEmptyState.nothingFound(title: "This company is not available.").mbScreen(title: "Hire")
        }
    }

    private var typed: String { custom.trimmingCharacters(in: .whitespaces) }
    private var typing: Bool { !typed.isEmpty }
    private var activeRole: String { roleID.isEmpty ? (startRole ?? "") : roleID }

    private func chosen(_ s: HireScreenSummary) -> (id: String, name: String)? {
        if typing { return (typed, typed) }
        if let r = s.roles.first(where: { (o: HireScreenSummary.Role) -> Bool in o.id == activeRole }) { return (r.id, r.name) }
        return nil
    }

    private func ordered(_ list: [ApplicantCardSummary]) -> [ApplicantCardSummary] {
        switch sort {
        case .best: return list.sorted { (x: ApplicantCardSummary, y: ApplicantCardSummary) -> Bool in (x.experienceYears ?? 0) > (y.experienceYears ?? 0) }
        case .ask: return list.sorted { (x: ApplicantCardSummary, y: ApplicantCardSummary) -> Bool in x.ask < y.ask }
        case .newest: return list.sorted { (x: ApplicantCardSummary, y: ApplicantCardSummary) -> Bool in x.order > y.order }
        }
    }

    private func face(_ co: Company, _ e: GameEngine) -> CompanyFace {
        let style = e.companyStyle(companyID: co.id)
        let detail: String = [e.tradeName(co), e.cityName(co)].filter { (t: String) -> Bool in !t.isEmpty }.joined(separator: " in ")
        return CompanyFace(name: co.name, detail: detail, tradeID: co.type, logoID: e.companyLogoID(companyID: co.id), hue: style.theme,
                           mark: style.badge, backdropID: e.companyBackdrop(companyID: co.id), rating: "")
    }

    private func screen(_ s: HireScreenSummary, _ cur: Currency, _ look: CompanyFace, _ style: MBAppLook) -> some View {
        let pick = chosen(s)
        let filtered: [ApplicantCardSummary] = typing ? s.applicants : s.applicants.filter { (a: ApplicantCardSummary) -> Bool in pick.map { $0.id == a.role } ?? true }
        let shown: [ApplicantCardSummary] = ordered(filtered)
        return ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                CompanyTitle(face: look)
                    .padding(.top, Self.titleAir)
                content(s, cur, shown, pick?.id)
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.xl)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onScrollGeometryChange(for: Bool.self) { (g: ScrollGeometry) -> Bool in g.contentOffset.y + g.contentInsets.top > 4 } action: { (_: Bool, now: Bool) in scrolled = now }
        .safeAreaInset(edge: .top, spacing: 0) { topBar(style) }
        .safeAreaInset(edge: .bottom, spacing: 0) { actionBar(s, cur, pick, style.ground).coachAnchor(.hireActions, enabled: s.applicants.isEmpty && s.runs.isEmpty && pick != nil) }
        .mbClearsTabBar { CompanyHeaderGround(face: look, dimmed: false) }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .swipeBackEnabled()
        .mbConfirm($pending)
        .navigationDestination(item: $talk) { (w: WorkerRef) in
            HireTalkHost(companyID: companyID, personID: w.id, onHired: onHired)
        }
        .task(id: custom) {
            guard typing else { typedFee = nil; return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let e = store.engine else { return }
            let role: String = typed
            typedFee = method == .ad ? e.jobAdFee(companyID: companyID, role: role) : e.agencyFee(companyID: companyID, role: role)
        }
    }

    private func topBar(_ style: MBAppLook) -> some View {
        HStack(spacing: MB.Space.s) {
            if !hidesBack {
                PictureButton(icon: .back, label: "Back") { if let back { back() } else { dismiss() } }
                    .accessibilityIdentifier("back-button")
                    .coachAnchor(.back)
            }
            Text("Hire").mbText(.name, color: MB.ink).accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.xs)
        .background { style.ground.opacity(scrolled ? 1 : 0).ignoresSafeArea(edges: .top) }
    }

    @ViewBuilder private func content(_ s: HireScreenSummary, _ cur: Currency, _ shown: [ApplicantCardSummary], _ role: String?) -> some View {
        if let role, let pay = s.roles.first(where: { (o: HireScreenSummary.Role) -> Bool in o.id == role }) {
            JobMarketBlock(companyID: companyID, role: role, roleName: pay.name, wage: pay.pay, currency: cur)
            MBHairline()
        }
        if shown.isEmpty {
            problem(s)
            roleBlock(s, cur)
            MBHairline()
            statusCard(s, shown.count, role)
            if !s.runs.isEmpty {
                MBEmptyState(drawing: .emptyApplicants, title: "Your search is out. Replies arrive over the next days.")
                    .mbCard()
                    .accessibilityIdentifier("empty-applicants")
                    .coachAnchor(.hireWait)
            }
            MBHairline()
            methodBlock()
        } else {
            applicants(shown, cur)
            MBHairline()
            statusCard(s, shown.count, role)
            MBHairline()
            roleBlock(s, cur)
            MBHairline()
            methodBlock()
        }
    }

    @ViewBuilder private func problem(_ s: HireScreenSummary) -> some View {
        let lost: Int = s.hours?.turnedAway ?? 0
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(Self.headline(lost))
                .mbText(.pageTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if let hours = s.hours { CompanyHoursCard(hours: hours) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statusCard(_ s: HireScreenSummary, _ count: Int, _ role: String?) -> some View {
        let why: String? = role.flatMap { r in s.roles.first(where: { (o: HireScreenSummary.Role) -> Bool in o.id == r })?.block } ?? s.blockAny
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("Applicants").mbText(.cardTitle)
                Spacer()
                Text("\(count)").mbText(.cardFigure).contentTransition(.numericText(value: Double(count)))
            }
            ForEach(s.runs) { (run: HireScreenSummary.Run) in
                HStack(spacing: MB.Space.m) {
                    MBIconView(run.isAgency ? .personPlus : .inbox, size: MB.Icon.m, color: MB.brass)
                        .mbSlotWell(radius: MBRowMetrics.slot / 2)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(run.isAgency ? "Agency: \(run.roleName)" : "Ad for \(run.roleName)").mbText(.name)
                        Text(run.isAgency ? "Better suggestions are still coming" : "\(run.daysLeft.countText("day")) left \u{00B7} replies arrive here and in your inbox")
                            .mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: MB.Space.s)
                    MBRingGauge(value: Double(run.daysLeft) / Double(max(1, run.totalDays)), label: "Days left", tone: .brass, size: .s28, style: .thinning)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if s.runs.isEmpty { Text("No search running. Pick a role and how to look.").mbText(.caption, color: MB.inkSoft) }
            if let why {
                Text(why).mbText(.body, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                if s.canMove {
                    Button("Move to bigger premises") { askMove() }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small, onGold: false))
                }
            } else if let free = s.freePlaces {
                Text(free == 1 ? "1 free place" : "\(free) free places").mbText(.caption, color: MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(MBMotion.enter, value: s.runs)
    }

    private func askMove() {
        let cid = companyID
        pending = PendingAction(title: "Move to bigger premises?", message: "Cost: the move is paid now. Benefit: there is room to hire. Risk: you need the cash.",
                                button: "Move", tone: .info, icon: "house") {
            switch store.act({ $0.moveForRoom(companyID: cid) }) {
            case .ok?: store.show("Moved to bigger premises. There is room to hire.", tone: "good")
            case .notEnoughCash?: store.show("Not enough cash to move to bigger premises.", tone: "warn")
            case .bad?: store.show("No bigger premises could be taken now.", tone: "warn")
            case nil: break
            }
        }
    }

    private func applicants(_ shown: [ApplicantCardSummary], _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            HStack(alignment: .firstTextBaseline) {
                Text("Ready to start").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                Spacer(minLength: MB.Space.s)
                Text(shown.count == 1 ? "1 person" : "\(shown.count) people").mbText(.caption, color: MB.inkSoft)
            }
            if shown.count > 1 {
                CompanySwitchRow(items: ApplicantSort.allCases, selected: sort, title: { (x: ApplicantSort) -> String in x.rawValue }) { (x: ApplicantSort) in sort = x; pickedID = nil }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Sort")
                    .accessibilityIdentifier("hire-sort")
            }
            let chosen: ApplicantCardSummary? = shown.first(where: { (x: ApplicantCardSummary) -> Bool in x.id == pickedID }) ?? shown.first
            ForEach(shown.prefix(3)) { (x: ApplicantCardSummary) in readyRow(x, cur, selected: x.id == chosen?.id) }
            if let chosen {
                HStack(spacing: MB.Space.s) {
                    let waiting: Bool = store.engine?.waitsToHire(companyID: companyID, role: chosen.role) ?? false
                    Button(waiting ? "Asked to wait" : "Wait a week") { wait(chosen.role) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .disabled(waiting)
                        .accessibilityIdentifier("hire-wait-week")
                    Button("Offer " + cur.compact(chosen.ask)) { talk = WorkerRef(id: chosen.id) }
                        .buttonStyle(MBPrimaryButtonStyle())
                        .accessibilityIdentifier("hire-offer-wage")
                }
            }
            if let a = chosen {
                ApplicantPerson(people: shown, a: a, currency: cur, open: openID == a.id,
                                onPick: { (id: Int) in pickedID = id },
                                onToggle: { openID = openID == a.id ? nil : a.id },
                                onTrial: { pending = ApplicantTrial.ask(store, a, companyID: companyID, cur) },
                                onTalk: { talk = WorkerRef(id: a.id) })
            }
        }
    }

    private func readyRow(_ x: ApplicantCardSummary, _ cur: Currency, selected: Bool) -> some View {
        let travel: String = x.minutes.map { ", \($0) min away" } ?? ""
        return Button {
            MBHaptics.play(.select)
            pickedID = x.id
        } label: {
            HStack(spacing: MB.Space.m) {
                MBPortrait(face: x.face.map { MBArtKey.face($0) }, name: x.name, mood: nil, size: .s, label: x.name, ring: .none)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(x.name).mbText(.name)
                    Text("Skill \(x.stars) of \(StaffProfile.topStars)" + travel).mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(cur.compact(x.ask)).mbText(.rowFigure)
                    Text("asks").mbText(.caption, color: MB.inkSoft)
                }
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("hire-ready-\(x.id)")
    }

    private func wait(_ role: String) {
        let done: Bool = store.act { (e: inout GameEngine) -> Bool in e.waitAWeekToHire(companyID: companyID, role: role) } ?? false
        if done {
            MBHaptics.play(.outcomeGood)
            store.show("You will get a note in a week with what they ask then.", tone: "good")
        }
    }

    private func roleBlock(_ s: HireScreenSummary, _ cur: Currency) -> some View {
        let picked: HireScreenSummary.Role? = typing ? nil : s.roles.first(where: { (r: HireScreenSummary.Role) -> Bool in r.id == activeRole })
        let one = GridItem(.flexible(), spacing: MB.Space.s, alignment: .top)
        let small = GridItem(.adaptive(minimum: Self.roleCardMinimum), spacing: MB.Space.s, alignment: .top)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            LazyVGrid(columns: type.isAccessibilitySize ? [one] : [small], spacing: MB.Space.s) {
                ForEach(s.roles) { (r: HireScreenSummary.Role) in
                    roleCard(r, cur, isOn: !typing && r.id == activeRole)
                        .coachAnchor(.hireRole, enabled: r.id == s.roles.first?.id && picked == nil && !typing && s.applicants.isEmpty && s.runs.isEmpty)
                }
            }
            if let picked, !picked.effect.isEmpty { Text(picked.effect).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            Text(HireWords.otherJob).mbText(.caption, color: MB.inkSoft)
            MBField(text: $custom, placeholder: HireWords.otherJobHint)
                .accessibilityLabel(HireWords.otherJob)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func roleCard(_ r: HireScreenSummary.Role, _ cur: Currency, isOn: Bool) -> some View {
        let note: String = r.waiting > 0 ? "\(r.waiting) applied" : r.filled ? "Filled" : "a month"
        return Button {
            MBHaptics.play(.select)
            roleID = r.id
            custom = ""
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(r.name).mbText(.name).fixedSize(horizontal: false, vertical: true)
                Text(cur.compact(r.pay)).mbText(.rowFigure)
                Text(note).mbText(.caption, color: MB.inkSoft)
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.well))
            .overlay { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(isOn ? MB.ink : Color.clear, lineWidth: 2) }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("hire-role-\(r.id)")
    }

    private func methodBlock() -> some View {
        let share: String = Figures.percent(Agency.salaryShare, decimals: 0)
        let words: String = method == .ad
            ? "The ad runs four weeks. People answer a few at a time, and each reply comes as a message."
            : "Three suggestions now, better ones later. Costs far more than an ad, plus \(share) of the salary for \(Agency.months) months."
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("How to look").mbText(.caption, color: MB.inkSoft)
            CompanySwitchRow(items: Method.allCases, selected: method, title: { (m: Method) -> String in m.rawValue }) { (m: Method) in method = m }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("How to look")
            Text(words).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func actionBar(_ s: HireScreenSummary, _ cur: Currency, _ pick: (id: String, name: String)?, _ ground: Color) -> some View {
        let role: String = pick?.id ?? ""
        let fee: Double = typing
            ? (typedFee ?? 0)
            : s.roles.first(where: { (r: HireScreenSummary.Role) -> Bool in r.id == role }).map { method == .ad ? $0.adFee : $0.agencyFee } ?? 0
        var why: String? = nil
        if pick == nil { why = "Pick a role first." } else if method == .ad && !s.formOK { why = "This company cannot advertise now." }
        let title: String = (method == .ad ? "Post the ad" : "Engage the agency") + (role.isEmpty ? "" : " \u{00B7} " + cur.compact(fee))
        return VStack(spacing: MB.Space.xs) {
            if let why { Text(why).mbText(.caption, color: MB.inkSoft) }
            Button(title) {
                guard let pick, why == nil else { return }
                if method == .ad { askAd(pick, fee, cur, s.formWho) } else { askAgency(pick, fee, cur) }
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .disabled(why != nil)
            .accessibilityIdentifier(method == .ad ? "hire-post-ad" : "hire-engage-agency")
            if let weeks: Int = store.engine?.replacementGuaranteeWeeks {
                Text("Free replacement if they leave within \(weeks) weeks").mbText(.caption, color: MB.inkSoft)
                    .accessibilityIdentifier("hire-guarantee")
            }
        }
        .padding(.horizontal, MB.Space.page).padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) {
            ground.ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .top) { MBHairline() }
    }

    private func askAd(_ chosen: (id: String, name: String), _ fee: Double, _ cur: Currency, _ who: String) {
        let cid = companyID, role = chosen.id, name = chosen.name.lowercased()
        pending = PendingAction(title: "Post a job ad for a \(name)?", message: "Cost: \(cur.compact(fee)), paid now. Benefit: applicants answer over four weeks. Risk: none may suit." + who,
                                button: "Pay \(cur.compact(fee))", amount: fee, currency: cur, tone: .info, icon: "megaphone") {
            let r: JobAds.PostResult? = store.act { $0.postJobAd(companyID: cid, role: role) }
            switch r {
            case .posted(_, let n)?: store.show("Ad running. About \(n) \(n == 1 ? "person" : "people") should answer over the next weeks.", tone: "good")
            case .notEnoughCash(let f)?: store.show("Not enough cash: the ad costs \(cur.compact(f)).", tone: "warn")
            case .missingRecord(let why)?: store.show(why, tone: "warn")
            case .notPossible(let why)?: store.show(why, tone: "warn")
            case nil: break
            }
        }
    }

    private func askAgency(_ chosen: (id: String, name: String), _ fee: Double, _ cur: Currency) {
        let cid = companyID, role = chosen.id, name = chosen.name.lowercased()
        let share: String = Figures.percent(Agency.salaryShare, decimals: 0)
        pending = PendingAction(title: "Engage an agency for a \(name)?", message: "Cost: \(cur.compact(fee)) now, then \(share) of the hired person's salary for \(Agency.months) months. Benefit: suggestions at once and better ones over weeks. Risk: it is the dearest way.",
                                button: "Pay \(cur.compact(fee))", amount: fee, currency: cur, tone: .info, icon: "person.badge.plus") {
            let r: Agency.EngageResult? = store.act { $0.engageAgency(companyID: cid, role: role) }
            switch r {
            case .engaged(_, let ids)?: store.show("The agency has \(ids.count) suggestions for you now, more to follow.", tone: "good")
            case .notEnoughCash(let f)?: store.show("Not enough cash: the agency costs \(cur.compact(f)).", tone: "warn")
            case .missingRecord(let why)?: store.show(why, tone: "warn")
            case .notPossible(let why)?: store.show(why, tone: "warn")
            case nil: break
            }
        }
    }
}

struct CompanySwitchRow<T: Hashable>: View {
    var items: [T]
    var selected: T
    var title: (T) -> String
    var pick: (T) -> Void

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            ForEach(items, id: \.self) { (item: T) in
                CompanyPartButton(title: title(item), isOn: item == selected) { pick(item) }
            }
        }
        .padding(MB.Space.xs)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MB.well))
    }
}

extension GameStore {
    func openHire(companyID: Int) {
        Task { @MainActor [weak self] in self?.push(CompanyRoute.hire(companyID)) }
    }
}
