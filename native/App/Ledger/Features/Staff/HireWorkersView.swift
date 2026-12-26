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
        var more: Int? = nil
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
        let served: Int? = e.customersADay(companyID: companyID)
        let roles: [Role] = options.map { (r: RoleOption) -> Role in
            Role(id: r.id, name: r.name, filled: r.filled, effect: (r.filled ? "Filled already. " : "") + r.effect,
                 waiting: waiting.filter { (a: Applicant) -> Bool in a.role == r.id }.count,
                 adFee: e.jobAdFee(companyID: companyID, role: r.id), agencyFee: e.agencyFee(companyID: companyID, role: r.id),
                 block: e.hireBlock(companyID: companyID, role: r.id), pay: e.goingRate(for: .worker(role: r.id), companyID: companyID),
                 more: served.flatMap { (now: Int) -> Int? in e.customersADay(companyID: companyID, adding: r.id).map { (with: Int) -> Int in max(0, with - now) } })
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
    @State private var more = false
    @State private var talked: HireTalked?
    @State private var pending: PendingAction?
    @State private var talk: WorkerRef?
    @State private var typedFee: Double?
    @State private var pickedID: Int?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbBack) private var back

    init(companyID: Int, startRole: String? = nil, onHired: ((Int) -> Void)? = nil) {
        self.companyID = companyID
        self.startRole = startRole
        self.onHired = onHired
    }

    static let roleCardFloor: CGFloat = 100

    static func roleCardMinimum(_ names: [String]) -> CGFloat {
        let widest: CGFloat = names.flatMap { $0.split(separator: " ") }
            .map { MBFont.width(String($0), size: MBTextRole.name.size, weight: MBTextRole.name.weight) }.max() ?? 0
        return max(roleCardFloor, widest.rounded(.up) + 2 * MB.Space.m + 1)
    }

    static func headline(_ lost: Int, stillWaiting: Bool = false) -> String {
        if lost <= 0 { return "Who do you need?" }
        let who: String = lost == 1 ? "1 person" : "\(lost) people"
        if stillWaiting { return who + " a day " + (lost == 1 ? "is" : "are") + " still waiting at closing" }
        return who + " a day " + (lost == 1 ? "gives" : "give") + " up waiting"
    }

    static func previewWords(role: String, left: Int, of away: Int, stillWaiting: Bool) -> String {
        if left >= away { return "One more \(role) does not shorten the queue." }
        let end: String = stillWaiting ? "still be waiting" : "still give up"
        return "One more \(role): about \(left) of \(away) would \(end)."
    }

    static func appliedTitle(_ count: Int) -> String { count == 1 ? "1 person applied" : "\(count) people applied" }

    enum Method: String, CaseIterable, Hashable { case ad = "Job ad", agency = "Agency" }

    enum ApplicantSort: String, CaseIterable, Hashable {
        case best = "Best match", ask = "Lowest ask", newest = "Newest"
    }

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID),
           let s = store.summary("hire.\(companyID)", { (g: GameEngine) -> HireScreenSummary in HireScreenSummary.make(g, companyID: companyID) }), s.available {
            let ground: Color = CompanyPalette.of(hue: e.companyStyle(companyID: companyID).theme, tradeID: co.type).appLook.ground
            screen(s, e.currency(for: co), ground)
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

    private var hired: HireTalked? {
        guard talk == nil, let talked, store.engine?.state.staff(ofBusiness: companyID).contains(where: { (m: StaffMember) -> Bool in m.id == talked.personID }) == true else { return nil }
        return talked
    }

    private func screen(_ s: HireScreenSummary, _ cur: Currency, _ ground: Color) -> some View {
        let pick = chosen(s)
        let filtered: [ApplicantCardSummary] = typing ? s.applicants : s.applicants.filter { (a: ApplicantCardSummary) -> Bool in pick.map { $0.id == a.role } ?? true }
        let shown: [ApplicantCardSummary] = ordered(filtered)
        let person: ApplicantCardSummary? = shown.first(where: { (x: ApplicantCardSummary) -> Bool in x.id == pickedID }) ?? shown.first
        let after: HireTalked? = hired
        let title: String = after != nil ? "" : shown.isEmpty ? s.companyName : Self.appliedTitle(shown.count)
        return MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let after {
                    HirePayoff(companyID: companyID, talked: after, currency: cur)
                } else {
                    content(s, cur, shown, person, pick)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, MB.Space.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if after != nil {
                bar(ground) {
                    PeopleWideButton(title: s.hours == nil ? "Back to the company" : "Back to the shop", id: "hire-payoff-done") { leave() }
                }
            } else if let person {
                bar(ground) { talkButton(person) }
            } else {
                findBar(s, cur, pick, ground)
                    .coachAnchor(.hireActions, enabled: s.applicants.isEmpty && s.runs.isEmpty && pick != nil)
            }
        }
        .mbScreen(title: title)
        .peopleRoom(companyID)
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

    private func leave() {
        if let back { back() } else { dismiss() }
    }

    private func bar<Content: View>(_ ground: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: MB.Space.xs) { content() }
            .padding(.horizontal, MB.Space.page).padding(.vertical, MB.Space.s)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .background(alignment: .bottom) { ground.ignoresSafeArea(edges: .bottom) }
    }

    private func talkButton(_ a: ApplicantCardSummary) -> some View {
        PeopleWideButton(title: "Talk to " + HireWords.first(a.name), id: "hire-talk-terms") {
            if let e = store.engine { talked = HireTalked(personID: a.id, name: a.name, face: a.face, before: e.state) }
            talk = WorkerRef(id: a.id)
        }
        .coachAnchor(.hireApplicant)
    }

    @ViewBuilder private func content(_ s: HireScreenSummary, _ cur: Currency, _ shown: [ApplicantCardSummary], _ person: ApplicantCardSummary?,
                                      _ pick: (id: String, name: String)?) -> some View {
        let role: HireScreenSummary.Role? = s.roles.first(where: { (o: HireScreenSummary.Role) -> Bool in o.id == pick?.id })
        let wanted: Bool = role.map { (r: HireScreenSummary.Role) -> Bool in (store.engine?.cityJobRole(companyID: companyID, role: r.id)?.percent ?? 0) > 0 } ?? false
        if let person {
            ApplicantPerson(people: shown, a: person, currency: cur, more: more,
                            onPick: { (id: Int) in pickedID = id },
                            onTrial: { pending = ApplicantTrial.ask(store, person, companyID: companyID, cur) })
        } else {
            problem(s, role)
            roleBlock(s, cur)
            if pick != nil { Text(methodWords).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        blockedBlock(s, pick?.id)
        if wanted, let role { JobMarketBlock(companyID: companyID, role: role.id, roleName: role.name, wage: role.pay, currency: cur) }
        if person == nil && !s.runs.isEmpty {
            statusCard(s)
            MBEmptyState(drawing: .emptyApplicants, title: "Your search is out. Replies arrive over the next days.")
                .mbCard()
                .accessibilityIdentifier("empty-applicants")
                .coachAnchor(.hireWait)
        }
        Button(more ? "Less" : "More") { withAnimation(MBMotion.fade) { more.toggle() } }
            .buttonStyle(MBQuietButtonStyle(textOnly: true))
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("hire-more")
        if more { extras(s, cur, shown, person, pick, wanted ? nil : role) }
    }

    @ViewBuilder private func extras(_ s: HireScreenSummary, _ cur: Currency, _ shown: [ApplicantCardSummary], _ person: ApplicantCardSummary?,
                                     _ pick: (id: String, name: String)?, _ market: HireScreenSummary.Role?) -> some View {
        if let person {
            waitButton(person)
            if shown.count > 1 {
                CompanySwitchRow(items: ApplicantSort.allCases, selected: sort, title: { (x: ApplicantSort) -> String in x.rawValue }) { (x: ApplicantSort) in sort = x; pickedID = nil }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Sort")
                    .accessibilityIdentifier("hire-sort")
            }
            MBHairline()
            roleBlock(s, cur)
        }
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(HireWords.otherJob).mbText(.caption, color: MB.inkSoft)
            MBField(text: $custom, placeholder: HireWords.otherJobHint)
                .accessibilityLabel(HireWords.otherJob)
        }
        if person != nil {
            VStack(spacing: MB.Space.xs) {
                methodSwitch
                Text(methodWords).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                searchButton(s, cur, pick, primary: false)
                guarantee
            }
        }
        if person != nil || s.runs.isEmpty { statusCard(s) }
        if let market { JobMarketBlock(companyID: companyID, role: market.id, roleName: market.name, wage: market.pay, currency: cur) }
        if let hours = s.hours { CompanyHoursCard(hours: hours) }
    }

    @ViewBuilder private func problem(_ s: HireScreenSummary, _ role: HireScreenSummary.Role?) -> some View {
        let lost: Int = s.hours?.turnedAwayADay ?? 0
        let away: Int = s.hours?.turnedAway ?? 0
        let gain: Int = typing ? 0 : role?.more ?? 0
        let waiting: Bool = s.hours?.theyWait ?? false
        let ends: Bool = away > 0 && gain >= away
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(ends ? "One more \(role?.name.lowercased() ?? "") ends the queue" : Self.headline(lost, stillWaiting: waiting))
                .mbText(.pageTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("people-headline")
            if let hours = s.hours { HireHourChart(hours: hours, extra: gain) }
            if let role, !typing, away > 0, role.more != nil {
                Text(Self.previewWords(role: role.name.lowercased(), left: max(0, away - gain), of: away, stillWaiting: waiting))
                    .mbText(.bodyStrong).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("hire-preview")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func blockedBlock(_ s: HireScreenSummary, _ role: String?) -> some View {
        if let why = role.flatMap({ r in s.roles.first(where: { (o: HireScreenSummary.Role) -> Bool in o.id == r })?.block }) ?? s.blockAny {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(why).mbText(.body, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                if s.canMove {
                    Button("Move to bigger premises") { askMove() }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small, onGold: false))
                }
            }
        }
    }

    private func statusCard(_ s: HireScreenSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("Applicants").mbText(.cardTitle)
                Spacer()
                Text("\(s.applicants.count)").mbText(.cardFigure).contentTransition(.numericText(value: Double(s.applicants.count)))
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
            if let free = s.freePlaces, s.blockAny == nil {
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

    private func waitButton(_ a: ApplicantCardSummary) -> some View {
        let waiting: Bool = store.engine?.waitsToHire(companyID: companyID, role: a.role) ?? false
        return PeopleWideButton(title: waiting ? "Asked to wait" : "Wait a week", primary: false, disabled: waiting, id: "hire-wait-week") { wait(a.role) }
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
        let small = GridItem(.adaptive(minimum: Self.roleCardMinimum(s.roles.map(\.name))), spacing: MB.Space.s, alignment: .top)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            LazyVGrid(columns: type.isAccessibilitySize ? [one] : [small], spacing: MB.Space.s) {
                ForEach(s.roles) { (r: HireScreenSummary.Role) in
                    roleCard(r, cur, isOn: !typing && r.id == activeRole)
                        .coachAnchor(.hireRole, enabled: r.id == s.roles.first?.id && picked == nil && !typing && s.applicants.isEmpty && s.runs.isEmpty)
                }
            }
            if let picked, !picked.effect.isEmpty {
                Text(picked.effect).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            } else if !typing {
                Text("Tap a job to see what it would change.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func roleCard(_ r: HireScreenSummary.Role, _ cur: Currency, isOn: Bool) -> some View {
        let note: String = r.waiting > 0 ? "\(r.waiting) applied" : r.filled ? "Filled" : ""
        return Button {
            MBHaptics.play(.select)
            roleID = r.id
            custom = ""
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(r.name).mbText(.name).fixedSize(horizontal: false, vertical: true)
                Text(cur.amount(r.pay) + " a month").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if !note.isEmpty { Text(note).mbText(.caption, color: MB.ink) }
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
            .overlay { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(isOn ? MB.ink : Color.clear, lineWidth: 2) }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("hire-role-\(r.id)")
    }

    private var methodWords: String {
        let share: String = Figures.percent(Agency.salaryShare, decimals: 0)
        return method == .ad
            ? "The ad runs four weeks. People answer a few at a time, and each reply comes as a message."
            : "Three suggestions now, better ones later. Costs far more than an ad, plus \(share) of the salary for \(Agency.months) months."
    }

    private var methodSwitch: some View {
        CompanySwitchRow(identifier: "hire-method", items: Method.allCases, selected: method, title: { (m: Method) -> String in m.rawValue }) { (m: Method) in method = m }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("How to look")
    }

    @ViewBuilder private var guarantee: some View {
        if let weeks: Int = store.engine?.replacementGuaranteeWeeks {
            Text("Free replacement if they leave within \(weeks) weeks").mbText(.caption, color: MB.inkSoft)
                .accessibilityIdentifier("hire-guarantee")
        }
    }

    private func searchButton(_ s: HireScreenSummary, _ cur: Currency, _ pick: (id: String, name: String)?, primary: Bool) -> some View {
        let role: String = pick?.id ?? ""
        let fee: Double = typing
            ? (typedFee ?? 0)
            : s.roles.first(where: { (r: HireScreenSummary.Role) -> Bool in r.id == role }).map { method == .ad ? $0.adFee : $0.agencyFee } ?? 0
        let why: String? = pick != nil && method == .ad && !s.formOK ? "This company cannot advertise now." : nil
        let empty: String = (s.hours?.turnedAwayADay ?? 0) > 0 ? "Who do you need?" : "Pick a job"
        let title: String = pick == nil ? empty : (method == .ad ? "Post the ad" : "Engage the agency") + " \u{00B7} " + cur.amount(fee)
        return VStack(spacing: MB.Space.xs) {
            if let why { Text(why).mbText(.caption, color: MB.inkSoft) }
            PeopleWideButton(title: title, primary: primary, disabled: pick == nil || why != nil, id: method == .ad ? "hire-post-ad" : "hire-engage-agency") {
                guard let pick, why == nil else { return }
                if method == .ad { askAd(pick, fee, cur, s.formWho) } else { askAgency(pick, fee, cur) }
            }
        }
    }

    private func findBar(_ s: HireScreenSummary, _ cur: Currency, _ pick: (id: String, name: String)?, _ ground: Color) -> some View {
        bar(ground) {
            if pick != nil { methodSwitch }
            searchButton(s, cur, pick, primary: true)
            if pick != nil { guarantee }
        }
    }

    private func askAd(_ chosen: (id: String, name: String), _ fee: Double, _ cur: Currency, _ who: String) {
        let cid = companyID, role = chosen.id, name = chosen.name.lowercased()
        pending = PendingAction(title: "Post a job ad for a \(name)?", message: "Cost: \(cur.amount(fee)), paid now. Benefit: applicants answer over four weeks. Risk: none may suit." + who,
                                button: "Pay \(cur.amount(fee))", amount: fee, currency: cur, tone: .info, icon: "megaphone") {
            let r: JobAds.PostResult? = store.act { $0.postJobAd(companyID: cid, role: role) }
            switch r {
            case .posted(_, let n)?: store.show("Ad running. About \(n) \(n == 1 ? "person" : "people") should answer over the next weeks.", tone: "good")
            case .notEnoughCash(let f)?: store.show("Not enough cash: the ad costs \(cur.amount(f)).", tone: "warn")
            case .missingRecord(let why)?: store.show(why, tone: "warn")
            case .notPossible(let why)?: store.show(why, tone: "warn")
            case nil: break
            }
        }
    }

    private func askAgency(_ chosen: (id: String, name: String), _ fee: Double, _ cur: Currency) {
        let cid = companyID, role = chosen.id, name = chosen.name.lowercased()
        let share: String = Figures.percent(Agency.salaryShare, decimals: 0)
        pending = PendingAction(title: "Engage an agency for a \(name)?", message: "Cost: \(cur.amount(fee)) now, then \(share) of the hired person's salary for \(Agency.months) months. Benefit: suggestions at once and better ones over weeks. Risk: it is the dearest way.",
                                button: "Pay \(cur.amount(fee))", amount: fee, currency: cur, tone: .info, icon: "person.badge.plus") {
            let r: Agency.EngageResult? = store.act { $0.engageAgency(companyID: cid, role: role) }
            switch r {
            case .engaged(_, let ids)?: store.show("The agency has \(ids.count) suggestions for you now, more to follow.", tone: "good")
            case .notEnoughCash(let f)?: store.show("Not enough cash: the agency costs \(cur.amount(f)).", tone: "warn")
            case .missingRecord(let why)?: store.show(why, tone: "warn")
            case .notPossible(let why)?: store.show(why, tone: "warn")
            case nil: break
            }
        }
    }
}

struct CompanySwitchRow<T: Hashable>: View {
    var identifier = ""
    var items: [T]
    var selected: T
    var title: (T) -> String
    var pick: (T) -> Void

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            ForEach(items, id: \.self) { (item: T) in
                CompanyPartButton(title: title(item), isOn: item == selected) { pick(item) }
                    .accessibilityIdentifier(identifier.isEmpty ? "" : identifier + "-" + title(item).lowercased())
            }
        }
        .padding(MB.Space.xs)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MBInk(MB.well)))
    }
}

extension GameStore {
    func openHire(companyID: Int) {
        Task { @MainActor [weak self] in self?.push(CompanyRoute.hire(companyID)) }
    }
}
