import SwiftUI
import GameCore

@MainActor
enum AuthorReports {
    static func send(_ author: ContentAuthor, reason: ReportReason, note: String, service: any OnlineService, store: GameStore) async -> Bool {
        let said: String = author.about.isEmpty ? note : "[\(author.about)] \(note)"
        let spec = WriteSpec(op: "report_player", args: ["p_target": .string(author.ref), "p_reason": .string(reason.rawValue)], label: "Report",
                             scope: "report:\(author.ref)", overlay: nil, expect: nil,
                             call: { () async throws -> JSONValue in
                                 try await service.reportAuthor(author, reason: reason, note: said)
                                 return .null
                             })
        switch await OnlineActions.shared.perform(spec) {
        case .done:
            store.tell("", "Report sent. Thank you.", tone: "good")
            return true
        case .rolledBack, .pending:
            store.show("The report was not sent. Try again.", tone: "warn")
            return false
        }
    }

    static func block(_ author: ContentAuthor, service: any OnlineService, store: GameStore) async {
        do {
            try await service.blockAuthor(author)
            store.tell("", "Blocked.")
        } catch {
            store.show(OnlineWords.friendly(error), tone: "warn")
        }
    }
}

struct AuthorSafetySheets: ViewModifier {
    var author: ContentAuthor?
    @Binding var reporting: ReportTarget?
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @Environment(GameStore.self) private var store
    @State private var pending: PendingAction?

    func body(content: Content) -> some View {
        content
            .mbSheet(item: $reporting, title: { _ in "Report or block" }, detent: .page) { (t: ReportTarget) in
                ReportSheet(target: t, onSend: { (_: ReportTarget, reason: ReportReason, note: String) in
                    guard let author, let online else { return }
                    Task { _ = await AuthorReports.send(author, reason: reason, note: note, service: online.service, store: store) }
                }, title: "Report or block", onBlock: { askBlock() })
            }
            .mbConfirm($pending)
    }

    private func askBlock() {
        guard let author, let online else { return }
        pending = PendingAction.online(title: "Block \(author.name)?", effect: "they are removed from your friends and requests, and cannot find you in search or send you requests.",
                                       button: "Block", destructive: true, tone: .danger, icon: "hand.raised") {
            Task { await AuthorReports.block(author, service: online.service, store: store) }
        }
    }
}

struct AuthorSafetyButton: View {
    var author: ContentAuthor
    var compact = false
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var reporting: ReportTarget?

    var body: some View {
        if let online, online.isSignedIn, !(author.isPlayer && (author.ref.isEmpty || author.ref == online.accountID)) {
            label.modifier(AuthorSafetySheets(author: author, reporting: $reporting))
        }
    }

    @ViewBuilder private var label: some View {
        if compact {
            MBRoundButton(icon: .warning, label: "Report or block \(author.name)", size: 44) { open() }
                .accessibilityIdentifier("author-safety")
        } else {
            Button("Report or block") { open() }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("author-safety")
        }
    }

    private func open() {
        reporting = ReportTarget(id: author.ref, name: author.name)
    }
}
