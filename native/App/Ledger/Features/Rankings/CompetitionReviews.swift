import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

struct CompetitionReviews: View {
    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var companyID = 0
    @State private var summary: ReviewsSummary?

    var body: some View {
        Group {
            if let s = summary {
                if s.companies.isEmpty {
                    MBEmptyState(drawing: .emptyReviews, title: "Reviews arrive once a business is open and customers come.", action: nil)
                        .frame(maxWidth: .infinity)
                        .mbCard()
                        .accessibilityIdentifier("empty-reviews")
                } else {
                    page(s)
                }
            } else {
                Color.clear
            }
        }
        .task(id: companyID) { load() }
        .accessibilityIdentifier("competition-reviews")
    }

    private func load() {
        let id = companyID
        let s = store
        summary = s.summary("reviews.\(id)") { (e: GameEngine) -> ReviewsSummary in
            ReviewsSummary.make(e, companyID: id) { (key: String) -> Bool in s.isNew(.rankings, key) }
        }
    }

    private func page(_ s: ReviewsSummary) -> some View {
        MBScroll {
            companyRows(s)
            if let note = s.excludedNote {
                Text(note).mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
            }
            ratingCard(s).id(s.chosenID)
            if s.lines.isEmpty {
                MBEmptyState(drawing: .emptyReviews, title: "No reviews yet. Customers write once they have bought.", action: nil)
                    .frame(maxWidth: .infinity)
                    .mbCard()
                    .accessibilityIdentifier("empty-reviews")
            } else {
                histogramCard(s)
                reviewRows(s)
                    .id(s.chosenID)
                    .transition(.opacity)
            }
        }
    }

    private func companyRows(_ s: ReviewsSummary) -> some View {
        MBCardSection("Your businesses") {
            MBRowStack {
                ForEach(s.companies) { (c: ReviewsSummary.CompanyRef) in
                    Button {
                        MBHaptics.play(.tick)
                        withAnimation(MBMotion.enter) { companyID = c.id }
                    } label: {
                        CompanyRow(identity: c.identity, detail: c.identity.kindLine + "\n" + c.verdict) {
                            if c.id == s.chosenID { MBIconView(.check, size: 18, color: MB.brassHi) }
                        }
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityAddTraits(c.id == s.chosenID ? .isSelected : [])
                    .accessibilityIdentifier("competition-business-\(c.id)")
                }
            }
        }
    }

    private func ratingCard(_ s: ReviewsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.snug) {
            Text("Customer voice").mbText(.caption, color: MB.inkSoft)
            if s.enough {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text(NumberStyle.home.number(s.rating, decimals: 1)).mbText(.displayFigure).contentTransition(.numericText(value: s.rating))
                    Text("out of 5").mbText(.caption, color: MB.inkSoft)
                }
                MBStarRow(rating: s.rating, size: 24, animated: true)
                Text(s.word + " \u{00B7} " + (s.count == 1 ? "1 review" : "\(s.count) reviews")).mbText(.body, color: MB.inkSoft)
            } else {
                Text("No rating yet").mbText(.bigFigure, color: MB.inkSoft)
                Text("No reviews so far").mbText(.caption, color: MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.xs)
        .accessibilityElement(children: .combine)
    }

    private func histogramCard(_ s: ReviewsSummary) -> some View {
        let total: Int = max(1, s.histogram.reduce(0, +))
        return MBCardSection("Stars given") {
            ForEach([5, 4, 3, 2, 1], id: \.self) { (stars: Int) in
                let given: Int = s.histogram.indices.contains(stars - 1) ? s.histogram[stars - 1] : 0
                MBMeterRow(title: stars == 1 ? "1 star" : "\(stars) stars", value: "\(given)", fraction: Double(given) / Double(total))
                    .accessibilityElement(children: .combine)
            }
        }
    }

    private func reviewRows(_ s: ReviewsSummary) -> some View {
        MBCardSection("What customers say") {
            MBRowStack(inset: 0) {
                ForEach(s.lines) { (line: ReviewCardLine) in reviewRow(line) }
            }
        }
    }

    private func reviewRow(_ line: ReviewCardLine) -> some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: MB.Space.s))
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(line.text).mbText(.name).fixedSize(horizontal: false, vertical: true)
            layout {
                MBStarRow(rating: Double(line.stars), size: 14, animated: false)
                Text(line.whoText).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if !type.isAccessibilitySize { Spacer(minLength: 0) }
                if line.isNew { MBNewDot() }
                Text(line.whenText).mbText(.caption, color: MB.inkSoft)
            }
        }
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
