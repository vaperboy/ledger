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
    @State private var pending: PendingAction?
    @State private var detailID: Int?
    @State private var opened: InboxRowSummary?
    @State private var scrollTarget: Int?
    @State private var showOptions = false
    @State private var groupKey: String?
    @State private var searching = false
    @State private var showOffers = false
    @Environment(OnlineSession.self) private var online
    @AppStorage("inboxPinned") private var pinnedText = ""

    static let page = 40
    static let opening: InboxFilter = .needsYou

    private var pinned: Set<Int> { Set(pinnedText.split(separator: ",").compactMap { Int($0) }) }

    private var key: InboxKey {
        InboxKey(revision: store.revision, tab: tab, query: query, filter: companyFilter, kind: kind, limit: limit, pinnedText: pinnedText)
    }

    private func build() async {
        if summary != nil { await MBMotion.sleep(0.15) }
        guard !Task.isCancelled, let e = store.engine else { return }
        summary = InboxSummary.make(e, filter: tab, query: query, companyFilter: companyFilter, limit: limit, pinned: pinned, kind: kind)
    }

    private func allRows(_ s: InboxSummary) -> [InboxRowSummary] { s.pinned + s.sections.flatMap { $0.rows } }

    private func row(_ id: Int) -> InboxRowSummary? {
        summary.flatMap { (s: InboxSummary) -> InboxRowSummary? in allRows(s).first { $0.id == id } } ?? opened.flatMap { (r: InboxRowSummary) -> InboxRowSummary? in r.id == id ? r : nil }
    }

    private func show(_ r: InboxRowSummary) {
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
            .onChange(of: tab) { _, _ in
                limit = Self.page
                kind = nil
            }
            .onChange(of: kind) { _, _ in limit = Self.page }
            .onChange(of: store.depth(.phone)) { _, _ in detailID = nil }
            .mbSheet(isPresented: sheetShown, title: sheetTitle, detent: .page) { sheetContent }
            .mbSheet(isPresented: $showOptions, title: "Inbox", detent: .page) { optionsSheet(summary) }
            .mbConfirm($pending)
            .mbSheet(isPresented: $showOffers, title: "Private offers", detent: .page) { PrivateOffersList().environment(store).environment(online) }
            .task { await PrivateOffersModel.shared.refresh(online, store: store) }
            .peoplePage(title: PhoneApp.inbox.title) { header }
    }

    private func closeSheet() {
        detailID = nil
        groupKey = nil
    }

    private var sheetShown: Binding<Bool> {
        Binding(get: { detailID != nil || groupKey != nil }, set: { (shown: Bool) in
            if !shown {
                detailID = nil
                groupKey = nil
            }
        })
    }

    private var sheetTitle: String {
        detailID == nil ? (groupRows.first?.groupLabel ?? "Messages") : "Message"
    }

    private var header: some View {
        InboxHeader(tab: $tab, waiting: summary?.waiting ?? 0, unread: summary?.unread ?? 0, searching: searching,
                    onSearch: toggleSearch, onReadAll: markAllRead, onOptions: { showOptions = true })
    }

    private var inbox: some View {
        ScrollViewReader { (proxy: ScrollViewProxy) in
            MBScroll {
                if let s = summary {
                    list(s)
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
        let count: Int = PrivateOffersModel.shared.offers.count
        if count > 0 {
            let waiting: Int = PrivateOffersModel.shared.waiting
            Button { showOffers = true } label: {
                MBRow(title: "Private offers", subtitle: waiting > 0 ? "\(waiting) waiting for you" : (count == 1 ? "1 offer" : "\(count) offers"), chevron: true,
                      leading: { EmptyView() }, trailing: { EmptyView() })
                    .frame(minHeight: MB.Space.touch)
            }
            .buttonStyle(MBRowButtonStyle())
            .mbCard()
            .accessibilityIdentifier("inbox-offers")
        }
    }

    private func list(_ s: InboxSummary) -> some View {
        InboxList(summary: s, tab: tab, searching: searching, query: $query, kind: $kind, companyFilter: $companyFilter,
                  onOpen: { (r: InboxRowSummary) in show(r) },
                  onAnswer: { (r: InboxRowSummary, a: InboxAnswer) in answer(r, a) },
                  onGroup: { (k: String) in groupKey = k },
                  onMore: { limit += Self.page }) {
            dayOfferRow
            offersRow
            CityInboxSection()
        }
    }

    private func toggleSearch() {
        searching.toggle()
        if !searching { query = "" }
    }

    @ViewBuilder private var sheetContent: some View {
        if detailID != nil {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if groupKey != nil {
                    Button("Back") { detailID = nil }.buttonStyle(MBQuietButtonStyle())
                }
                detailSheet
            }
        } else {
            groupSheet
        }
    }

    private var groupSheet: some View {
        VStack(spacing: MB.Space.s) {
            ForEach(groupRows) { (r: InboxRowSummary) in
                InboxMessageView(row: r, onOpen: { show(r) }, onAnswer: { (a: InboxAnswer) in answer(r, a) })
            }
        }
        .onChange(of: groupRows.isEmpty) { _, empty in if empty && detailID == nil { groupKey = nil } }
    }

    @ViewBuilder private var detailSheet: some View {
        if let e = store.engine, let id = detailID, let m = e.state.messages.first(where: { $0.id == id }), let d = m.doc {
            InboxDocumentView(doc: d, close: { detailID = nil })
                .onAppear { store.markRead(m.id) }
        } else if let id = detailID, let r = row(id) {
            MessageDetail(row: r, onPin: { togglePin(r.id) }, leave: closeSheet)
        } else {
            Color.clear.onAppear { detailID = nil }
        }
    }

    @ViewBuilder private func optionsSheet(_ s: InboxSummary?) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let s, s.companies.count > 1 {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Show").mbText(.caption, color: MB.inkFaint)
                    WrapRow(spacing: MB.Space.s) {
                        MBChip(title: "Every company", isSelected: companyFilter == nil) { companyFilter = nil }
                        ForEach(s.companies) { (c: InboxCompany) in
                            MBChip(title: c.name, isSelected: companyFilter == c.id) { companyFilter = c.id }
                        }
                    }
                }
            }
            if let s, s.kinds.count > 1 || kind != nil {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("About").mbText(.caption, color: MB.inkFaint)
                    WrapRow(spacing: MB.Space.s) {
                        MBChip(title: "Everything", isSelected: kind == nil) { kind = nil }
                            .accessibilityIdentifier("inbox-kind-everything")
                        ForEach(s.kinds) { (k: InboxKind) in
                            MBChip(title: k.rawValue, isSelected: kind == k) { kind = k }
                                .accessibilityIdentifier("inbox-kind-" + k.rawValue)
                        }
                    }
                }
            }
            Button("Mark all read") { markAllRead() }
                .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                .disabled((s?.unread ?? 0) == 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
