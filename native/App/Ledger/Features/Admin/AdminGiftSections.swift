import SwiftUI
import UIKit
import Simulation

enum AdminGiftWords {
    static let newCodeNote = "Each account can use a code once."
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
            AdminHeading(title: "New gift code", note: AdminGiftWords.newCodeNote)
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
