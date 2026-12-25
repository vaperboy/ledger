import SwiftUI
import GameCore
import Countries
import Simulation

struct TakingPage: View {
    var key: CityKey
    var takingID: String
    @Environment(GameStore.self) private var store
    @State private var next: RoadPage?
    @State private var shown: String?
    @State private var working = false
    @State private var message: String?
    @State private var pending: PendingAction?

    private var taking: RoadTakingRead? { RoadStore.shared.state(key)?.takings.first { $0.id == takingID } }

    var body: some View {
        MBTaskPage(title: "From the city", subtitle: taking?.address ?? "") {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let taking {
                    strip(taking)
                    Text("\(taking.address) is needed for \(kind(taking))").mbText(.momentTitle).fixedSize(horizontal: false, vertical: true)
                    offer(taking)
                    foot(taking)
                } else {
                    MBSkeletonCard(kind: .hero)
                }
                if let message { BuildNote(text: message, color: MB.loss) }
            }
        }
        .mbConfirm($pending)
        .task { await RoadStore.shared.load(key, store: store) }
        .navigationDestination(item: $next) { (p: RoadPage) in RoadPageView(page: p, key: key) }
    }

    private func kind(_ t: RoadTakingRead) -> String {
        RoadStore.shared.state(key)?.projects.first { $0.street == t.street }?.kind == "new" ? "a new road" : "a wider road"
    }

    @ViewBuilder private func strip(_ t: RoadTakingRead) -> some View {
        if let scene = CitySceneKeep.scene(key) {
            let place: String = shown ?? t.placeID
            CityMapSurface(scene: scene, selection: place, aim: CityMapAim(placeID: place, serial: shown == nil ? 1 : 2)) { (_: String?) in }
                .frame(height: 180)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                .allowsHitTesting(false)
                .accessibilityLabel("Map of the place")
        }
    }

    private func offer(_ t: RoadTakingRead) -> some View {
        RoadCard {
            if t.tenure == "own" {
                RoadRow(title: "Market value", detail: "Recent sales nearby", value: store.roadMoney(key, t.value), icon: .tag)
                RoadRow(title: Figures.percent(t.value > 0 ? Double(t.bonus) / Double(t.value) : 0, decimals: 0) + " on top", value: store.roadMoney(key, t.bonus), icon: .plus)
            } else {
                RoadRow(title: "Your deposit", detail: "You rent this place", value: store.roadMoney(key, t.value), icon: .lock)
            }
            RoadRow(title: "Moving costs", value: store.roadMoney(key, t.moving), icon: .truck)
            if let free = t.free, t.open {
                Button { shown = free.placeID } label: {
                    RoadRow(title: "First pick of a free plot", detail: "\(free.address), \(free.landM2) m\u{00B2}, held for 4 real days after you are paid", value: "See", tint: MB.brass, icon: .home, detailMark: .real)
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("road-free-plot")
            }
            VStack(alignment: .leading, spacing: 0) {
                if t.status == "offered" || t.status == "accepted" {
                    RealTimeLabel(headline(t))
                } else {
                    BuildNote(text: headline(t))
                }
                Text(store.roadMoney(key, t.paid ?? (t.status == "moved" ? 0 : t.total))).mbFace(42, 300, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func headline(_ t: RoadTakingRead) -> String {
        switch t.status {
        case "offered", "accepted": return "Paid to you in " + RoadText.wait(until: t.deadline) + ", " + RealTimeWords.when(Date(timeIntervalSince1970: t.deadline))
        case "sued": return "The offer, while the court decides"
        case "moved": return "The road moved, nothing is paid"
        default: return "Paid to you"
        }
    }

    @ViewBuilder private func foot(_ t: RoadTakingRead) -> some View {
        switch t.status {
        case "offered":
            HStack(spacing: MB.Space.s) {
            Button("Accept and sell") {
                pending = PendingAction.online(title: "Sell \(t.address) to the city?", effect: "you get \(store.roadMoney(key, t.total)) when the notice ends. You cannot sue after this.",
                                               button: "Accept and sell", tone: .info, icon: "flag") { accept(t) }
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(working)
            .accessibilityIdentifier("road-accept")
            Button("Sue") { next = .suit(t.id) }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("road-sue")
            }
        case "accepted":
            BuildNote(text: "You agreed to sell.")
        case "sued":
            RealTimeLabel("Your case is in court. The answer comes in " + RoadText.wait(until: t.suitEnds ?? 0) + (t.suitEnds.map { ", " + RealTimeWords.when(Date(timeIntervalSince1970: $0)) } ?? "") + ".")
        case "moved":
            BuildNote(text: "You won. You keep the place.")
        case "more":
            BuildNote(text: "You won more money.")
        default:
            BuildNote(text: "The city has the place.")
        }
    }

    private func accept(_ t: RoadTakingRead) {
        working = true
        Task {
            do {
                guard let service = ServerWorldStore.shared.service else { throw OnlineError.offline }
                try await service.roadAccept(t.id)
                message = nil
                await RoadStore.shared.load(key, store: store)
            } catch {
                message = RoadStore.refusal(error)
            }
            working = false
        }
    }
}

struct SuitPage: View {
    var key: CityKey
    var takingID: String
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var firm: RoadFirmRead?
    @State private var working = false
    @State private var message: String?
    @State private var pending: PendingAction?

    private var taking: RoadTakingRead? { RoadStore.shared.state(key)?.takings.first { $0.id == takingID } }

    var body: some View {
        MBTaskPage(title: "Lawsuit", subtitle: taking?.address ?? "") {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let t = taking {
                    let more: Int = firm == nil ? t.more : t.firmMore
                    let moved: Int = firm == nil ? t.moved : t.firmMoved
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        BuildNote(text: "Chance you get something")
                        Text(RoadText.chance(more: more, moved: moved)).mbFace(42, 300, MB.gain, .figure)
                    }
                    .accessibilityElement(children: .combine)
                    facts(t)
                    outcomes(t, more: more, moved: moved)
                    sueButton(t)
                } else {
                    MBSkeletonCard(kind: .hero)
                }
                if let message { BuildNote(text: message, color: MB.loss) }
            }
        }
        .mbConfirm($pending)
        .task { await RoadStore.shared.load(key, store: store) }
    }

    private func facts(_ t: RoadTakingRead) -> some View {
        let extra: Int = max(0, t.firmMore + t.firmMoved - t.more - t.moved)
        return RoadCard(title: "What the court looks at") {
            fact("A busy shop", t.facts.busy, t.points.busy, t.facts.footfall.map { "\($0) people pass by a day" } ?? "")
            fact("Jobs on the plot", t.facts.jobs, t.points.jobs)
            fact(t.facts.landmark ? "A landmark" : "Not a landmark", t.facts.landmark, t.points.landmark)
            ForEach(t.firms) { (f: RoadFirmRead) in
                Button {
                    MBHaptics.play(.tick)
                    firm = firm == f ? nil : f
                } label: {
                    RoadRow(title: "\(f.name) takes your case", detail: "A player's law firm, fee \(store.roadMoney(key, t.firmFee)), +\(extra)",
                            value: firm == f ? "On" : "Add", tint: firm == f ? MB.gain : MB.inkSoft, icon: .group)
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("road-firm")
            }
        }
    }

    private func fact(_ title: String, _ holds: Bool, _ points: Int, _ detail: String = "") -> some View {
        RoadRow(title: title, detail: detail, value: holds ? "+\(points)" : "0", tint: holds ? MB.gain : MB.inkSoft, icon: holds ? .check : .lock)
    }

    private func outcomes(_ t: RoadTakingRead, more: Int, moved: Int) -> some View {
        let bonus: Int = t.value > 0 && t.bonus > 0 ? (t.bonus * 100 + t.value / 2) / t.value : 15
        return RoadCard(title: "One of three") {
            outcome(more, "More money", t.tenure == "own" ? "Market value plus " + Figures.percentPoints(Double(bonus * 2), decimals: 0) : "Your deposit plus " + Figures.percentPoints(Double(bonus), decimals: 0), MB.gain)
            outcome(moved, "The road is moved", "You keep the plot", MB.gain)
            outcome(RoadText.lose(more: more, moved: moved), "You lose", "The plot goes, you still get the first offer", MB.loss)
        }
    }

    private func outcome(_ share: Int, _ title: String, _ detail: String, _ tint: Color) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: MB.Space.m) {
                Text(Figures.percentPoints(Double(share), decimals: 0)).mbText(.rowFigure, color: tint).frame(minWidth: MB.Space.touch, alignment: .leading)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.bodyStrong)
                    Text(detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, MB.Space.xs)
            .frame(minHeight: MB.Space.touch)
            MBHairline()
        }
        .accessibilityElement(children: .combine)
    }

    private func sueButton(_ t: RoadTakingRead) -> some View {
        let fee: Int = t.courtFee + (firm == nil ? 0 : t.firmFee)
        let short: Bool = (store.engine?.state.cash ?? 0) < Double(fee)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Button("Sue, court fee \(store.roadMoney(key, t.courtFee))") {
                pending = PendingAction.online(title: "Take the city to court?", effect: "you pay \(store.roadMoney(key, fee)) now. The answer comes in about 2 real days.",
                                               button: "Sue", tone: .info, icon: "flag") { sue(t) }
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(working || short || t.status != "offered")
            .accessibilityIdentifier("road-sue-confirm")
            if short { BuildNote(text: "Not enough money.", color: MB.loss) }
        }
    }

    private func sue(_ t: RoadTakingRead) {
        working = true
        Task {
            do {
                guard let service = ServerWorldStore.shared.service else { throw OnlineError.offline }
                try await service.roadSue(t.id, firm: firm)
                await RoadStore.shared.load(key, store: store)
                dismiss()
            } catch {
                message = RoadStore.refusal(error)
            }
            working = false
        }
    }
}
