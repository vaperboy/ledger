import SwiftUI
import UIKit
import GameCore
import Businesses
import Simulation
import Countries

struct CompetitionReviews: View {
    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @State private var companyID = 0
    @State private var summary: ReviewsSummary?

    var body: some View {
        Group {
            if let s = summary {
                if s.companies.isEmpty {
                    MBEmptyState(drawing: .emptyReviews, title: "Reviews arrive once a business is open and customers come.", action: nil)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            VStack(spacing: 0) {
                companyRows(s)
                if let note = s.excludedNote {
                    Text(note).mbText(.caption, color: MB.inkSoft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, MB.Space.stageSide)
                        .padding(.top, MB.Space.s)
                }
                RankRule().padding(.top, MB.Space.page)
                ratingBlock(s).id(s.chosenID).rankSlide(0)
                if s.lines.isEmpty {
                    MBEmptyState(drawing: .emptyReviews, title: "No reviews yet. Customers write once they have bought.", action: nil)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("empty-reviews")
                } else {
                    histogram(s)
                    reviewRows(s)
                        .id(s.chosenID)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, -MB.Space.page)
        }
    }

    private func companyRows(_ s: ReviewsSummary) -> some View {
        VStack(spacing: 0) {
            RankHeading(title: "Your businesses")
            ForEach(s.companies) { (c: ReviewsSummary.CompanyRef) in companyRow(c, isOn: c.id == s.chosenID) }
        }
    }

    private func companyRow(_ c: ReviewsSummary.CompanyRef, isOn: Bool) -> some View {
        Button {
            MBHaptics.play(.tick)
            withAnimation(MBMotion.enter) { companyID = c.id }
        } label: {
            CompanyRow(identity: c.identity, detail: c.identity.kindLine + "\n" + c.verdict) {
                if isOn { MBIconView(.check, size: MB.Icon.l, color: MB.ink) }
            }
            .padding(.horizontal, MB.Space.stageSide)
            .padding(.vertical, MB.Space.xs)
            .overlay(alignment: .leading) {
                if isOn { Rectangle().fill(MBInk(MB.ink)).frame(width: MB.Space.snug) }
            }
            .overlay(alignment: .bottom) { Rectangle().fill(palette.hair).frame(height: MB.Stroke.hair) }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("competition-business-\(c.id)")
    }

    private func ratingBlock(_ s: ReviewsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.snug) {
            Text("Customer voice").mbText(.caption, color: MB.inkSoft)
            if s.enough {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text(NumberStyle.home.number(s.rating, decimals: 1))
                        .font(MBFont.custom(size: 96, weight: 800, figure: true, relativeTo: .largeTitle, type: .large, family: palette.fonts.figure))
                        .foregroundStyle(MBInk(MB.ink))
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .contentTransition(.numericText(value: s.rating))
                    Text("out of 5").mbText(.momentTitle)
                }
                MBStarRow(rating: s.rating, size: 24, animated: true)
                Text(s.word + " \u{00B7} " + (s.count == 1 ? "1 review" : "\(s.count) reviews")).mbText(.bodyStrong)
            } else {
                Text("No rating yet").mbText(.storyTitle)
                Text("No reviews so far").mbText(.caption, color: MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.top, MB.Space.page)
        .accessibilityElement(children: .combine)
    }

    private func histogram(_ s: ReviewsSummary) -> some View {
        let total: Int = max(1, s.histogram.reduce(0, +))
        return VStack(spacing: 0) {
            RankHeading(title: "Stars given")
            ForEach([5, 4, 3, 2, 1], id: \.self) { (stars: Int) in
                let given: Int = s.histogram.indices.contains(stars - 1) ? s.histogram[stars - 1] : 0
                VStack(spacing: MB.Space.xs) {
                    HStack {
                        Text(stars == 1 ? "1 star" : "\(stars) stars").mbText(.bodyStrong)
                        Spacer(minLength: MB.Space.s)
                        Text("\(given)").mbText(.cardFigure)
                    }
                    RankBar(fraction: Double(given) / Double(total), height: MB.Space.s)
                }
                .padding(.horizontal, MB.Space.stageSide)
                .padding(.vertical, MB.Space.xs)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func reviewRows(_ s: ReviewsSummary) -> some View {
        VStack(spacing: 0) {
            RankHeading(title: "What customers say")
            ForEach(s.lines) { (line: ReviewCardLine) in reviewRow(line) }
        }
    }

    private func reviewRow(_ line: ReviewCardLine) -> some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: MB.Space.s))
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(line.text).mbText(.bodyStrong).fixedSize(horizontal: false, vertical: true)
            layout {
                MBStarRow(rating: Double(line.stars), size: 14, animated: false)
                Text(line.whoText).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if !type.isAccessibilitySize { Spacer(minLength: 0) }
                if line.isNew { MBNewDot() }
                Text(line.whenText).mbText(.caption, color: MB.inkSoft)
            }
        }
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(palette.hair).frame(height: MB.Stroke.hair) }
        .accessibilityElement(children: .combine)
    }
}
