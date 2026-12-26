import SwiftUI
import GameCore
import Employees
import Businesses

struct HireFace: Identifiable {
    var id: Int
    var name: String
    var face: String?
    var line: String
    var figures: [PeopleFigure]

    var first: String { HireWords.first(name) }
}

enum HireDeskWords {
    static func place(_ at: Int, of count: Int) -> String { "\(at + 1) of \(count)" }

    static func offer(_ first: String) -> String { "Offer \(first) the job" }

    static func index(_ picked: Int?, in ids: [Int]) -> Int { picked.flatMap { ids.firstIndex(of: $0) } ?? 0 }

    static func next(_ at: Int, by: Int, count: Int) -> Int { count > 0 ? (at + by + count) % count : 0 }
}

struct HireSearchPage<Rows: View>: View {
    var headline: String
    var line: String
    var button: String? = nil
    var buttonID: String = ""
    var disabled = false
    var candidates: String
    var picture: CGFloat = 160
    var guide = false
    var search: () -> Void = {}
    @ViewBuilder var rows: () -> Rows
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Color.clear.frame(height: type.isAccessibilitySize ? MB.Space.l : picture).accessibilityHidden(true)
            PeopleHeadline(title: headline, line: line)
            if let button {
                PeopleWideButton(title: button, disabled: disabled, id: buttonID, action: search)
                    .coachAnchor(.hireActions, enabled: guide)
            }
            MBRowStack(inset: 0) {
                MBRow(title: "Candidates", leading: { MBIconView(.team, size: MB.Icon.m, color: MB.brass) },
                      trailing: { Text(candidates).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.trailing) })
                    .accessibilityIdentifier("hire-candidates-row")
                rows()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HireCandidatesPage<Rows: View>: View {
    var people: [HireFace]
    @Binding var picked: Int?
    var offer: (HireFace) -> Void
    @ViewBuilder var rows: (HireFace) -> Rows
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let at: Int = HireDeskWords.index(picked, in: people.map(\.id))
        if people.indices.contains(at) {
            page(people[at], at)
        }
    }

    private func page(_ p: HireFace, _ at: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            stage(at)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        name(p)
                        Spacer(minLength: MB.Space.s)
                        counter(at)
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        name(p)
                        counter(at)
                    }
                }
                if !p.line.isEmpty {
                    Text(p.line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            PeopleFigures(figures: p.figures)
            PeopleWideButton(title: HireDeskWords.offer(p.first), id: "hire-talk-terms") { offer(p) }
                .coachAnchor(.hireApplicant)
            MBRowStack(inset: 0) { rows(p) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(MBMotion.fade, value: p.id)
    }

    private func name(_ p: HireFace) -> some View {
        Text(p.name).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("hire-candidate-\(p.id)")
    }

    @ViewBuilder private func counter(_ at: Int) -> some View {
        if people.count > 1 {
            Button { turn(at, 1) } label: {
                HStack(spacing: MB.Space.xs) {
                    Text(HireDeskWords.place(at, of: people.count)).mbText(.body, color: MB.inkSoft)
                    MBIconView(.chevron, size: 14, color: MB.inkFaint)
                }
                .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Next person, \(HireDeskWords.place(at, of: people.count))")
            .accessibilityIdentifier("hire-next")
        }
    }

    private func stage(_ at: Int) -> some View {
        let p: HireFace = people[at]
        let height: CGFloat = 260
        return ZStack(alignment: .bottom) {
            if people.count > 1 {
                let beside: HireFace = people[HireDeskWords.next(at, by: 1, count: people.count)]
                Color.clear.frame(height: height).overlay(alignment: .bottomTrailing) {
                    PeopleCutout(face: beside.face, name: beside.name, height: height * 0.78)
                        .frame(width: height * 0.6)
                        .opacity(0.7)
                        .accessibilityHidden(true)
                }
            }
            PeopleCutout(face: p.face, name: p.name, height: height)
                .padding(.trailing, people.count > 1 ? MB.Space.xxl : 0)
        }
        .frame(maxWidth: .infinity)
        .clipped()
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 30).onEnded { (g: DragGesture.Value) in
            guard abs(g.translation.width) > abs(g.translation.height) else { return }
            turn(at, g.translation.width < 0 ? 1 : -1)
        })
    }

    private func turn(_ at: Int, _ by: Int) {
        guard people.count > 1 else { return }
        MBHaptics.play(.select)
        withAnimation(MBMotion.enter) { picked = people[HireDeskWords.next(at, by: by, count: people.count)].id }
    }
}
