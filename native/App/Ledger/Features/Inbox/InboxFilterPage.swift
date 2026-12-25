import SwiftUI
import GameCore

struct InboxFilterPage: View {
    @Binding var tab: InboxFilter
    @Binding var companyFilter: Int?
    @Binding var kind: InboxKind?
    let companies: [InboxCompany]
    let count: Int
    let close: () -> Void
    @Environment(GameStore.self) private var store

    private var filtering: Bool { InboxView.isFiltering(tab, company: companyFilter, kind: kind) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("What do you want to see?").mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(InboxWords.now(count: count, filtering: filtering)).mbText(.body, color: MB.inkSoft)
            }
            group("Messages") {
                WrapRow(spacing: MB.Space.s) {
                    chip("All", on: tab == .all || tab == .needsYou, id: "inbox-filter-page-all") { tab = .all }
                    chip("From people", on: tab == .people, id: "inbox-filter-People") { tab = .people }
                    chip("Answered", on: tab == .handled, id: "inbox-filter-Handled") { tab = .handled }
                }
            }
            if companies.count > 1 {
                group("Company") {
                    if companies.count > 4 {
                        ScrollView(.horizontal) { HStack(spacing: MB.Space.s) { companyChips } }
                            .scrollIndicators(.hidden)
                    } else {
                        WrapRow(spacing: MB.Space.s) { companyChips }
                    }
                }
            }
            group("About") {
                WrapRow(spacing: MB.Space.s) {
                    chip("Everything", on: kind == nil, id: "inbox-kind-everything") { kind = nil }
                    ForEach(InboxKind.allCases) { (k: InboxKind) in
                        chip(k.rawValue, on: kind == k, id: "inbox-kind-" + k.rawValue) { kind = k }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetFooter {
            Button("Show " + InboxWords.messages(count), action: close)
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("inbox-filter-show")
        }
    }

    @ViewBuilder private var companyChips: some View {
        chip(InboxWords.everyCompany(companies.count), on: companyFilter == nil, id: "inbox-company-every") { companyFilter = nil }
        ForEach(companies) { (c: InboxCompany) in
            InboxChip(title: c.name, isOn: companyFilter == c.id, identifier: "inbox-company-\(c.id)", logo: logo(c.id)) { companyFilter = c.id }
        }
    }

    private func logo(_ id: Int) -> MBArtKey? {
        guard id != 0, let e = store.engine else { return nil }
        let cell: String = e.companyLogoID(companyID: id)
        return cell.isEmpty ? nil : .cell(sheet: "logos", cell: cell)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.bodyStrong, color: MB.inkSoft)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chip(_ title: String, on: Bool, id: String, action: @escaping () -> Void) -> some View {
        InboxChip(title: title, isOn: on, identifier: id, action: action)
    }
}
