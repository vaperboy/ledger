import SwiftUI
import UIKit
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

struct AdminGiftsSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?
    @State private var gold = ""
    @State private var items: [String] = []
    @State private var adding: String?
    @State private var boxes: [String: Int] = [:]
    @State private var uses = 1
    @State private var expires = false
    @State private var expiry: Date = Date().addingTimeInterval(14 * 86_400)
    @State private var note = ""
    @State private var madeCode: String?
    @State private var copied = false

    @Environment(\.mbAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            if let madeCode { made(madeCode) }
            form
            list
        }
        .onChange(of: adding) { _, id in
            if let id, !items.contains(id) { items.append(id) }
            if id != nil { adding = nil }
        }
    }

    private func made(_ code: String) -> some View {
        AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("New gift code").mbText(.overline, color: MB.gain)
                Text(code).mbText(.cardFigure).foregroundStyle(MB.ink)
                    .textSelection(.enabled).lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityIdentifier("admin-gift-code")
                Text("Shown only now. The server keeps only a salted hash, so it cannot be shown again.").mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: MB.Space.s) {
                    Button(copied ? "Copied" : "Copy") { UIPasteboard.general.string = code; copied = true; MBHaptics.play(.outcomeGood) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("admin-gift-copy")
                    Button("Done") { MBHaptics.play(.tick); madeCode = nil; copied = false }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                }
            }
        }
    }

    private var form: some View {
        let g: Int = AdminKit.number(gold) ?? 0
        let ready: Bool = g <= 1_000_000 && (g > 0 || !items.isEmpty || !boxes.isEmpty)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            AdminHeading(title: "New gift code", note: "Players type it under Redeem gift code in the Store. Each account can use a code once.")
            AdminCard {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    AdminField(title: "Gold (optional)", text: $gold, number: true, id: "admin-gift-gold")
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        Text("Items").mbText(.caption, color: MB.inkFaint)
                        ForEach(items, id: \.self) { (i: String) in
                            HStack {
                                AdminRow(title: AdminKit.itemName(i), detail: GoldCosmetics.cosmetic(i)?.kindLabel ?? "")
                                Button { MBHaptics.play(.tick); items.removeAll { (x: String) -> Bool in x == i } } label: {
                                    MBSymbolView("xmark.circle.fill").mbText(.cardTitle, color: MB.inkFaint).frame(width: MB.Space.touch, height: MB.Space.touch)
                                }
                                .buttonStyle(MBPressStyle())
                                .accessibilityLabel("Remove " + AdminKit.itemName(i))
                            }
                        }
                        AdminItemPicker(chosen: $adding)
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        Text("Boxes").mbText(.caption, color: MB.inkFaint)
                        AdminBoxPicker(boxes: $boxes)
                    }
                    HStack(spacing: MB.Space.s) {
                        Text(uses == 1 ? "One account" : "\(uses.formatted()) accounts").mbText(.body, color: MB.ink)
                        Spacer(minLength: MB.Space.s)
                        MBStepper(value: Binding<Double>(get: { Double(uses) }, set: { (v: Double) in uses = Int(v) }), range: 1...1_000_000,
                                  step: uses >= 100 ? 100 : (uses >= 10 ? 10 : 1), label: "Accounts")
                    }
                    .accessibilityIdentifier("admin-gift-uses")
                    HStack {
                        Text("Ends on a day").mbText(.body, color: MB.ink)
                        Spacer(minLength: MB.Space.s)
                        MBSwitch(isOn: $expires, label: "Ends on a day")
                    }
                    if expires {
                        DatePicker("Last day", selection: $expiry, in: Date()..., displayedComponents: .date)
                            .foregroundStyle(MB.ink)
                            .tint(MB.brass)
                    }
                    AdminField(title: "Note, for this list only", text: $note, id: "admin-gift-note")
                    Button("Make gift code") {
                        MBHaptics.play(.tick)
                        let draft = AdminGiftDraft(gold: g, items: items, boxes: boxes, uses: uses, expiry: expires ? Self.day(expiry) : nil,
                                                   note: String(note.trimmingCharacters(in: .whitespaces).prefix(80)))
                        pending = PendingAction.online(title: "Make this gift code?", effect: "a code is made for " + AdminKit.contents(gold: g, items: items, boxes: boxes)
                                                       + (uses == 1 ? ", for one account." : ", for up to \(uses.formatted()) accounts.") + " It is logged; the code itself is shown once.",
                                                       button: "Make code", tone: .info, icon: "gift") {
                            Task {
                                if let code = await model.createGift(draft) {
                                    madeCode = code
                                    gold = ""; items = []; boxes = [:]; uses = 1; expires = false; note = ""
                                }
                            }
                        }
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .disabled(!ready || model.busy)
                    .accessibilityIdentifier("admin-gift-make")
                }
            }
        }
    }

    static func day(_ d: Date) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone.current
        let c: DateComponents = cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    private var list: some View {
        let gifts: [AdminGift] = model.console?.gifts ?? []
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            AdminHeading(title: "Gift codes", note: "Newest first. Codes made here show their last four characters; the full code is never stored.")
            if gifts.isEmpty {
                AdminCard { Text("No gift codes yet.").mbText(.body, color: MB.inkSoft) }
            } else {
                AdminCard {
                    VStack(spacing: 0) {
                        ForEach(Array(gifts.enumerated()), id: \.element.id) { (i: Int, g: AdminGift) in
                            if i > 0 { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
                            giftRow(g)
                        }
                    }
                }
            }
        }
    }

    private func giftRow(_ g: AdminGift) -> some View {
        let title: String = (g.note.isEmpty ? "Gift code" : g.note) + (g.hint.map { (h: String) -> String in " \u{00B7} \u{2026}" + h } ?? "")
        var status: String = "Used \(g.redeemed.formatted()) of \(g.uses.formatted())"
        if g.expired { status += " \u{00B7} ended" } else if let end = g.expiresAt {
            status += " \u{00B7} until " + Date(timeIntervalSince1970: end).addingTimeInterval(-1).formatted(date: .abbreviated, time: .omitted)
        }
        return AdminRow(title: title, detail: AdminKit.contents(gold: g.gold, items: g.items, boxes: g.boxes) + "\n" + status,
                        value: g.redeemed >= g.uses || g.expired ? "Done" : "", valueTint: MB.inkFaint)
            .accessibilityElement(children: .combine)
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
            if let player { form(player) }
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
