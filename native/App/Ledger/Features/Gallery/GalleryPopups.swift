import SwiftUI
import Observation

/// The popup the gallery was last asked to open; `GalleryPopups` reads it once and clears it.
@MainActor @Observable
final class GalleryPopupRequest {
    static let shared = GalleryPopupRequest()
    var id: String?
}

/// Hosts the sample popups the gallery opens, so each popup size can be played on demand.
struct GalleryPopups: View {
    @Environment(GameStore.self) var store
    @State private var pending: PendingAction?
    @State private var fit = false
    @State private var full = false
    @State private var queue = false

    var body: some View {
        let request = GalleryPopupRequest.shared
        Color.clear
            .onChange(of: request.id) { _, id in
                guard let id else { return }
                open(id)
                request.id = nil
            }
            .mbConfirm($pending)
            .mbSheet(isPresented: $fit, title: "Supplier wants cash", detent: .fit) { fitBody }
            .mbSheet(isPresented: $full, title: "Buy Bakery Oslo", detent: .full) { fullBody }
            .overlay { GalleryQueueHost(active: $queue) }
    }

    private func open(_ id: String) {
        switch id {
        case "gallery-sheet-fit": fit = true
        case "gallery-sheet-full": full = true
        case "gallery-confirm-spend":
            guard let currency = store.engine?.homeCurrency else { return }
            pending = PendingAction(title: "Buy an espresso machine?", message: "Serves 40 more customers a day.", button: "Buy",
                                    alwaysAsk: true, amount: 2_400, currency: currency, tone: .investment, icon: "cup.and.saucer") {}
        case "gallery-confirm-hold":
            pending = PendingAction(title: "Let Anna Berg go?", message: "Two weeks' notice and redundancy pay of 18 k.", button: "Let go",
                                    destructive: true, icon: "person.crop.circle.badge.minus") {}
        case "gallery-queue": queue = true
        case "gallery-frame-meter":
            UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: "ledger.frameMeter"), forKey: "ledger.frameMeter")
        default: break
        }
    }

    private var fitBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Nordic Beans will only deliver if you pay up front from next week.").font(.system(size: 16)).foregroundStyle(Theme.inkSoft)
            ForEach(Array(["Pay up front (keeps stock)", "Switch to Oslo Roasters (+6% cost)", "Negotiate 14-day terms"].enumerated()), id: \.offset) { (i: Int, o: String) in
                Button(o) { fit = false }.buttonStyle(SecondaryButtonStyle(fullWidth: true)).accessibilityIdentifier("gallery-option-\(i)")
            }
        }
    }

    private var fullBody: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("4.2 M kr").font(.system(size: 40, weight: .semibold, design: .serif)).foregroundStyle(PopupTone.investment.color)
            Text("Asking price, 5.1x last year's profit").font(.system(size: 15)).foregroundStyle(Theme.inkSoft)
            ForEach(["Revenue 12 mo|9.8 M", "Profit 12 mo|820 k", "Staff|14", "Lease left|6 years", "Debt taken over|1.1 M", "Your cash after|2.3 M"], id: \.self) { (r: String) in
                let parts: [String] = r.split(separator: "|").map(String.init)
                HStack { Text(parts[0]).foregroundStyle(Theme.inkSoft); Spacer(); Text(parts[1]).foregroundStyle(Theme.ink).monospacedDigit() }
                    .font(.system(size: 16))
                Hairline()
            }
            Text("The seller's manager stays for a year. Two buyers are bidding.").font(.system(size: 15)).foregroundStyle(Theme.inkSoft)
        }
        .mbSheetFooter {
            Button("Make an offer") { full = false }.buttonStyle(PopupPrimaryCapsuleStyle(tone: .investment)).accessibilityIdentifier("gallery-offer")
        }
    }
}

private struct GalleryQueueHost: View {
    @Binding var active: Bool
    @State private var reportOpen = false
    @State private var celebrationOpen = false

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .hostedPopup(key: "gallery-queue-report", priority: .report, active: reportOpen, onClose: { reportOpen = false }) {
                card(title: "Week report", button: "Continue", id: "gallery-queue-continue") { reportOpen = false }
            }
            .hostedPopup(key: "gallery-queue-celebration", priority: .celebration, active: celebrationOpen, onClose: { celebrationOpen = false }) {
                card(title: "Trophy won", button: "Done", id: "gallery-queue-done") { celebrationOpen = false }
                    .overlay { ConfettiBurst().frame(width: 340, height: 300).allowsHitTesting(false) }
            }
            .popupHost()
            .onChange(of: active) { _, on in
                guard on else { return }
                reportOpen = true
                celebrationOpen = true
                active = false
            }
    }

    private func card(title: String, button: String, id: String, close: @escaping () -> Void) -> some View {
        VStack(spacing: 16) {
            Text(title).mbText(.momentTitle)
            Button(button, action: close).buttonStyle(MBPrimaryButtonStyle(size: .regular)).accessibilityIdentifier(id)
        }
        .padding(24)
        .frame(maxWidth: 320)
        .mbCard()
    }
}
