import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct DocumentFormSummary: ScreenSummary {
    var form: DocumentForm?
}

struct LicencesSummary: ScreenSummary {
    var lines: [LicenceLine]
}

struct DocumentSignSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var documentID: String
    var onClose: () -> Void
    var onApproved: (() -> Void)? = nil

    var body: some View {
        let summary = store.summary("doc.\(companyID).\(documentID)") {
            DocumentFormSummary(form: $0.documentForm(companyID: companyID, documentID: documentID))
        }
        Group {
            if let f = summary?.form, let co = store.engine?.state.company(companyID) {
                SignPopup(title: f.name, to: f.issuer, note: f.note,
                          fee: f.fee > 0 ? store.compact(f.fee, in: co) : "Free",
                          wait: f.weeks == 0 ? "at once" : "in about \(Figures.counted(f.weeks, "week", "weeks"))",
                          button: f.status == "rejected" ? "Sign and apply again" : "Sign and send",
                          caption: f.weeks == 0 ? "The authority approves it as soon as you send it." : "The authority answers in about \(Figures.counted(f.weeks, "week", "weeks")).",
                          closesFirst: false, onSend: { send(f, co) }, onClose: onClose)
            }
        }
    }

    private func send(_ f: DocumentForm, _ co: Company) {
        let r = store.act { $0.applyForDocument(companyID: companyID, documentID: documentID) }
        switch r {
        case .ok?:
            store.show("\(f.name): approved.", tone: "good")
            onApproved?()
        case .notEnoughCash?:
            store.show("Not enough cash in \(co.name) for the \(store.compact(f.fee, in: co)) fee.", tone: "warn")
        default:
            store.show("That application is already in.", tone: "warn")
        }
        onClose()
    }
}

struct CompanyLicences: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var signing: String?
    @State private var stamped: String?
    @State private var sealShown = false

    var body: some View {
        let lines = store.summary("licences.\(company.id)") {
            LicencesSummary(lines: $0.licences(companyID: company.id))
        }?.lines ?? []
        let held = lines.filter { $0.form.status == "ok" }.count
        let formName = lines.first { $0.id == signing }?.form.name ?? ""
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            head(held: held, total: lines.count)
            if lines.isEmpty {
                MBEmptyState(drawing: .emptyLicences, title: "This business has no licences to add.")
                    .accessibilityIdentifier("empty-licences")
            } else {
                ForEach(lines) { l in card(l) }
            }
        }
        .onChange(of: stamped) { _, id in
            guard id != nil else { return }
            sealShown = false
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(MBMotion.reward) { sealShown = true }
                try? await Task.sleep(for: .milliseconds(2400))
                withAnimation(MBMotion.exit) { sealShown = false }
                stamped = nil
            }
        }
        .mbSheet(isPresented: Binding(get: { signing != nil }, set: { if !$0 { signing = nil } }), title: formName, detent: .fit) {
            if let id = signing {
                DocumentSignSheet(companyID: company.id, documentID: id, onClose: { signing = nil }, onApproved: { stamped = id })
            }
        }
    }

    private func head(held: Int, total: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                        Text("\(held) of \(total)").mbText(.bigFigure).monospacedDigit()
                        Text("held").mbText(.caption)
                    }
                    Text("Licences let the company sell things it could not sell before.").mbText(.caption)
                }
                Spacer(minLength: MB.Space.s)
                MBRingGauge(value: Double(held) / Double(max(1, total)), label: "Licences held", tone: .brass, size: .s64,
                            style: .segments(max(1, total)))
            }
        }
        .mbCard()
    }

    private func status(_ f: DocumentForm) -> (String, MBStatusPill.State) {
        switch f.status {
        case "ok": return ("Held", .ok)
        case "applied": return ("Under review" + (f.answerWeek.map { " · answer by " + GameCalendar.dateString(week: $0) } ?? ""), .tight)
        case "rejected": return ("Refused: apply again", .bad)
        case "lapsed": return ("Lapsed: apply again", .bad)
        default: return ("Not applied", .closed)
        }
    }

    private func card(_ l: LicenceLine) -> some View {
        let held = l.form.status == "ok"
        let s = status(l.form)
        let unlock = "Unlocks " + l.unlocks.joined(separator: ", ") + (l.form.weeks == 0 ? " · approved as soon as you send it" : " · answer in about \(Figures.counted(l.form.weeks, "week", "weeks"))")
        return HStack(alignment: .top, spacing: MB.Space.m) {
            MBIconView(.licence, size: MB.Icon.m, color: held ? MB.gain : MB.brass)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(MB.well))
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(l.form.name).mbText(.name)
                Text(unlock).mbText(.caption)
                MBStatusPill(text: s.0, state: s.1)
                if ["", "rejected", "lapsed"].contains(l.form.status) {
                    Button(l.form.status == "" ? "Apply" : "Apply again") { signing = l.id }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("licence-apply-\(l.id)")
                }
            }
            Spacer(minLength: MB.Space.s)
            Text(l.form.fee > 0 ? store.compact(l.form.fee, in: company) : "Free").mbText(.rowFigure)
        }
        .padding(MB.Space.m)
        .mbCard(lift: .flat)
        .overlay {
            if stamped == l.id && sealShown {
                MBSeal(text: "Approved").transition(.opacity)
            }
        }
    }
}
