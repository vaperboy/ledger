import SwiftUI
import GameCore
import Simulation
import Events
import Finance

private struct InboxKey: Hashable {
    var revision: Int
    var tab: InboxFilter
    var query: String
    var filter: Int?
    var kind: InboxKind?
    var limit: Int
    var pinnedText: String
}

struct InboxView: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbTabActive) private var tabActive
    @DayKept("inbox") private var tab: InboxFilter = InboxView.opening
    @State private var query = ""
    @State private var companyFilter: Int? = nil
    @State private var kind: InboxKind? = nil
    @State private var limit = InboxView.page
    @State private var summary: InboxSummary?
    @State private var summaryTab: InboxFilter?
    @State private var pending: PendingAction?
    @State private var detailID: Int?
    @State private var opened: InboxRowSummary?
    @State private var scrollTarget: Int?
    @State private var messageOptions = false
    @State private var showOptions = false
    @State private var groupKey: String?
    @State private var groupTotal = 0
    @State private var groupDone = ""
    @State private var answered: DecisionAnswered?
    @State private var searching = false
    @State private var showOffers = false
    @State private var chosenOffer: String?
    @State private var showFilter = false
    @State private var helpShown = false
    @State private var feedback: FeedbackModel?
    @State private var wantsFeedback = false
    @Environment(OnlineSession.self) private var online
    @AppStorage("inboxPinned") private var pinnedText = ""

    static let page = 40
    static let opening: InboxFilter = .needsYou

    static func isFiltering(_ tab: InboxFilter, company: Int?, kind: InboxKind?) -> Bool {
        company != nil || kind != nil || (tab != .all && tab != .needsYou)
    }

    static func tabForFiltering(_ tab: InboxFilter) -> InboxFilter { tab == .needsYou ? .all : tab }

    private var isFiltering: Bool { Self.isFiltering(tab, company: companyFilter, kind: kind) }

    private var shownCount: Int {
        guard let e = store.engine else { return 0 }
        return InboxSummary.count(e, filter: Self.tabForFiltering(tab), companyFilter: companyFilter, kind: kind)
    }

    private var pinned: Set<Int> { Set(pinnedText.split(separator: ",").compactMap { Int($0) }) }

    private var key: InboxKey {
        InboxKey(revision: store.revision, tab: tab, query: query, filter: companyFilter, kind: kind, limit: limit, pinnedText: pinnedText)
    }

    private func build() async {
        if summary != nil { await MBMotion.sleep(0.15) }
        guard !Task.isCancelled, let e = store.engine else { return }
        summary = InboxSummary.make(e, filter: tab, query: query, companyFilter: companyFilter, limit: limit, pinned: pinned, kind: kind)
        summaryTab = tab
    }

    private func allRows(_ s: InboxSummary) -> [InboxRowSummary] { s.pinned + s.sections.flatMap { $0.rows } }

    private func row(_ id: Int) -> InboxRowSummary? {
        summary.flatMap { (s: InboxSummary) -> InboxRowSummary? in allRows(s).first { $0.id == id } } ?? opened.flatMap { (r: InboxRowSummary) -> InboxRowSummary? in r.id == id ? r : nil }
    }

    private func show(_ r: InboxRowSummary) {
        answered = nil
        opened = r
        detailID = r.id
    }

    private func ask(_ r: InboxRowSummary, _ index: Int) {
        guard let e = store.engine, let message = e.state.messages.first(where: { $0.id == r.id }), message.options.indices.contains(index) else { return }
        if store.openLateContract(messageID: r.id, option: index) {
            detailID = nil
            groupKey = nil
            return
        }
        let opt: JSONValue = message.options[index]
        let label: String = e.displayText(opt["l"].string, companyID: message.companyID)
        pending = PendingAction(title: label, message: e.displayText(opt["d"].string, companyID: message.companyID), button: label, alwaysAsk: true) {
            payDue(message, index)
        }
    }

    private func payDue(_ message: Message, _ index: Int) {
        let result: DecisionAnswer? = store.answerDecision(messageID: message.id, option: index)
        if result?.applied ?? false {
            MBHaptics.play(.moneyOut(.m))
            store.announceDecision(answer: result)
        } else {
            MBHaptics.play(.refuse)
            store.tell("Not applied", "That way of paying could not cover the bill, so it is still open. Choose another way.", tone: "warn")
        }
    }

    private func answer(_ r: InboxRowSummary, _ a: InboxAnswer) {
        ask(r, a.index)
    }

    private var groupRows: [InboxRowSummary] {
        guard let key = groupKey, let s = summary else { return [] }
        return allRows(s).filter { $0.isOpen && $0.groupKey == key }
    }

    private func togglePin(_ id: Int) {
        var set: Set<Int> = pinned
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
        pinnedText = set.sorted().map(String.init).joined(separator: ",")
        MBHaptics.play(.tick)
    }

    private func markAllRead() {
        let n: Int = store.engine?.state.messages.filter { !DecisionPopups.countsForBadge($0) && !$0.isRead }.count ?? 0
        store.act { (e: inout GameEngine) in e.update { s, _, _ in for i in s.messages.indices where !DecisionPopups.countsForBadge(s.messages[i]) { s.messages[i].isRead = true } } }
        store.show("Marked \(n) message\(n == 1 ? "" : "s") as read. Open decisions stay open.", tone: "n")
        showOptions = false
    }

    private func takeRequest() {
        if store.takePrivateOffersRequest() { showOffers = true }
        guard let id = store.takeMessageRequest() else { return }
        query = ""
        searching = false
        showFilter = false
        companyFilter = nil
        kind = nil
        tab = .all
        if let i = store.engine?.state.inboxMessages.firstIndex(where: { $0.id == id }) { limit = max(limit, i + store.openDecisionCount + 20) }
        scrollTarget = id
    }

    var body: some View {
        inbox
            .task(id: tabActive ? key : nil) { if tabActive { await build() } }
            .onAppear { takeRequest() }
            .onChange(of: store.appRequest) { _, _ in takeRequest() }
            .onChange(of: query) { _, _ in limit = Self.page }
            .onChange(of: tab) { _, now in
                limit = Self.page
                if now == .needsYou {
                    kind = nil
                    companyFilter = nil
                }
            }
            .onChange(of: kind) { _, _ in limit = Self.page }
            .onChange(of: store.depth(.phone)) { _, _ in
                detailID = nil
                showOffers = false
            }
            .navigationDestination(isPresented: sheetShown) { messagePage }
            .mbSheet(isPresented: $showOptions, title: "Inbox", detent: .page, onDismiss: sendFeedback) { optionsSheet(summary) }
            .mbSheet(isPresented: $showFilter, title: "Filter", detent: .page) {
                InboxFilterPage(tab: $tab, companyFilter: $companyFilter, kind: $kind, companies: summary?.companies ?? [],
                                count: shownCount, close: { showFilter = false })
                    .environment(store)
            }
            .mbFeedbackHost($feedback)
            .mbConfirm($pending)
            .navigationDestination(isPresented: $showOffers) { offersPage }
            .task { await PrivateOffersModel.shared.refresh(online, store: store) }
            .peoplePage(title: PhoneApp.inbox.title) { header }
    }

    private func closeSheet() {
        detailID = nil
        groupKey = nil
        answered = nil
        groupDone = ""
    }

    private func openGroup(_ key: String) {
        groupDone = ""
        answered = nil
        groupKey = key
        groupTotal = groupRows.count
    }

    private var sheetShown: Binding<Bool> {
        Binding(get: { detailID != nil || groupKey != nil }, set: { (shown: Bool) in
            if !shown { closeSheet() }
        })
    }

    private var offersPage: some View {
        VStack(spacing: 0) {
            HStack(spacing: MB.Space.xs) {
                MBAppBack().environment(\.mbBack, {
                    if chosenOffer == nil { showOffers = false } else { chosenOffer = nil }
                })
                Spacer(minLength: MB.Space.xs)
            }
            .overlay {
                Text(chosenOffer == nil ? "Private offers" : "Offer").mbText(.screenTitle).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, MB.Space.touch * 2)
                    .accessibilityAddTraits(.isHeader)
            }
            .mbHeaderRow(inset: MB.Space.s)
            ScrollView {
                PrivateOffersList(chosen: $chosenOffer)
                    .padding(.horizontal, MB.Space.page)
                    .padding(.vertical, MB.Space.m)
            }
        }
        .mbAppPage()
        .mbPhoneStyle(PhoneApp.inbox.look)
        .environment(store)
        .environment(online)
        .onDisappear { chosenOffer = nil }
    }

    private var header: some View {
        let count: Int = shownCount
        let company: String? = companyFilter.map { (id: Int) -> String in summary?.companies.first { $0.id == id }?.name ?? "A former company" }
        let waiting: Int = (summary?.waiting ?? 0) + PrivateOffersModel.shared.waiting
        let headline: String = isFiltering ? InboxWords.filtered(count: count, filter: tab, kind: kind) : InboxWords.headline(waiting: waiting)
        let line: String = isFiltering
            ? InboxWords.filteredLine(company: company, unread: summary?.unread ?? 0)
            : InboxWords.line(waiting: waiting, dueToday: summary?.dueToday ?? 0, unread: summary?.unread ?? 0)
        return InboxHeader(tab: $tab, headline: headline, line: line, waiting: waiting, isFiltering: isFiltering,
                           chips: filterChips(company), onShowAll: showAll, onFilter: {
            tab = Self.tabForFiltering(tab)
            showFilter = true
        }, onOptions: {
            helpShown = false
            showOptions = true
        })
    }

    private func filterChips(_ company: String?) -> [InboxFilterChip] {
        var out: [InboxFilterChip] = []
        if tab != .all && tab != .needsYou {
            let title: String = tab == .handled ? "Answered" : (tab == .people ? "From people" : tab.rawValue)
            out.append(InboxFilterChip(id: "tab", title: title) { tab = .all })
        }
        if let company { out.append(InboxFilterChip(id: "company", title: company) { companyFilter = nil }) }
        if let k = kind { out.append(InboxFilterChip(id: "kind", title: k.rawValue) { kind = nil }) }
        return out
    }

    private func showAll() {
        tab = .all
        companyFilter = nil
        kind = nil
    }

    private func sendFeedback() {
        guard wantsFeedback else { return }
        wantsFeedback = false
        feedback = FeedbackModel(service: online.service, device: FeedbackDevice.current(), screenshot: FeedbackScreenMemory.shared.take(), place: PhoneApp.inbox.title)
    }

    private var inbox: some View {
        ScrollViewReader { (proxy: ScrollViewProxy) in
            MBScroll {
                if let s = summary {
                    MBTabPages(items: Self.swipeTabs, selection: $tab, spacing: MB.Space.gutter, lazy: true) { (f: InboxFilter) in
                        list(f == summaryTab ? s : beside(f) ?? s, filter: f)
                    }
                } else {
                    dayOfferRow
                    offersRow
                    CityInboxSection()
                }
            }
            .onChange(of: scrollTarget) { _, id in
                guard let id else { return }
                scrollTarget = nil
                withAnimation(MBMotion.enter) { proxy.scrollTo(id, anchor: .top) }
            }
        }
    }

    @ViewBuilder private var dayOfferRow: some View {
        if let e = store.engine, let offer = e.dayOffer {
            Button { store.reopenOffer() } label: {
                MBRow(title: offer.title, subtitle: OfferChoice.warning(daysLeft: e.dayOfferDaysLeft), chevron: true,
                      leading: { EmptyView() }, trailing: { EmptyView() })
                    .frame(minHeight: MB.Space.touch)
            }
            .buttonStyle(MBRowButtonStyle())
            .mbCard()
            .accessibilityIdentifier("inbox-day-offer")
        }
    }

    @ViewBuilder private var offersRow: some View {
        let offers: [PrivateOffer] = PrivateOffersModel.shared.offers
        if !offers.isEmpty {
            InboxOffersRow(offers: offers, money: { (v: Double) -> String in
                store.engine.map { (e: GameEngine) -> String in OfferMoney.text(v, e) } ?? ""
            }, onOpen: { showOffers = true })
        }
    }

    static let swipeTabs: [InboxFilter] = [.all, .needsYou]

    private func beside(_ filter: InboxFilter) -> InboxSummary? {
        store.memo("inbox.beside.\(filter.rawValue).\(pinnedText)") { (e: GameEngine) -> InboxSummary in
            InboxSummary.make(e, filter: filter, query: "", companyFilter: nil, limit: Self.page, pinned: pinned)
        }
    }

    private func list(_ s: InboxSummary, filter: InboxFilter) -> some View {
        InboxList(summary: s, tab: filter, searching: searching, query: $query, kind: kind,
                  onOpen: { (r: InboxRowSummary) in show(r) },
                  onAnswer: { (r: InboxRowSummary, a: InboxAnswer) in answer(r, a) },
                  onGroup: { (k: String) in openGroup(k) },
                  onMore: { if filter == tab { limit += Self.page } },
                  onEndSearch: toggleSearch) {
            dayOfferRow
            offersRow
            CityInboxSection()
        }
    }

    private func toggleSearch() {
        searching.toggle()
        if !searching { query = "" }
    }

    private var messagePage: some View {
        VStack(spacing: 0) {
            HStack(spacing: MB.Space.xs) {
                MBAppBack().environment(\.mbBack, { stepBack() })
                Spacer(minLength: MB.Space.xs)
                MBRoundButton(icon: .more, label: "Message options", size: 32) { messageOptions = true }
                    .accessibilityIdentifier("message-options")
            }
            .overlay {
                VStack(spacing: 0) {
                    Text(pageName).mbText(.screenTitle).lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    if !groupPlace.isEmpty { Text(groupPlace).mbText(.caption, color: MB.inkSoft) }
                }
                .padding(.horizontal, MB.Space.touch * 2)
            }
            .mbHeaderRow(inset: MB.Space.s)
            pageContent
        }
        .mbAppPage()
        .mbPhoneStyle(PhoneApp.inbox.look)
        .mbSheet(isPresented: $messageOptions, title: pageName, detent: .page, onDismiss: sendFeedback) { messageMenu }
    }

    private var openedDocument: InboxDocument? {
        guard let id = detailID else { return nil }
        return store.engine?.state.messages.first { $0.id == id }?.doc
    }

    private var pageName: String {
        if detailID == nil { return waitingRows.first?.groupLabel ?? "Messages" }
        if groupKey != nil, let label = groupRows.first?.groupLabel { return label }
        return openedDocument == nil ? "Message" : "Report"
    }

    private var waitingRows: [InboxRowSummary] {
        let open: Set<Int> = Set((store.engine?.state.messages ?? []).filter { $0.status == "open" }.map { $0.id })
        return groupRows.filter { open.contains($0.id) }
    }

    private var groupPlace: String {
        guard groupKey != nil, detailID != nil, answered == nil else { return "" }
        return DecisionPopupCard.place(total: groupTotal, left: waitingRows.count)
    }

    private var questionID: Int? {
        guard let id = detailID else { return nil }
        if answered?.id == id { return id }
        return store.engine?.state.messages.contains { $0.id == id && $0.hasAnswerPage } == true ? id : nil
    }

    private func stepBack() {
        answered = nil
        if groupKey != nil && detailID != nil && !waitingRows.isEmpty { detailID = nil } else { closeSheet() }
    }

    private func finished(_ done: DecisionAnswered, pay: PayRequest?) {
        guard groupKey != nil else {
            answered = done
            return
        }
        groupDone = PayAskWords.done(done, pay: pay, engine: store.engine)
        detailID = nil
        if waitingRows.isEmpty { closeSheet() }
    }

    @ViewBuilder private var pageContent: some View {
        if let id = detailID, let d = openedDocument {
            ScrollView {
                InboxDocumentView(doc: d, close: { detailID = nil })
                    .padding(.horizontal, MB.Space.page)
                    .padding(.vertical, MB.Space.m)
            }
            .onAppear { store.markRead(id) }
        } else if let id = questionID {
            InboxQuestionPage(messageID: id, pinned: pinned.contains(id), done: answered,
                              onAnswered: { (d: DecisionAnswered, pay: PayRequest?) in finished(d, pay: pay) }, onClose: closeSheet)
                .id(id)
                .onAppear { store.markRead(id) }
        } else if let id = detailID, let r = row(id) {
            MessageDetail(row: r, onAnswer: { (a: InboxAnswer) in answer(r, a) }, leave: closeSheet)
                .onAppear { store.markRead(id) }
        } else if detailID == nil {
            ScrollView {
                groupPage.padding(.horizontal, MB.Space.page).padding(.vertical, MB.Space.m)
            }
            .onChange(of: waitingRows.isEmpty) { _, empty in if empty && detailID == nil && groupKey != nil { closeSheet() } }
        } else {
            Color.clear.onAppear { detailID = nil }
        }
    }

    @ViewBuilder private var groupPage: some View {
        if waitingRows.first?.groupLabel == "Pay requests" {
            PayRequestGroup(rows: waitingRows, done: groupDone, onOpen: { (r: InboxRowSummary) in show(r) },
                            onAnswered: { (d: DecisionAnswered, pay: PayRequest?) in groupDone = PayAskWords.done(d, pay: pay, engine: store.engine) },
                            onLeave: closeSheet)
        } else {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text(InboxWords.group(waitingRows.first?.groupLabel ?? "Messages", count: waitingRows.count))
                    .mbText(.pageTitle)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                ForEach(waitingRows) { (r: InboxRowSummary) in
                    InboxMessageView(row: r, asCard: r.id == waitingRows.first?.id, onOpen: { show(r) }, onAnswer: { (a: InboxAnswer) in answer(r, a) })
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var messageMenu: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let id = detailID, let r = row(id) {
                option(r.isPinned ? "Unpin this message" : "Pin this message", icon: r.isPinned ? .unpin : .pin, id: "message-pin") {
                    togglePin(id)
                    messageOptions = false
                }
            }
            option("Help with messages", icon: .question, id: "message-help") { helpShown.toggle() }
            if helpShown, let text = PhoneApp.inbox.helpText {
                Text(text).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, MB.Space.m)
            }
            if FeedbackAccess.shared.canSend {
                option("Send feedback", icon: .feedback, id: "header-feedback") {
                    wantsFeedback = true
                    messageOptions = false
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func optionsSheet(_ s: InboxSummary?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            option("Search messages", icon: .search, id: "inbox-search-toggle") {
                if !searching { toggleSearch() }
                showOptions = false
            }
            option("Mark all as read", icon: .check, id: "inbox-read-all") { markAllRead() }
                .disabled((s?.unread ?? 0) == 0)
            option("Help with the Inbox", icon: .question, id: "inbox-help") { helpShown.toggle() }
            if helpShown, let text = PhoneApp.inbox.helpText {
                Text(text).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, MB.Space.m)
            }
            if FeedbackAccess.shared.canSend {
                option("Send feedback", icon: .feedback, id: "header-feedback") {
                    wantsFeedback = true
                    showOptions = false
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func option(_ title: String, icon: MBIcon, id: String, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(icon, size: MB.Icon.m, color: MB.brass)
                Text(title).mbText(.name, color: MB.ink)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch + MB.Space.s, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(id)
    }
}
