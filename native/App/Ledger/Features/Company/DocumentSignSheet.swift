import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct LicencesSummary: ScreenSummary {
    var lines: [LicenceLine]
}

enum LicenceWords {
    static func held(_ lines: [LicenceLine], papers: [FinanceLine] = []) -> String {
        let done: Int = lines.filter { $0.form.status == "ok" }.count + papers.filter { $0.label.hasSuffix(" \u{2713}") }.count
        return "\(done) of \(lines.count + papers.count) held"
    }

    static func papers(_ all: [FinanceLine], without lines: [LicenceLine]) -> [FinanceLine] {
        let shown: Set<String> = Set(lines.map { (l: LicenceLine) -> String in l.form.name })
        return all.filter { (p: FinanceLine) -> Bool in !shown.contains(p.label.replacingOccurrences(of: " \u{2713}", with: "")) }
    }

    static func card(_ lines: [LicenceLine]) -> LicenceLine? {
        lines.first { $0.form.status == "ok" }
    }

    static func unlocks(_ l: LicenceLine) -> String {
        let what: String = l.unlocks.joined(separator: ", ")
        return l.together.isEmpty ? "Unlocks " + what : "Needed for " + what + ", with " + l.together.joined(separator: " and ")
    }

    static func need(_ l: LicenceLine) -> String { l.required ? "Required" : "Optional extra" }

    static func detail(_ l: LicenceLine) -> String {
        let answer: String = l.form.weeks == 0 ? "" : " \u{00B7} answer in about \(Figures.counted(l.form.weeks, "week", "weeks"))"
        switch l.form.status {
        case "ok": return "Held \u{00B7} " + unlocks(l)
        case "applied": return "Under review" + (l.form.answerWeek.map { " \u{00B7} answer by " + GameCalendar.dateString(week: $0) } ?? "")
        case "rejected": return "Refused: apply again \u{00B7} " + unlocks(l) + answer
        case "lapsed": return "Lapsed: apply again \u{00B7} " + unlocks(l) + answer
        default: return unlocks(l) + answer
        }
    }

    static func canApply(_ status: String) -> Bool { ["", "rejected", "lapsed"].contains(status) }

    static func renewal(_ f: DocumentForm) -> (label: String, value: String) {
        guard let week = f.validUntilWeek else { return ("Valid", "No expiry") }
        return ("Valid until", GameCalendar.dateString(week: week))
    }

    static func coming(_ f: DocumentForm, fee: String) -> String? {
        guard let weeks = f.weeksValid else { return nil }
        if f.renewalDue { return "Unpaid: \(fee), lapses in \(Figures.counted(weeks, "week", "weeks"))" }
        return f.renewalSoon ? "Renews in \(Figures.counted(weeks, "week", "weeks")), \(fee)" : nil
    }
}

struct CompanyLicences: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var stamped: String?
    @State private var sealShown = false

    var body: some View {
        let lines: [LicenceLine] = store.summary("licences.\(company.id)") {
            LicencesSummary(lines: $0.licences(companyID: company.id))
        }?.lines ?? []
        let shown: LicenceLine? = LicenceWords.card(lines)
        let papers: [FinanceLine] = LicenceWords.papers(engine.financeOverview(companyID: company.id).licences, without: lines)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            CompanyPageArt(height: 200) { MBArt(.file("moment.contract"), anchor: .top) }
            if lines.isEmpty && papers.isEmpty {
                MBEmptyState(drawing: .emptyLicences, title: "This business has no licences to add.")
                    .accessibilityIdentifier("empty-licences")
            } else {
                if let shown { paper(shown) }
                VStack(spacing: 0) {
                    ForEach(lines.filter { (l: LicenceLine) -> Bool in l.id != shown?.id }) { (l: LicenceLine) in
                        MBHairline()
                        row(l)
                    }
                    MBHairline()
                }
                if !papers.isEmpty { CompanyPapersList(engine: engine, company: company, lines: papers) }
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
    }

    private func paper(_ l: LicenceLine) -> some View {
        let renewal = LicenceWords.renewal(l.form)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                Text(l.form.name).mbText(.storyTitle).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                MBIconView(.shield, size: MB.Icon.m * 2, color: MB.gain)
                    .accessibilityHidden(true)
            }
            Text("\(l.form.issuer) licenses \(company.name). \(LicenceWords.unlocks(l)).")
                .mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            MBHairline()
            fact(renewal.label, renewal.value)
            if let note = LicenceWords.coming(l.form, fee: store.compact(l.form.renewalFee, in: company)) {
                Text(note).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbPaperInk()
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.paper))
        .accessibilityElement(children: .combine)
        .overlay { seal(l) }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(label).mbText(.bodyStrong)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.bodyStrong).multilineTextAlignment(.trailing)
        }
    }

    private func row(_ l: LicenceLine) -> some View {
        let held: Bool = l.form.status == "ok"
        let price: String = l.form.fee > 0 ? store.compact(l.form.fee, in: company) : "Free"
        return HStack(alignment: .center, spacing: MB.Space.m) {
            MBIconView(held ? .check : .lock, size: MB.Icon.m, color: held ? MB.gain : MB.brass)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(l.form.name).mbText(.name)
                Text(held ? "Held" : LicenceWords.detail(l)).mbText(.caption, color: MB.inkSoft)
                if !held && l.required { Text(LicenceWords.need(l)).mbText(.caption, color: MB.loss) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            if held {
                let renewal = LicenceWords.renewal(l.form)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(renewal.value).mbText(.rowFigure)
                    if let note = LicenceWords.coming(l.form, fee: store.compact(l.form.renewalFee, in: company)) {
                        Text(note).mbText(.caption, color: MB.caution)
                    }
                }
            } else if LicenceWords.canApply(l.form.status) {
                Button(price) { apply(l) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .small))
                    .mbFixedUnlessLarge()
                    .accessibilityLabel("\(l.form.status == "" ? "Apply" : "Apply again") for \(l.form.name), \(price)")
                    .accessibilityIdentifier("licence-apply-\(l.id)")
            } else {
                Text(price).mbText(.rowFigure)
            }
        }
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
        .overlay { seal(l) }
    }

    private func apply(_ l: LicenceLine) {
        let id: Int = company.id
        switch store.act({ $0.applyForDocument(companyID: id, documentID: l.id) }) {
        case .ok?:
            store.show("\(l.form.name): approved.", tone: "good")
            stamped = l.id
        case .notEnoughCash?:
            MBHaptics.play(.refuse)
            store.show("Not enough cash in \(company.name) for the \(store.compact(l.form.fee, in: company)) fee.", tone: "warn")
        case nil: break
        default:
            store.show("That application is already in.", tone: "warn")
        }
    }

    @ViewBuilder private func seal(_ l: LicenceLine) -> some View {
        if stamped == l.id && sealShown {
            MBSeal(text: "Approved").transition(.opacity)
        }
    }
}
