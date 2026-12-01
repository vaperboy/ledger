import SwiftUI
import Simulation
import SaveSystem
import Countries

struct SaveSlotsView: View {
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Namespace private var ns
    @State private var rows: [SlotRow] = []
    @State private var open: String? = nil
    @State private var renaming: String? = nil
    @State private var renameText = ""
    @State private var renameInvalid = false
    @State private var pending: PendingAction? = nil
    @State private var showInfo = false
    @State private var backedUp: Date? = CloudBackup.lastBackup
    @State private var backingUp = false

    struct SlotRow: Identifiable {
        var id: String
        var summary: SaveSummary?
        var currency: Currency?
    }

    private static let countries: [Country] = (try? CountryBook.bundled().countries) ?? []

    private var limit: Int { ent.effective.saveSlots(now: Date()) + SeasonModel.shared.pass.bonusSaveSlots }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("\(rows.count) of \(limit) careers").mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: 8)
                ProMark(feature: .saveSlots)
            }
            ForEach(rows) { (r: SlotRow) in careerCard(r) }
            newCareer
            if CloudConfig.iCloudReady { cloud }
        }
        .task { reload() }
        .mbConfirm($pending)
        .mbSheet(isPresented: $showInfo, title: "Careers", detent: .fit) {
            Text("Each slot is its own career. A career always goes on from its latest day: there is no going back to an earlier save.")
                .mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func reload() {
        let all: [SlotRow] = store.slotList().map { item in
            let currency: Currency? = item.summary.flatMap { s in
                Self.countries.first { $0.code == s.countryCode }.map { Currency(country: $0, rates: ExchangeRates()) }
            }
            return SlotRow(id: item.slot, summary: item.summary, currency: currency)
        }
        rows = all.sorted { (a: SlotRow, b: SlotRow) -> Bool in
            if a.id == "current" { return true }
            if b.id == "current" { return false }
            return a.id < b.id
        }
    }

    private func toggle(_ r: SlotRow) {
        MBHaptics.play(.tick)
        let animation: Animation = open == r.id ? MBMotion.exit : MBMotion.enter
        withAnimation(reduceMotion ? MBMotion.fade : animation) {
            open = open == r.id ? nil : r.id
            renaming = nil
        }
    }

    private func title(_ r: SlotRow) -> String {
        guard let s = r.summary else { return r.id }
        return s.companyName ?? s.playerName
    }

    private func line(_ s: SaveSummary) -> String {
        "\(s.playerName) \u{00B7} Week \(s.week + 1) \u{00B7} Day \((s.day ?? 0) + 1)"
    }

    private func tone(_ s: SaveSummary) -> MBSparkline.Tone {
        guard let t = s.trend, let first = t.first, let last = t.last else { return .neutral }
        return last >= first ? .gain : .loss
    }

    private func careerCard(_ r: SlotRow) -> some View {
        let isCurrent: Bool = r.id == "current"
        let isOpen: Bool = open == r.id && !isCurrent
        return VStack(alignment: .leading, spacing: 12) {
            header(r, isCurrent: isCurrent, isOpen: isOpen)
            if isOpen { details(r) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .mbCard()
        .matchedGeometryEffect(id: r.id, in: ns)
        .contentShape(Rectangle())
        .onTapGesture { if !isCurrent && renaming != r.id { toggle(r) } }
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }

    private func header(_ r: SlotRow, isCurrent: Bool, isOpen: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if renaming == r.id {
                    renameEditor(r)
                } else {
                    Text(title(r)).mbText(.name, color: MB.ink).lineLimit(1)
                    if let s = r.summary {
                        Text(line(s)).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                if isCurrent {
                    MBStatusPill(text: "Playing", state: .live)
                } else if r.summary == nil {
                    MBStatusPill(text: "Unreadable", state: .bad)
                }
                if let s = r.summary, let c = r.currency {
                    MBMoney(amount: s.netWorth, currency: c, role: .cardFigure, kind: .amount)
                    if let t = s.trend, t.count >= 2, !isOpen {
                        MBSparkline(points: t, tone: tone(s)).frame(width: 64, height: 30)
                    }
                }
            }
        }
    }

    private func details(_ r: SlotRow) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let s = r.summary {
                if let t = s.trend, t.count >= 2 {
                    MBSparkline(points: t, tone: tone(s)).frame(maxWidth: .infinity).frame(height: 60)
                }
                Text("Saved " + s.savedAt.formatted(date: .abbreviated, time: .shortened)).mbText(.caption, color: MB.inkSoft)
            }
            if renaming != r.id {
                Button("Play this career") { askSwitch(r) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .disabled(r.summary == nil)
                HStack(spacing: 12) {
                    Button("Rename") {
                        renameText = r.id
                        renameInvalid = false
                        renaming = r.id
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    MBHoldButton(title: "Hold to delete", doneTitle: "Deleted", tone: .danger, duration: 1.1) {
                        withAnimation(reduceMotion ? MBMotion.fade : MBMotion.exit) {
                            store.deleteSlot(r.id)
                            open = nil
                            reload()
                        }
                    }
                }
            }
        }
        .transition(.opacity)
    }

    private func renameEditor(_ r: SlotRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            MBField(text: $renameText, message: renameInvalid ? "That name is empty or already used." : nil)
            HStack(spacing: 12) {
                Button("Save") {
                    if store.renameSlot(r.id, to: renameText) {
                        renaming = nil
                        open = nil
                        reload()
                    } else {
                        renameInvalid = true
                    }
                }
                .buttonStyle(MBQuietButtonStyle())
                Button("Cancel") { renaming = nil }
                    .buttonStyle(MBQuietButtonStyle(role: .cancel))
            }
        }
    }

    private var newCareer: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("New career").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: 8)
                MBRoundButton(icon: .info, label: "About careers", size: 32) { showInfo = true }
            }
            Text("This career is kept in its own slot and goes on from where you leave it.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button("Start a new career") { ent.run(.saveSlots, "More save slots") { askNewCareer() } }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .disabled(store.engine == nil)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func askNewCareer() {
        guard rows.count < limit else {
            store.tell("", "All \(limit) slots are used. Delete one first.", tone: "warn")
            return
        }
        pending = PendingAction(title: "Start a new career?", message: "This career moves to its own slot and waits there.", button: "Start a new career", alwaysAsk: true) {
            Task {
                if !(await store.parkForNewCareer()) { store.show("This career could not be put aside.", tone: "warn") }
            }
        }
    }

    private func askSwitch(_ r: SlotRow) {
        pending = PendingAction(title: "Continue \(r.id)?", message: "This career moves to its own slot and waits there.", button: "Continue \(r.id)", alwaysAsk: true) {
            Task {
                await store.switchCareer(to: r.id)
                reload()
            }
        }
    }

    private var cloudLine: String {
        backedUp.map { "Last backup " + $0.formatted(date: .abbreviated, time: .shortened) } ?? "No backup yet"
    }

    private var cloud: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Cloud backup").mbText(.cardTitle, color: MB.ink)
                ProMark(feature: .cloudBackup)
            }
            Text(cloudLine).mbText(.caption, color: MB.inkSoft)
            HStack(spacing: 12) {
                Button("Back up now") { ent.run(.cloudBackup, "Cloud backup") { backUp() } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .environment(\.mbButtonLoading, backingUp)
                    .disabled(store.engine == nil || backingUp)
                Button("Restore") { ent.run(.cloudBackup, "Cloud backup") { askRestore() } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func backUp() {
        guard let text = store.backupText() else { return }
        backingUp = true
        if let problem = CloudBackup.back(up: text) {
            store.show(problem + ".", tone: "warn")
        } else {
            backedUp = CloudBackup.lastBackup
            store.show("Backed up.", tone: "good")
        }
        backingUp = false
    }

    private func askRestore() {
        guard let text = CloudBackup.restoreText() else {
            store.show("No backup found.", tone: "warn")
            return
        }
        pending = PendingAction(title: "Restore the backup?", message: "For a new phone: the backup opens only if it is newer than what this phone has.", button: "Restore backup", alwaysAsk: true) {
            Task {
                if let problem = await store.restoreBackup(text: text) { store.show(problem, tone: "warn") } else { store.show("Backup restored.", tone: "good") }
                reload()
            }
        }
    }
}
