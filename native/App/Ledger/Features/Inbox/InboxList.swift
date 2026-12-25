import SwiftUI
import GameCore
import Simulation

struct InboxList<Below: View>: View {
    let summary: InboxSummary
    let tab: InboxFilter
    let searching: Bool
    @Binding var query: String
    let kind: InboxKind?
    let onOpen: (InboxRowSummary) -> Void
    let onAnswer: (InboxRowSummary, InboxAnswer) -> Void
    let onGroup: (String) -> Void
    let onMore: () -> Void
    let onEndSearch: () -> Void
    @ViewBuilder var below: () -> Below

    var body: some View {
        if searching {
            HStack(spacing: MB.Space.s) {
                MBField(text: $query, placeholder: "Search inbox")
                    .accessibilityIdentifier("inbox-search")
                InboxTextButton(title: "Done", icon: .close, action: onEndSearch)
            }
        }
        if !summary.pinnedAsking.isEmpty { group(title: "Pinned", rows: summary.pinnedAsking, index: 0) }
        ForEach(summary.askingSections) { (sec: InboxRowSection) in
            group(title: sec.title, rows: sec.rows, index: 0)
        }
        below()
        if summary.isEmpty { InboxEmpty(tab: tab, kind: kind, query: query) }
        ForEach(Array(summary.payroll.enumerated()), id: \.offset) { (p: (offset: Int, element: String)) in payrollCard(p.element) }
        if !summary.pinnedOther.isEmpty { group(title: "Pinned", rows: summary.pinnedOther, index: 1) }
        ForEach(Array(summary.otherSections.enumerated()), id: \.element.id) { (i: Int, sec: InboxRowSection) in
            group(title: sec.title, rows: sec.rows, index: i + 2)
        }
        if summary.hidden > 0 { Color.clear.frame(height: 1).onAppear { onMore() } }
    }

    private func group(title: String, rows: [InboxRowSummary], index: Int) -> some View {
        InboxSectionView(title: title, entries: InboxEntry.build(rows), featured: summary.featuredCardID, onOpen: onOpen, onAnswer: onAnswer, onGroup: onGroup)
            .inboxArrive(index)
    }

    private func payrollCard(_ text: String) -> some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            InboxGlyphDisc(icon: .bank)
            Text(text).mbText(.body).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

}

private enum InboxChunk: Identifiable {
    case card(InboxRowSummary)
    case list([InboxEntry])

    var id: String {
        switch self {
        case .card(let r): return "card\(r.id)"
        case .list(let entries): return "list" + (entries.first?.id ?? "")
        }
    }

    static func split(_ entries: [InboxEntry], featured: Int?) -> [InboxChunk] {
        var out: [InboxChunk] = []
        var run: [InboxEntry] = []
        for entry in entries {
            if case .row(let r) = entry, r.id == featured {
                if !run.isEmpty { out.append(.list(run)) }
                run = []
                out.append(.card(r))
            } else {
                run.append(entry)
            }
        }
        if !run.isEmpty { out.append(.list(run)) }
        return out
    }
}

private struct InboxSectionView: View {
    let title: String
    let entries: [InboxEntry]
    let featured: Int?
    let onOpen: (InboxRowSummary) -> Void
    let onAnswer: (InboxRowSummary, InboxAnswer) -> Void
    let onGroup: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !title.isEmpty {
                Text(title).mbText(.cardTitle).padding(.top, MB.Space.s)
                    .accessibilityAddTraits(.isHeader)
            }
            ForEach(InboxChunk.split(entries, featured: featured)) { (chunk: InboxChunk) in chunkView(chunk) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func chunkView(_ chunk: InboxChunk) -> some View {
        switch chunk {
        case .card(let r):
            message(r)
        case .list(let list):
            VStack(spacing: 0) {
                ForEach(list) { (entry: InboxEntry) in
                    switch entry {
                    case .row(let r):
                        message(r)
                    case .group(let g):
                        InboxGroupRow(group: g, onOpen: { onGroup(g.key) })
                    }
                }
            }
        }
    }

    private func message(_ r: InboxRowSummary) -> some View {
        InboxMessageView(row: r, asCard: r.id == featured, onOpen: { onOpen(r) }, onAnswer: { (a: InboxAnswer) in onAnswer(r, a) })
    }
}

struct InboxEmpty: View {
    let tab: InboxFilter
    let kind: InboxKind?
    let query: String

    private var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        if isSearching {
            MBEmptyState.nothingFound(title: "No message matches \u{201C}\(query)\u{201D}.")
                .padding(.top, MB.Space.xl)
        } else if let kind {
            MBEmptyState.nothingFound(title: "Nothing about \(kind.rawValue.lowercased()) here.")
                .padding(.top, MB.Space.xl)
        } else {
            MBEmptyState(drawing: .emptyInbox, title: emptyTitle)
                .accessibilityIdentifier("empty-inbox")
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
        }
    }

    private var emptyTitle: String {
        switch tab {
        case .needsYou: return "Nothing needs you."
        case .people: return "Nothing from your team or customers yet."
        case .money: return "Nothing about money yet."
        case .handled: return "Nothing handled yet."
        case .all: return "No messages yet. Staff, customers and the bank write to you here."
        }
    }
}
