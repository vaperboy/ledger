import SwiftUI
import UIKit

private struct GalleryWelcomeHost: View {
    let summary: WelcomeBackSummary
    let hold: Double
    let close: () -> Void

    var body: some View {
        Color.clear
            .modifier(WelcomeBackHost(summary: summary, hold: hold, dismiss: close))
    }
}

@MainActor
enum GalleryWelcomePresenter {
    private static let items: [AwayItem] = [
        AwayItem(id: "s1", kind: .sale, text: "Harbour Cafe sold the corner unit", amount: 4_200, needsYou: false, link: nil),
        AwayItem(id: "s2", kind: .sale, text: "Northgate Offices paid in full", amount: 1_850, needsYou: false, link: nil),
        AwayItem(id: "a1", kind: .auction, text: "You won the freezer auction", amount: nil, needsYou: false, link: nil),
        AwayItem(id: "m1", kind: .message, text: "Maria Lopez wrote to you", amount: nil, needsYou: true, link: nil),
        AwayItem(id: "m2", kind: .message, text: "A supplier sent a quote", amount: nil, needsYou: true, link: nil),
        AwayItem(id: "m3", kind: .message, text: "The bank sent a notice", amount: nil, needsYou: true, link: nil)
    ]

    static let full = WelcomeBackSummary(
        rank: "CEO", away: "2 days away",
        headline: .money(6_050, currencyCode: "GBP", caption: "Arrived while you were away"),
        waiting: ["3 messages are waiting"], items: items, notes: ["2 days have passed."],
        motto: "Discipline beats hype.", offline: false)

    static let offline = WelcomeBackSummary(
        rank: "CEO", away: "2 days away", headline: .none, waiting: [], items: [],
        notes: ["2 days have passed."], motto: "Small margins, steady years.", offline: true)

    static let quiet = WelcomeBackSummary(
        rank: "CEO", away: "1 day away", headline: .none, waiting: [], items: [],
        notes: [], motto: "Trust the ledger.", offline: false)

    static func present(_ summary: WelcomeBackSummary, hold: Double, store: GameStore, ent: Entitlements) {
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var top: UIViewController = scenes.flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        weak var host: UIViewController?
        let root = GalleryWelcomeHost(summary: summary, hold: hold, close: { host?.dismiss(animated: true) })
            .environment(store)
            .environment(ent)
        let controller = UIHostingController(rootView: root)
        controller.modalPresentationStyle = .overFullScreen
        controller.view.backgroundColor = .clear
        host = controller
        top.present(controller, animated: true)
    }
}
