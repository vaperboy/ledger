import SwiftUI
import UIKit
import Countries
import Simulation

@MainActor
enum AnnualReportExport {
    static func file(_ summary: AnnualReportSummary, currency: Currency, pdf: Bool) -> URL? {
        let page = AnnualReportBook(summary: summary, currency: currency)
            .padding(MB.Space.page)
            .frame(width: 520)
            .fixedSize(horizontal: false, vertical: true)
            .background(MB.groundDeep)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 3
        let name: String = "Annual report \(summary.year)"
        let dir: URL = FileManager.default.temporaryDirectory
        if pdf {
            var url: URL? = dir.appendingPathComponent(name + ".pdf")
            renderer.render { (size: CGSize, draw: (CGContext) -> Void) in
                var box = CGRect(origin: .zero, size: size)
                guard let target = url, let ctx = CGContext(target as CFURL, mediaBox: &box, nil) else { url = nil; return }
                ctx.beginPDFPage(nil)
                draw(ctx)
                ctx.endPDFPage()
                ctx.closePDF()
            }
            return url
        }
        guard let data = renderer.uiImage?.pngData() else { return nil }
        let url: URL = dir.appendingPathComponent(name + ".png")
        do { try data.write(to: url, options: .atomic) } catch { return nil }
        return url
    }
}

struct ShareFiles: Identifiable {
    let id = UUID()
    var urls: [URL]
}

struct ActivityShare: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct AnnualReportsScreen: View {
    @Environment(GameStore.self) var store
    @State private var sharing: ShareFiles?
    @State private var busyPDF = false
    @State private var busyImage = false

    var body: some View {
        if let e = store.engine {
            let reports: [AnnualReport] = e.annualReports
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    reviews(e)
                    if reports.isEmpty {
                        MBLockedCard(title: "Annual report", requirement: "Written when your first year closes",
                                     progress: min(1, Double(e.state.week) / 52), progressText: "Week \(e.state.week) of 52", onTap: {})
                    } else {
                        years(reports)
                        shareBar(e, reports[0])
                    }
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.s)
                .padding(.bottom, MB.Space.xxl)
            }
            .scrollIndicators(.hidden)
            .mbScreen(title: "Reviews and reports", subtitle: "Quarterly targets and the year in one page")
            .mbSheet(item: $sharing, title: { _ in "Share" }, detent: .half) { (item: ShareFiles) in
                ActivityShare(items: item.urls)
            }
        }
    }

    private func reviews(_ e: GameEngine) -> some View {
        let targets: [ReviewTarget] = e.reviewTargets
        let history: [QuarterRecord] = Array(e.reviewHistory.reversed().prefix(8))
        return VStack(alignment: .leading, spacing: 0) {
            Text("Quarterly review").mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.s)
            if let s = e.reviewStanding {
                Text(s.words).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Your own review of the group comes at the end of each quarter. Set a target or two, and the books grade it when the next quarter closes.")
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if !targets.isEmpty {
                Text("Running until \(e.reviewTargetsLabel)").mbText(.overline, color: MB.inkFaint).padding(.top, MB.Space.m).padding(.bottom, MB.Space.xs)
                ForEach(Array(targets.enumerated()), id: \.element.id) { (n: Int, t: ReviewTarget) in
                    if n > 0 { MBHairline() }
                    MBRow(title: t.title, subtitle: t.goalText + ". " + t.stretchText + ".", trailing: { EmptyView() })
                }
            }
            if !history.isEmpty {
                MBHairline().padding(.top, MB.Space.s)
                ForEach(Array(history.enumerated()), id: \.element.id) { (n: Int, q: QuarterRecord) in
                    if n > 0 { MBHairline() }
                    MBRow(title: q.label, subtitle: q.targets.map { $0.title }.joined(separator: ", "), trailing: { grade(q.grade) })
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func grade(_ g: ReviewGrade?) -> some View {
        switch g {
        case .beat: MBStatusPill(text: "Beat", state: .ok)
        case .met: MBStatusPill(text: "Met", state: .live)
        case .missed: MBStatusPill(text: "Missed", state: .bad)
        case nil: MBStatusPill(text: "Not graded", state: .closed)
        }
    }

    private func years(_ reports: [AnnualReport]) -> some View {
        VStack(spacing: MB.Space.s) {
            ForEach(reports) { (r: AnnualReport) in
                Button { store.replayRecap(kind: .year, reportID: r.week) } label: {
                    MBRow(title: String(r.year), chevron: true, trailing: {
                        MBMoney(amount: r.profit, currency: store.engine?.homeCurrency ?? MBSample.currency, role: .rowFigure, kind: .change)
                    })
                    .mbCard()
                }
                .buttonStyle(MBRowButtonStyle())
            }
        }
    }

    private func shareBar(_ e: GameEngine, _ r: AnnualReport) -> some View {
        HStack(spacing: MB.Space.s) {
            Button("Share as PDF") { Task { await share(e, r, pdf: true) } }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .environment(\.mbButtonLoading, busyPDF)
                .disabled(busyPDF || busyImage)
                .accessibilityIdentifier("annual-share-pdf")
            Button("Share as image") { Task { await share(e, r, pdf: false) } }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .environment(\.mbButtonLoading, busyImage)
                .disabled(busyPDF || busyImage)
                .accessibilityIdentifier("annual-share-image")
        }
    }

    private func share(_ e: GameEngine, _ r: AnnualReport, pdf: Bool) async {
        if pdf { busyPDF = true } else { busyImage = true }
        await Task.yield()
        let company: String = e.state.companies.first?.name ?? ""
        let cur: Currency = e.homeCurrency
        let summary: AnnualReportSummary = AnnualReportSummary.make(r, company: company, currencyCode: cur.country.currencyCode)
        let url: URL? = AnnualReportExport.file(summary, currency: cur, pdf: pdf)
        busyPDF = false
        busyImage = false
        guard let url else { store.tell("Could not share", "The page could not be prepared for sharing.", tone: "warn"); return }
        sharing = ShareFiles(urls: [url])
    }
}
