import SwiftUI
import Simulation

struct AdminBoxPicker: View {
    @Binding var boxes: [String: Int]
    var single = false

    private var kinds: [BoxKind] { BoxKind.allCases.filter { (k: BoxKind) -> Bool in k != .free } }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ForEach(boxes.keys.sorted(), id: \.self) { (k: String) in
                HStack(spacing: MB.Space.s) {
                    Text("\(boxes[k] ?? 1) \u{00D7} " + AdminKit.boxName(k)).mbText(.body, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    MBStepper(value: Binding<Double>(get: { Double(boxes[k] ?? 1) }, set: { (v: Double) in boxes[k] = Int(v) }), range: 1...100, label: AdminKit.boxName(k))
                }
                .contextMenu { Button("Remove", role: .destructive) { boxes[k] = nil } }
            }
            if !boxes.isEmpty {
                Button("Remove boxes") { MBHaptics.play(.tick); boxes = [:] }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
            }
            if !single || boxes.isEmpty {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Add a box").mbText(.caption, color: MB.inkFaint)
                    ForEach(kinds) { (k: BoxKind) in
                        Button(k.title) { MBHaptics.play(.tick); boxes[k.rawValue] = boxes[k.rawValue] ?? 1 }
                            .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    }
                }
                .accessibilityIdentifier("admin-add-box")
            }
        }
    }
}

struct AdminGrantSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?
    @State private var query = ""
    @State private var found: [AdminPlayer] = []
    @State private var searched = false
    @State private var player: AdminPlayer?
    @State private var gold = ""
    @State private var item: String?
    @State private var boxes: [String: Int] = [:]
    @State private var reason = ""

    @State private var reward: TesterRewardModel?
    @Environment(OnlineSession.self) private var online

    @Environment(\.mbAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                AdminHeading(title: "Player", note: "Search by player code (ABC-DEFG), username or name.")
                if let player {
                    AdminCard {
                        HStack {
                            AdminRow(title: player.name, detail: player.code + (player.username.map { (u: String) -> String in " \u{00B7} @" + u } ?? ""))
                            Button("Change") { MBHaptics.play(.tick); self.player = nil }
                                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        }
                    }
                } else {
                    HStack(spacing: MB.Space.s) {
                        AdminField(title: "Player code or name", text: $query, id: "admin-grant-search")
                            .onSubmit { search() }
                        Button("Find") { search() }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                            .disabled(query.trimmingCharacters(in: .whitespaces).count < 2)
                            .accessibilityIdentifier("admin-grant-find")
                    }
                    if searched && found.isEmpty { Text("No player found.").mbText(.caption, color: MB.inkSoft) }
                    if !found.isEmpty {
                        AdminCard {
                            VStack(spacing: 0) {
                                ForEach(Array(found.enumerated()), id: \.element.id) { (i: Int, p: AdminPlayer) in
                                    if i > 0 { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
                                    Button { MBHaptics.play(.tick); player = p } label: {
                                        AdminRow(title: p.name, detail: p.code + (p.username.map { (u: String) -> String in " \u{00B7} @" + u } ?? ""), value: "\u{203A}")
                                    }
                                    .buttonStyle(MBRowButtonStyle())
                                    .accessibilityIdentifier("admin-grant-player-" + p.code)
                                }
                            }
                        }
                    }
                }
            }
            if let reward { TesterRewardRow(model: reward, pending: $pending) }
            if let player { form(player) }
        }
        .onChange(of: player) { _, now in
            reward = now.map { (p: AdminPlayer) -> TesterRewardModel in TesterRewardModel(service: online.service, playerID: p.id, playerName: p.name) }
        }
    }

    private func search() {
        let q: String = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { return }
        Task {
            found = await model.findPlayers(q)
            searched = true
        }
    }

    private func form(_ p: AdminPlayer) -> some View {
        let g: Int = AdminKit.number(gold) ?? 0
        let box: String? = boxes.keys.sorted().first
        let count: Int = box.flatMap { (k: String) -> Int? in boxes[k] } ?? 0
        let why: String = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let ready: Bool = g <= 1_000_000 && (g > 0 || item != nil || box != nil) && why.count >= 3
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            AdminHeading(title: "What to send", note: "It lands in the player's Store at their next refresh.")
            AdminCard {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    AdminField(title: "Gold (optional)", text: $gold, number: true, id: "admin-grant-gold")
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        Text("Item").mbText(.caption, color: MB.inkFaint)
                        AdminItemPicker(chosen: $item)
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        Text("Boxes").mbText(.caption, color: MB.inkFaint)
                        AdminBoxPicker(boxes: $boxes, single: true)
                    }
                    AdminField(title: "Reason, for the log (needed)", text: $reason, id: "admin-grant-reason")
                    Button("Send to " + p.name) {
                        MBHaptics.play(.tick)
                        let it: String? = item
                        let what: String = AdminKit.contents(gold: g, items: it.map { (x: String) -> [String] in [x] } ?? [], boxes: box.map { (k: String) -> [String: Int] in [k: count] } ?? [:])
                        pending = PendingAction.online(title: "Send this to " + p.name + "?", effect: p.name + " receives " + what + ". The grant and your reason are logged.",
                                                       button: "Send", tone: .warning, icon: "paperplane") {
                            Task {
                                if await model.grant(p, gold: g, item: it, box: box, boxes: count, reason: why) {
                                    gold = ""; item = nil; boxes = [:]; reason = ""
                                }
                            }
                        }
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .disabled(!ready || model.busy)
                    .accessibilityIdentifier("admin-grant-send")
                }
            }
        }
    }
}
