import SwiftUI
import Countries
import Observation

struct MBReceiptLine: Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let amount: Double
    var text: String? = nil
}

struct MBReceiptSummary: Equatable, Identifiable, Sendable {
    let key: String
    let icon: MBIcon
    let accent: MBAccent
    let brand: String
    let lines: [MBReceiptLine]
    let total: Double
    let totalCaption: String
    let currencyCode: String
    let dateText: String
    let reference: String
    let targetID: String
    let totalText: String?

    var id: String { reference + dateText }

    init(id: String, app: PhoneApp, brand: String, lines: [MBReceiptLine], total: Double, totalCaption: String = "Paid now", currencyCode: String, dateText: String, reference: String, targetID: String, totalText: String? = nil) {
        self.init(id: id, icon: app.mbIcon, accent: app.mbAccent, brand: brand, lines: lines, total: total, totalCaption: totalCaption, currencyCode: currencyCode,
                  dateText: dateText, reference: reference, targetID: targetID, totalText: totalText)
    }

    init(id: String, icon: MBIcon, accent: MBAccent, brand: String, lines: [MBReceiptLine], total: Double, totalCaption: String = "Paid now", currencyCode: String, dateText: String, reference: String, targetID: String, totalText: String? = nil) {
        self.key = id
        self.icon = icon
        self.accent = accent
        self.brand = brand
        self.lines = lines
        self.total = total
        self.totalCaption = totalCaption
        self.currencyCode = currencyCode
        self.dateText = dateText
        self.reference = reference
        self.targetID = targetID
        self.totalText = totalText
    }
}

@MainActor @Observable
final class MBReceiptCenter {
    static let shared = MBReceiptCenter()

    private(set) var current: MBReceiptSummary?
    private(set) var targets: [String: CGRect] = [:]
    private(set) var exiting = false
    private(set) var flashID: String?
    private(set) var flashToken = 0
    @ObservationIgnored private var queued: MBReceiptSummary?

    func show(_ s: MBReceiptSummary) {
        if current == nil {
            exiting = false
            current = s
        } else {
            queued = s
        }
    }

    func dismiss() {
        guard let current, !exiting else { return }
        exiting = true
        flashID = current.targetID
        flashToken &+= 1
    }

    func finish() {
        current = nil
        exiting = false
        if let next = queued {
            queued = nil
            current = next
        }
    }

    func setTarget(_ id: String, frame: CGRect) {
        if targets[id] != frame { targets[id] = frame }
    }
}

enum MBReceiptMoney {
    @MainActor static func currency(_ code: String, _ store: GameStore) -> Currency? {
        store.engine.map { ExchangeLive.currency(code, $0) }
    }
}

struct MBReceiptHost: View {
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var sealed = false
    private let center = MBReceiptCenter.shared

    var body: some View {
        ZStack {
            if let summary = center.current {
                MB.scrim
                    .ignoresSafeArea()
                    .opacity(shown ? 1 : 0)
                    .contentShape(Rectangle())
                    .onTapGesture { center.dismiss() }
                MBReceipt(summary: summary, sealed: sealed)
                    .opacity(shown ? 1 : 0)
                    .scaleEffect(shown ? 1 : 0.96)
                    .offset(y: shown || reduceMotion || center.exiting ? 0 : 24)
                    .onTapGesture { center.dismiss() }
            }
        }
        .task(id: center.current?.id) { await run() }
        .onChange(of: center.exiting) { _, on in
            guard on else { return }
            Task { await leave() }
        }
    }

    private func run() async {
        guard let summary = center.current else { return }
        shown = false
        sealed = false
        withAnimation(reduceMotion ? MBMotion.fade : MBMotion.enter) { shown = true }
        await MBMotion.sleep(0.45)
        guard center.current?.id == summary.id, !center.exiting else { return }
        withAnimation(reduceMotion ? MBMotion.fade : MBMotion.reward) { sealed = true }
        MBHaptics.play(.sealThud)
        MBSound.play(.till)
        await MBMotion.sleep(UIAccessibility.isVoiceOverRunning ? 7.0 : 3.5)
        guard center.current?.id == summary.id else { return }
        center.dismiss()
    }

    private func leave() async {
        withAnimation(MBMotion.fade) { shown = false }
        await MBMotion.sleep(0.25)
        center.finish()
        sealed = false
    }
}

struct MBReceipt: View {
    let summary: MBReceiptSummary
    var sealed = true
    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    private var currency: Currency? { MBReceiptMoney.currency(summary.currencyCode, store) }

    private var spokenTotal: String {
        if let totalText = summary.totalText { return totalText }
        guard let currency else { return "" }
        return MBMoneyFormat.parts(summary.total, currency: currency, signed: false, short: false).spoken
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: MB.Space.m) {
                MBIconTile(icon: summary.icon, accent: summary.accent, size: 44)
                Text(summary.brand).mbText(.name).lineLimit(1)
                Spacer(minLength: 0)
            }
            MBSeal(text: "Paid", feel: nil, cue: nil)
                .modifier(ReceiptSealLand(on: sealed, reduceMotion: reduceMotion))
                .mbSealShimmer()
                .padding(.top, MB.Space.m)
            VStack(spacing: MB.Space.s) {
                ForEach(summary.lines) { line in
                    HStack(alignment: .firstTextBaseline) {
                        Text(line.name).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                        Spacer(minLength: MB.Space.s)
                        if let text = line.text {
                            Text(text).mbText(.smallFigure)
                        } else if let currency {
                            MBMoney(amount: line.amount, currency: currency, role: .smallFigure, kind: .cost)
                        }
                    }
                }
            }
            .padding(.top, MB.Space.m)
            MBHairline().padding(.vertical, MB.Space.m)
            VStack(spacing: MB.Space.xs) {
                Text(summary.totalCaption).mbText(.caption)
                if let totalText = summary.totalText {
                    Text(totalText).mbText(.bigFigure)
                } else if let currency {
                    MBMoney(amount: summary.total, currency: currency, role: .bigFigure, kind: .cost)
                }
            }
            Text(summary.dateText + " · Ref " + summary.reference)
                .mbText(.micro, color: MB.inkFaint)
                .padding(.top, MB.Space.m)
        }
        .padding(MB.Space.l)
        .frame(width: 300)
        .mbGlassCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Paid \(spokenTotal) to \(summary.brand)")
        .accessibilityIdentifier("receipt")
        .onAppear {
            AccessibilityNotification.Announcement("Paid \(spokenTotal) to \(summary.brand)").post()
        }
    }
}

private struct ReceiptSealLand: ViewModifier {
    let on: Bool
    let reduceMotion: Bool
    @State private var specks = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(on || reduceMotion ? 1 : 1.3)
            .opacity(on ? 1 : 0)
            .overlay {
                if !reduceMotion {
                    ZStack {
                        ForEach(0..<8, id: \.self) { i in
                            let a = Double(i) * .pi / 4
                            Circle()
                                .fill(MB.brassHi)
                                .frame(width: 3, height: 3)
                                .offset(x: specks ? 24 * cos(a) : 0, y: specks ? 24 * sin(a) : 0)
                                .opacity(specks ? 0 : 1)
                        }
                    }
                    .opacity(on ? 1 : 0)
                    .allowsHitTesting(false)
                }
            }
            .onChange(of: on) { _, now in
                guard now else {
                    specks = false
                    return
                }
                guard !reduceMotion else { return }
                withAnimation(MBMotion.timed(.easeOut, 0.4).speed(MBMotion.speed)) { specks = true }
            }
    }
}

private struct ReceiptTarget: ViewModifier {
    let id: String
    @State private var flash: Color?
    private let center = MBReceiptCenter.shared

    func body(content: Content) -> some View {
        content
            .accessibilityIdentifier(id)
            .mbEdgeFlash(flash, radius: MB.Radius.control)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { MBReceiptCenter.shared.setTarget(id, frame: $0) }
            .onChange(of: center.flashToken) { _, _ in
                guard center.flashID == id else { return }
                flash = MB.brass
                Task { @MainActor in
                    await MBMotion.sleep(0.5)
                    flash = nil
                }
            }
    }
}

extension View {
    func mbReceiptTarget(_ id: String) -> some View { modifier(ReceiptTarget(id: id)) }
}
