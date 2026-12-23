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
    @State private var tab: InboxFilter = .all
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
    @AppStorage("inboxPinned") private var pinnedText = ""

    static let page = 40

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

    private func showsCard(_ r: InboxRowSummary) -> Bool {
        r.isDecision && !r.isDue && r.isOpen
    }

    @ViewBuilder private func rowView(_ r: InboxRowSummary) -> some View {
        if showsCard(r), let e = store.engine, let m = e.state.messages.first(where: { $0.id == r.id }) {
            DecisionPanel(summary: DecisionCardSummary.make(m, in: e), currencyCode: e.homeCurrency.country.currencyCode, linksToInbox: false)
                .id(r.id)
        } else {
            InboxMailRow(row: r, onOpen: { show(r) }, onAnswer: { (a: InboxAnswer) in answer(r, a) })
                .id(r.id)
        }
    }

    private func segments(_ entries: [InboxEntry]) -> [[InboxEntry]] {
        var out: [[InboxEntry]] = []
        for entry in entries {
            if case .row(let r) = entry, showsCard(r) {
                out.append([entry])
            } else if let last = out.last, !(last.count == 1 && isCard(last[0])) {
                out[out.count - 1].append(entry)
            } else {
                out.append([entry])
            }
        }
        return out
    }

    private func isCard(_ entry: InboxEntry) -> Bool {
        if case .row(let r) = entry { return showsCard(r) }
        return false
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
        guard let id = store.takeMessageRequest() else { return }
        query = ""
        companyFilter = nil
        kind = nil
        tab = .all
        if let i = store.engine?.state.inboxMessages.firstIndex(where: { $0.id == id }) { limit = max(limit, i + store.openDecisionCount + 20) }
        scrollTarget = id
    }

    var body: some View {
        let s: InboxSummary? = summary
        ScrollViewReader { (proxy: ScrollViewProxy) in
            MBScroll {
                if let s { content(s) }
            }
            .onChange(of: scrollTarget) { _, id in
                guard let id else { return }
                scrollTarget = nil
                withAnimation(MBMotion.enter) { proxy.scrollTo(id, anchor: .top) }
            }
        }
        .task(id: key) { await build() }
        .onAppear { takeRequest() }
        .onChange(of: store.appRequest) { _, _ in takeRequest() }
        .onChange(of: query) { _, _ in limit = Self.page }
        .onChange(of: tab) { _, _ in
            limit = Self.page
            kind = nil
        }
        .onChange(of: kind) { _, _ in limit = Self.page }
        .onChange(of: store.depth(.phone)) { _, _ in detailID = nil }
        .mbSheet(isPresented: Binding(get: { detailID != nil || groupKey != nil }, set: { if !$0 { detailID = nil; groupKey = nil } }),
                 title: detailID == nil ? (groupRows.first?.groupLabel ?? "Messages") : "Message", detent: detailDetent) { sheetContent }
        .mbSheet(isPresented: $showOptions, title: "Inbox", detent: .fit) { optionsSheet(s) }
        .mbConfirm($pending)
        .mbScreen(title: PhoneApp.inbox.title, accent: PhoneApp.inbox.mbAccent, pinned: {
            PhoneTabBar().padding(.bottom, MB.Space.s)
        }, trailing: {
            MBRoundButton(icon: .list, label: "Inbox options") { showOptions = true }
        })
    }

    @ViewBuilder private func content(_ s: InboxSummary) -> some View {
        if let o = store.summary("inbox.overview", { (e: GameEngine) -> InboxOverview in InboxOverview.make(e) }) {
            InboxOverviewCard(overview: o)
        }
        filters(s)
        MBField(text: $query, placeholder: "Search inbox")
            .accessibilityIdentifier("inbox-search")
        if s.kinds.count > 1 || kind != nil { InboxKindChips(kinds: s.kinds, selection: $kind) }
        if let f = companyFilter { filterLine(s, f) }
        if s.isEmpty { empty }
        ForEach(Array(s.payroll.enumerated()), id: \.offset) { (p: (offset: Int, element: String)) in payrollCard(p.element) }
        if !s.pinned.isEmpty { group(title: "Pinned", rows: s.pinned) }
        ForEach(s.sections) { (sec: InboxRowSection) in
            group(title: sec.title, rows: sec.rows)
        }
        if s.hidden > 0 { Color.clear.frame(height: 1).onAppear { limit += Self.page } }
    }

    private func filters(_ s: InboxSummary?) -> some View {
        MBSegmented(selection: $tab, items: [InboxFilter.all, .needsYou, .handled],
                    title: { (f: InboxFilter) -> String in f == .needsYou && (s?.waiting ?? 0) > 0 ? "\(f.rawValue) \(s?.waiting ?? 0)" : f.rawValue },
                    style: .tabs, label: "Inbox filter", identifier: { (f: InboxFilter) -> String in "inbox-filter-" + f.rawValue })
    }

    private func group(title: String, rows: [InboxRowSummary]) -> some View {
        let entries: [InboxEntry] = InboxEntry.build(rows)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            if !title.isEmpty {
                Text(title).mbText(.cardTitle, color: MB.ink).padding(.top, MB.Space.s)
                    .accessibilityAddTraits(.isHeader)
            }
            ForEach(Array(segments(entries).enumerated()), id: \.offset) { (_: Int, chunk: [InboxEntry]) in
                if chunk.count == 1, isCard(chunk[0]), case .row(let r) = chunk[0] {
                    rowView(r)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(chunk.enumerated()), id: \.element.id) { (i: Int, entry: InboxEntry) in
                            if i > 0 { MBHairline() }
                            switch entry {
                            case .row(let r):
                                rowView(r)
                            case .group(let g):
                                InboxGroupRow(group: g, onOpen: { groupKey = g.key })
                            }
                        }
                    }
                    .mbCard(lift: .flat)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func payrollCard(_ text: String) -> some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            MBIconWell(icon: .coinOut, color: MB.caution)
            Text(text).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func filterLine(_ s: InboxSummary, _ filter: Int) -> some View {
        HStack {
            Text("Only " + (s.companies.first { $0.id == filter }?.name ?? "A former company")).mbText(.caption, color: MB.inkSoft)
            Spacer()
            Button("Show all") { companyFilter = nil }.buttonStyle(MBQuietButtonStyle())
        }
    }

    private var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    @ViewBuilder private var empty: some View {
        if isSearching {
            MBEmptyState.nothingFound(title: "No message matches \u{201C}\(query)\u{201D}.")
                .padding(.top, MB.Space.xl)
        } else if let kind {
            MBEmptyState.nothingFound(title: "Nothing about \(kind.rawValue.lowercased()) here.")
                .padding(.top, MB.Space.xl)
        } else if tab == .needsYou {
            MBEmptyState(drawing: .emptyInbox, title: "Nothing needs you.")
                .accessibilityIdentifier("empty-inbox")
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
        } else if tab == .handled {
            MBEmptyState(drawing: .emptyInbox, title: "Nothing handled yet.")
                .accessibilityIdentifier("empty-inbox")
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
        } else {
            MBEmptyState(drawing: .emptyInbox, title: "No messages yet. Staff, customers and the bank write to you here.")
                .accessibilityIdentifier("empty-inbox")
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
        }
    }

    private var detailDetent: MBSheetDetent {
        guard let id = detailID, let r = row(id) else { return groupKey == nil ? .fit : .full }
        return r.hasDocument ? .full : .fit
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
            ForEach(groupRows) { (r: InboxRowSummary) in rowView(r) }
        }
        .onChange(of: groupRows.isEmpty) { _, empty in if empty && detailID == nil { groupKey = nil } }
    }

    @ViewBuilder private var detailSheet: some View {
        if let e = store.engine, let id = detailID, let m = e.state.messages.first(where: { $0.id == id }), let d = m.doc {
            InboxDocumentView(doc: d, close: { detailID = nil })
                .onAppear { store.markRead(m.id) }
        } else if let id = detailID, let r = row(id) {
            MessageDetail(row: r, onPin: { togglePin(r.id) })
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
            Button("Mark all read") { markAllRead() }
                .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                .disabled((s?.unread ?? 0) == 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
