import SwiftUI
import Simulation
import Countries

enum BrandPayResult: Equatable {
    case paid(MBReceiptSummary)
    case refused(String)
}

enum BrandMoney {
    static func dateText(week: Int, day: Int) -> String { GameCalendar.dateString(week: week, dayOffset: day) }

    static func currency(_ code: String, in e: GameEngine) -> Currency {
        for c in e.state.companies {
            let cur = e.currency(for: c)
            if cur.country.currencyCode == code { return cur }
        }
        return e.homeCurrency
    }
}

struct BrandPayer: Equatable, Identifiable {
    let id: Int
    let name: String
    let cash: Double
    let after: Double
    let currencyCode: String
    let shortBy: Double
    let note: String
}

struct BrandPayBar: View {
    let total: Double
    let currencyCode: String
    let caption: String
    let holdTitle: String
    let blockedReason: String?
    let askBelow: Double
    let identifier: String
    var doneTitle: String = "Paid"
    let pay: @MainActor () async -> BrandPayResult

    @Environment(GameStore.self) private var store
    @State private var busy = false
    @State private var reset = 0

    var body: some View {
        VStack(spacing: MB.Space.s) {
            HStack {
                Text(caption).mbText(.caption)
                Spacer(minLength: MB.Space.s)
                if let e = store.engine {
                    MBMoney(amount: total, currency: BrandMoney.currency(currencyCode, in: e), role: .cardFigure, kind: .cost)
                }
            }
            MBHoldButton(title: holdTitle, doneTitle: doneTitle, tone: .gold, duration: total < askBelow ? 0.8 : 1.1,
                         identifier: identifier, action: run)
                .id(reset)
                .disabled(blockedReason != nil || busy)
                .overlay {
                    if let blockedReason {
                        Color.clear.contentShape(Rectangle())
                            .onTapGesture {
                                MBHaptics.play(.refuse)
                                store.show(blockedReason, tone: "warn")
                            }
                    }
                }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.m)
        .background(LinearGradient(colors: [MB.ground.opacity(0), MB.ground], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private func run() {
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            let r = await pay()
            busy = false
            switch r {
            case .paid(let s):
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { MBReceiptCenter.shared.show(s) }
            case .refused(let why):
                store.show(why, tone: "bad")
                withAnimation(MBMotion.exit) { reset += 1 }
            }
        }
    }
}

struct BrandPayerChips: View {
    let choices: [BrandPayer]
    let selected: Int
    var accent: Color = MB.brassHi
    var fresh: Set<Int> = []
    let onPick: (Int) -> Void

    @Environment(GameStore.self) private var store
    @Namespace private var wash

    var body: some View {
        if choices.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: MB.Space.s) {
                    ForEach(choices) { chip($0) }
                }
                .padding(.horizontal, MB.Space.page)
            }
            .accessibilityIdentifier("brand-payers")
        } else if let one = choices.first {
            MBRow(title: "Paid by " + one.name) {
                figure(one.cash)
            }
        }
    }

    private func figure(_ v: Double) -> some View {
        Group {
            if let e = store.engine, let c = choices.first {
                MBRollingFigure(value: v, currency: BrandMoney.currency(c.currencyCode, in: e), role: .smallFigure, kind: .amount, feedback: false)
            }
        }
    }

    private func chip(_ c: BrandPayer) -> some View {
        let on = c.id == selected
        let short = c.shortBy > 0
        return Button {
            if short {
                MBHaptics.play(.refuse)
                if let e = store.engine {
                    store.show(c.name + " needs " + BrandMoney.currency(c.currencyCode, in: e).tidyShort(c.shortBy) + " more", tone: "warn")
                }
            } else if !on {
                MBHaptics.play(.select)
                MBSound.play(.select)
                withAnimation(MBMotion.pill) { onPick(c.id) }
            }
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(c.name).mbText(.name).lineLimit(1)
                Text("Cash").mbText(.micro, color: MB.inkSoft)
                figure(c.cash)
                if on {
                    Text("After").mbText(.micro, color: MB.inkSoft)
                    figure(c.after)
                }
                if short, let e = store.engine {
                    Text("Needs " + BrandMoney.currency(c.currencyCode, in: e).tidyShort(c.shortBy)).mbText(.caption, color: MB.caution)
                }
            }
            .frame(width: 168 - 2 * MB.Space.m, alignment: .leading)
            .padding(MB.Space.m)
            .mbCard(radius: MB.Radius.well, lift: .flat)
            .overlay(alignment: .topTrailing) {
                if fresh.contains(c.id) { MBNewDot().padding(MB.Space.s) }
            }
            .background {
                if on {
                    RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous)
                        .fill(LinearGradient(colors: [accent.opacity(0.20), accent.opacity(0.07)], startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).strokeBorder(accent.opacity(0.34), lineWidth: 1))
                        .matchedGeometryEffect(id: "payer", in: wash)
                }
            }
            .opacity(short ? 0.4 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("brand-payer-\(c.id)")
    }
}
