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
    var openings: [String] = []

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
                                 hours: e.customerHours(companyID: co.id), openings: e.teamOpenings(companyID: companyID).map(\.role))
    }
}

struct HireWorkersView: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var startRole: String? = nil
    var onHired: ((Int) -> Void)? = nil
    @State private var roleID = ""
    @State private var custom = ""
    @State private var step = Step.start
    @State private var sort = ApplicantSort.best
    @State private var more = false
    @State private var wageOpen = false
    @State private var talked: HireTalked?
    @State private var pending: PendingAction?
    @State private var talk: WorkerRef?
    @State private var typedFee: Double?
    @State private var typedAgencyFee: Double?
    @State private var pickedID: Int?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbBack) private var back

    init(companyID: Int, startRole: String? = nil, onHired: ((Int) -> Void)? = nil) {
        self.companyID = companyID
        self.startRole = startRole
        self.onHired = onHired
    }

    enum Step: Equatable { case start, role, search, check(Int) }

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

    static func article(_ name: String) -> String { "aeiou".contains(name.lowercased().first ?? "x") ? "an \(name)" : "a \(name)" }

    enum ApplicantSort: String, CaseIterable, Hashable {
        case best = "Best match", ask = "Lowest ask", newest = "Newest"

        var next: ApplicantSort {
            let all: [ApplicantSort] = Self.allCases
            return all[((all.firstIndex(of: self) ?? 0) + 1) % all.count]
        }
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

    private var current: Step { step == .start && startRole != nil ? .role : step }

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

    private func applicants(_ s: HireScreenSummary) -> [ApplicantCardSummary] {
        let role: String = chosen(s)?.id ?? ""
        return ordered(typing ? s.applicants : s.applicants.filter { (a: ApplicantCardSummary) -> Bool in a.role == role })
    }

    private var hired: HireTalked? {
        guard talk == nil, let talked, store.engine?.state.staff(ofBusiness: companyID).contains(where: { (m: StaffMember) -> Bool in m.id == talked.personID }) == true else { return nil }
        return talked
    }

    private func screen(_ s: HireScreenSummary, _ cur: Currency, _ ground: Color) -> some View {
        let shown: [ApplicantCardSummary] = applicants(s)
        let after: HireTalked? = hired
        let stepping: Bool = after == nil && current != (startRole == nil ? .start : .role)
        return MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let after {
                    HirePayoff(companyID: companyID, talked: after, currency: cur)
                } else {
                    switch current {
                    case .start: needPage(s, cur)
                    case .role:
                        if shown.isEmpty { searchPage(s, cur) } else { peoplePage(s, cur, shown) }
                    case .search: searchPage(s, cur)
                    case .check(let id): checkPage(shown, id, cur)
                    }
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
            } else if current == .start {
                bar(ground) { findButton(s) }
            }
        }
        .mbScreen(title: after != nil ? "" : title(s, shown), subtitle: after != nil || current == .start ? "" : s.companyName)
        .mbBack(stepping ? { stepBack() } : nil)
        .swipeBackEnabled(canStep: { stepping }, step: { stepBack() })
        .peopleRoom(companyID)
        .mbConfirm($pending)
        .navigationDestination(item: $talk) { (w: WorkerRef) in
            HireTalkHost(companyID: companyID, personID: w.id, onHired: onHired)
        }
        .task(id: custom) {
            guard typing else { typedFee = nil; typedAgencyFee = nil; return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let e = store.engine else { return }
            let role: String = typed
            typedFee = e.jobAdFee(companyID: companyID, role: role)
            typedAgencyFee = e.agencyFee(companyID: companyID, role: role)
        }
    }

    private func title(_ s: HireScreenSummary, _ shown: [ApplicantCardSummary]) -> String {
        let name: String = chosen(s)?.name.lowercased() ?? "worker"
        switch current {
        case .start: return s.companyName
        case .role: return shown.isEmpty ? "Hire \(Self.article(name))" : Self.appliedTitle(shown.count)
        case .search: return "Hire \(Self.article(name))"
        case .check(let id): return "Check " + HireWords.first(shown.first { $0.id == id }?.name ?? "")
        }
    }

    private func stepBack() {
        switch current {
        case .check, .search: step = .role
        case .role, .start: step = .start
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

    private func findButton(_ s: HireScreenSummary) -> some View {
        let pick = chosen(s)
        let title: String = pick.map { "Find \(Self.article($0.name.lowercased()))" } ?? "Pick a job first"
        return PeopleWideButton(title: title, disabled: pick == nil, id: "hire-find-role") {
            pickedID = nil
            step = .role
        }
        .coachAnchor(.hireActions, enabled: pick != nil)
    }

    @ViewBuilder private func needPage(_ s: HireScreenSummary, _ cur: Currency) -> some View {
        let pick = chosen(s)
        let role: HireScreenSummary.Role? = s.roles.first(where: { (o: HireScreenSummary.Role) -> Bool in o.id == pick?.id })
        let needed: [HireScreenSummary.Role] = s.roles.filter { s.openings.contains($0.id) || $0.waiting > 0 }
        let first: [HireScreenSummary.Role] = needed.isEmpty ? s.roles : needed
        let rest: [HireScreenSummary.Role] = s.roles.filter { (r: HireScreenSummary.Role) -> Bool in !first.contains { $0.id == r.id } }
        problem(s, role)
        roleBlock(first, cur, guide: true)
        if let picked = typing ? nil : role, !picked.effect.isEmpty {
            Text(picked.effect).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        } else if !typing {
            Text("Tap a job to see what it would change.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        blockedBlock(s, pick?.id)
        Button(more ? "Less" : "More") { withAnimation(MBMotion.fade) { more.toggle() } }
            .buttonStyle(MBQuietButtonStyle(textOnly: true))
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("hire-more")
        if more {
            if !rest.isEmpty { roleBlock(rest, cur, guide: false) }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(HireWords.otherJob).mbText(.caption, color: MB.inkSoft)
                MBField(text: $custom, placeholder: HireWords.otherJobHint)
                    .accessibilityLabel(HireWords.otherJob)
            }
            freePlaces(s)
            if let hours = s.hours { CompanyHoursCard(hours: hours) }
        }
    }

    @ViewBuilder private func freePlaces(_ s: HireScreenSummary) -> some View {
        if let free = s.freePlaces, s.blockAny == nil {
            Text(free == 1 ? "1 free place" : "\(free) free places").mbText(.caption, color: MB.inkSoft)
        }
    }

    @ViewBuilder private func searchPage(_ s: HireScreenSummary, _ cur: Currency) -> some View {
        if let pick = chosen(s) {
            let role: HireScreenSummary.Role? = typing ? nil : s.roles.first(where: { $0.id == pick.id })
            let adFee: Double = role?.adFee ?? typedFee ?? 0
            let agencyFee: Double = role?.agencyFee ?? typedAgencyFee ?? 0
            let blocked: Bool = (role?.block ?? s.blockAny) != nil
            let waiting: [ApplicantCardSummary] = applicants(s)
            let line: String = "Post an ad and people answer over the next four weeks."
            let candidates: String = !waiting.isEmpty ? Self.appliedTitle(waiting.count) : s.runs.isEmpty ? "None until you search" : "Replies arrive over the next days"
            let wanted: Bool = role.map { (r: HireScreenSummary.Role) -> Bool in (store.engine?.cityJobRole(companyID: companyID, role: r.id)?.percent ?? 0) > 0 } ?? false
            HireSearchPage(headline: "You need \(Self.article(pick.name.lowercased()))", line: line,
                           button: "Search \u{00B7} " + cur.amount(adFee), buttonID: "hire-post-ad",
                           disabled: blocked || !s.formOK, candidates: candidates, picture: 90,
                           guide: s.runs.isEmpty && waiting.isEmpty,
                           search: { askAd(pick, adFee, cur, s.formWho) }) {
                PeopleLink(icon: .personPlus, title: "Use an agency", value: cur.amount(agencyFee), note: agencyWords, id: "hire-engage-agency") {
                    if !blocked { askAgency(pick, agencyFee, cur) }
                }
                if let role, !wanted {
                    PeopleLink(icon: .stats, title: "Pay in this town", value: cur.amount(role.pay), id: "hire-town-pay") { wageOpen.toggle() }
                }
            }
            blockedBlock(s, pick.id)
            if !s.formOK { Text("This company cannot advertise now.").mbText(.caption, color: MB.inkSoft) }
            if !s.runs.isEmpty {
                runs(s)
                Text("Your search is out. Replies arrive over the next days.").mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("empty-applicants")
                    .coachAnchor(.hireWait)
            }
            if let role, wanted || wageOpen { JobMarketBlock(companyID: companyID, role: role.id, roleName: role.name, wage: role.pay, currency: cur) }
            guarantee
            freePlaces(s)
        }
    }

    @ViewBuilder private func peoplePage(_ s: HireScreenSummary, _ cur: Currency, _ shown: [ApplicantCardSummary]) -> some View {
        HireCandidatesPage(people: shown.map { $0.face(cur) }, picked: $pickedID, offer: { (f: HireFace) -> Void in
            if let e = store.engine { talked = HireTalked(personID: f.id, name: f.name, face: f.face, before: e.state) }
            talk = WorkerRef(id: f.id)
        }) { (f: HireFace) in
            PeopleLink(icon: .eye, title: "Check " + f.first, value: "CV, trial week, wait", id: "hire-check") { step = .check(f.id) }
            PeopleLink(icon: .magnifier, title: "Search again", id: "hire-search-again") { step = .search }
            if shown.count > 1 {
                PeopleLink(icon: .list, title: "Show first", value: sort.rawValue, id: "hire-sort") {
                    sort = sort.next
                    pickedID = nil
                }
            }
        }
        blockedBlock(s, chosen(s)?.id)
    }

    @ViewBuilder private func checkPage(_ shown: [ApplicantCardSummary], _ id: Int, _ cur: Currency) -> some View {
        if let person = shown.first(where: { $0.id == id }) {
            ApplicantCheck(a: person, currency: cur, waiting: store.engine?.waitsToHire(companyID: companyID, role: person.role) ?? false,
                           onTrial: { pending = ApplicantTrial.ask(store, person, companyID: companyID, cur) },
                           onWait: { wait(person.role) })
        } else {
            Color.clear.frame(width: 0, height: 0).onAppear { step = .role }
        }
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
            if let hours = s.hours { HireHourChart(hours: hours, extra: gain).padding(.top, MB.Space.l) }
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

    private func runs(_ s: HireScreenSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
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

    private func wait(_ role: String) {
        let done: Bool = store.act { (e: inout GameEngine) -> Bool in e.waitAWeekToHire(companyID: companyID, role: role) } ?? false
        if done {
            MBHaptics.play(.outcomeGood)
            store.show("You will get a note in a week with the new pay.", tone: "good")
        }
    }

    private func roleBlock(_ roles: [HireScreenSummary.Role], _ cur: Currency, guide: Bool) -> some View {
        let one = GridItem(.flexible(), spacing: MB.Space.s, alignment: .top)
        let small = GridItem(.adaptive(minimum: Self.roleCardMinimum(roles.map(\.name))), spacing: MB.Space.s, alignment: .top)
        return LazyVGrid(columns: type.isAccessibilitySize ? [one] : [small], spacing: MB.Space.s) {
            ForEach(roles) { (r: HireScreenSummary.Role) in
                roleCard(r, cur, isOn: !typing && r.id == activeRole)
                    .coachAnchor(.hireRole, enabled: guide && r.id == roles.first?.id && activeRole.isEmpty && !typing)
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
            wageOpen = false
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

    private var agencyWords: String {
        let share: String = Figures.percent(Agency.salaryShare, decimals: 0)
        return "Three people now, plus \(share) of the pay for \(Agency.months) months."
    }

    @ViewBuilder private var guarantee: some View {
        if let weeks: Int = store.engine?.replacementGuaranteeWeeks {
            Text("Free replacement if they leave within \(weeks) weeks").mbText(.caption, color: MB.inkSoft)
                .accessibilityIdentifier("hire-guarantee")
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
