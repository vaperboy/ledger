import SwiftUI
import GameCore
import Countries
import Simulation

struct PitchScreen: ScreenSummary {
    var page: PitchPage?
    var currency: Currency

    static func make(_ e: GameEngine, _ id: Int) -> PitchScreen {
        PitchScreen(page: e.pitchPage(id), currency: e.homeCurrency)
    }
}

enum PitchWords {
    static func weeks(_ n: Int) -> String { n == 1 ? "1 week left" : "\(n) weeks left" }

    static func raised(_ raised: Double, _ goal: Double, _ c: Currency) -> String {
        "\(c.short(raised)) raised of \(c.short(goal))"
    }
}

struct PitchPageView: View {
    @Environment(GameStore.self) var store
    var pitchID: Int
    @State private var backing = false
    @State private var withdrawing = false

    var body: some View {
        Group {
            if let s = store.summary("pitch.\(pitchID)", { PitchScreen.make($0, pitchID) }), let page = s.page {
                MBScroll {
                    hero(page, s.currency)
                    actions(page)
                    about(page, s.currency)
                    backers(page, s.currency)
                }
                .mbScreen(title: page.name, subtitle: "Pitch", accent: PhoneApp.market.mbAccent)
                .mbSheet(isPresented: $backing, title: "Back this pitch") {
                    PitchBackSheet(page: page, currency: s.currency) { backing = false }
                }
                .mbSheet(isPresented: $withdrawing, title: "Withdraw the pitch") {
                    withdrawSheet(page, s.currency)
                }
            } else {
                MBEmptyState(drawing: .home, title: "This pitch is gone")
                    .mbScreen(title: "Pitch", accent: PhoneApp.market.mbAccent)
            }
        }
    }

    private func hero(_ p: PitchPage, _ c: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(heading(p)).mbText(.caption, color: MB.inkSoft)
            Text(c.short(p.raised)).mbText(.heroFigure, color: MB.inkBright)
            Text("raised of \(c.short(p.goal))").mbText(.caption, color: MB.inkSoft)
            MBProgressBar(fraction: p.progress, height: 8)
                .padding(.vertical, MB.Space.xs)
            Text(footnote(p, c)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pitch-hero")
    }

    private func heading(_ p: PitchPage) -> String {
        switch p.phase {
        case .open: return PitchWords.weeks(p.weeksLeft)
        case .converted: return "It became a company"
        case .refunded: return "Ended. Everyone was refunded"
        }
    }

    private func footnote(_ p: PitchPage, _ c: Currency) -> String {
        switch p.phase {
        case .open:
            if p.canConvert { return "It has reached the line. You can turn it into a company now, or wait until the goal is full." }
            return "At \(c.short(p.convertLineMoney)) the founder can turn it into a company. The money is held until then. If the goal is missed, every backer gets their money back."
        case .converted: return "Backers hold shares of the new venture."
        case .refunded: return "The goal was not reached in time."
        }
    }

    @ViewBuilder private func actions(_ p: PitchPage) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if p.canConvert {
                Button("Turn it into a company") { convert(p) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("pitch-convert")
            }
            HStack(spacing: MB.Space.s) {
                if p.youCanBack {
                    Button("Back this pitch") { backing = true }
                        .buttonStyle(p.canConvert ? MBSecondaryButtonStyle(size: .small) : MBPrimaryButtonStyle(size: .small))
                        .accessibilityIdentifier("pitch-back")
                }
                if p.youAreFounder && p.phase == .open {
                    Button("Withdraw") { withdrawing = true }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("pitch-withdraw")
                }
                if p.phase == .converted, let company = p.companyID, p.youAreFounder {
                    Button("Open the company") { store.openCompany(company) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .small))
                        .accessibilityIdentifier("pitch-open-company")
                }
            }
        }
    }

    private func about(_ p: PitchPage, _ c: Currency) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("The pitch").mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.xs)
            MBRowStack {
                MBRow(title: "Founder") { Text(p.founderName).mbText(.rowFigure, color: MB.ink) }
                if !p.tradeName.isEmpty { MBRow(title: "Business") { Text(p.tradeName).mbText(.rowFigure, color: MB.ink) } }
                if !p.cityName.isEmpty { MBRow(title: "City") { Text(p.cityName).mbText(.rowFigure, color: MB.ink) } }
                MBRow(title: "How it is pitched", subtitle: p.styleLooks) { Text(p.styleName).mbText(.rowFigure, color: MB.ink) }
                MBRow(title: "Samples") { Text(c.short(p.samplesPaid)).mbText(.rowFigure, color: MB.ink) }
                MBRow(title: "Marketing") { Text(c.short(p.marketingPaid)).mbText(.rowFigure, color: MB.ink) }
                if p.mineBacked > 0 { MBRow(title: "You backed") { Text(c.short(p.mineBacked)).mbText(.rowFigure, color: MB.ink) } }
            }
        }
        .padding(MB.Space.m)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pitch-about")
    }

    private func backers(_ p: PitchPage, _ c: Currency) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Backers").mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.xs)
            if p.backers.isEmpty {
                Text("Nobody has backed it yet.").mbText(.caption, color: MB.inkSoft)
            } else {
                MBRowStack {
                    ForEach(p.backers) { (b: PitchBackerLine) in
                        MBRow(title: b.name, subtitle: "\(NumberStyle.home.percentPoints(b.percent, decimals: 0)) of the money") {
                            Text(c.short(b.amount)).mbText(.rowFigure, color: MB.ink)
                        }
                    }
                }
            }
        }
        .padding(MB.Space.m)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pitch-backers")
    }

    private func withdrawSheet(_ p: PitchPage, _ c: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Every backer gets their money back. You lose the \(c.short(p.samplesPaid + p.marketingPaid)) spent on samples and marketing.")
                .mbText(.body, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button("Withdraw the pitch") { withdraw(p) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("pitch-withdraw-confirm")
        }
    }

    private func convert(_ p: PitchPage) {
        guard let result = store.act({ $0.convertPitch(pitchID: p.id) }) else { return }
        MBHaptics.play(result.isDone ? .outcomeGood : .refuse)
        store.show(result.words, tone: result.isDone ? "good" : "warn")
    }

    private func withdraw(_ p: PitchPage) {
        guard let result = store.act({ $0.withdrawPitch(pitchID: p.id) }) else { return }
        MBHaptics.play(result.isDone ? .outcomeGood : .refuse)
        store.show(result.words, tone: result.isDone ? "good" : "warn")
        if result.isDone { withdrawing = false }
    }
}
