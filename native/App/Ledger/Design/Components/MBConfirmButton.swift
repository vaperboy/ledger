import SwiftUI

struct MBConfirmButton: View {
    enum Tone { case gold, danger }

    let title: String
    let doneTitle: String
    var tone: Tone = .gold
    var identifier = "confirm-open"
    var awaits = false
    var asks = true
    var asyncAction: (() async -> Bool)? = nil
    let action: () -> Void

    @State private var pending: PendingAction?
    @State private var landed = false
    @State private var waiting = false
    @Environment(\.isEnabled) private var isEnabled

    init(title: String, doneTitle: String, tone: Tone = .gold, identifier: String = "confirm-open", action: @escaping () -> Void) {
        self.title = title
        self.doneTitle = doneTitle
        self.tone = tone
        self.identifier = identifier
        self.action = action
    }

    init(title: String, doneTitle: String, tone: Tone = .gold, identifier: String = "confirm-open", awaits: Bool, action: @escaping () async -> Bool) {
        self.title = title
        self.doneTitle = doneTitle
        self.tone = tone
        self.identifier = identifier
        self.action = {}
        self.awaits = awaits
        self.asyncAction = action
    }

    private var label: String { landed && !waiting ? doneTitle : title }

    var body: some View {
        face
            .environment(\.mbButtonLoading, waiting)
            .disabled(waiting || !isEnabled)
            .mbConfirm($pending)
            .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private var face: some View {
        if tone == .danger {
            Button(label) { ask() }.buttonStyle(MBNegativeButtonStyle(size: .large))
        } else {
            Button(label) { ask() }.buttonStyle(MBPrimaryButtonStyle(size: .large))
        }
    }

    func direct() -> MBConfirmButton {
        var copy: MBConfirmButton = self
        copy.asks = false
        return copy
    }

    private func ask() {
        guard asks else { run(); return }
        pending = PendingAction(title: title, message: "", button: title, destructive: tone == .danger, alwaysAsk: true, run: { run() })
    }

    private func run() {
        guard let asyncAction else {
            action()
            flash()
            return
        }
        waiting = true
        Task { @MainActor in
            let ok: Bool = await asyncAction()
            waiting = false
            if ok { flash() }
        }
    }

    private func flash() {
        landed = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            landed = false
        }
    }
}
