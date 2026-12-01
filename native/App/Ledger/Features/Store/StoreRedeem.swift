import SwiftUI
import Simulation

/// The one field for codes: gift codes, beta keys and administrator codes, checked by the server. App Store offer codes
/// open Apple's own sheet from here too.
struct RedeemCodeCard: View {
    var startCode: String = ""
    var onGift: (ServerGiftReward) -> Void = { (_: ServerGiftReward) in }
    var onAppleCode: (() -> Void)?
    @Environment(OnlineSession.self) private var online
    @Environment(\.popupClose) private var popupClose
    @Environment(\.dismiss) private var systemDismiss
    private let session = StoreSession.shared
    @State private var code = ""
    @State private var working = false
    @State private var result: StoreSession.CodeResult?

    init(startCode: String = "", onGift: @escaping (ServerGiftReward) -> Void = { (_: ServerGiftReward) in }, onAppleCode: (() -> Void)? = nil) {
        self.startCode = startCode
        self.onGift = onGift
        self.onAppleCode = onAppleCode
        _code = State(initialValue: startCode)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Type or paste a code you were given, such as a gift code or a beta key.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            MBField(text: $code, message: fieldMessage)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { redeem() }
                .accessibilityLabel("Code")
                .accessibilityIdentifier("redeem-code-field")
            Text("LEDGER-XXXX-XXXX-XXXX. Long-press the field to paste.").mbText(.micro, color: MB.inkFaint)
        }
        .mbSheetFooter {
            Button("Redeem") { redeem() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .environment(\.mbButtonLoading, working)
                .disabled(!canSubmit)
                .accessibilityIdentifier("redeem-code-submit")
            if let onAppleCode {
                Button("Redeem an App Store offer code") { onAppleCode() }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("store-redeem-apple")
            }
        }
    }

    private func close() { if let c = popupClose { c() } else { systemDismiss() } }

    private var canSubmit: Bool { !working && code.filter { $0.isLetter || $0.isNumber }.count >= 12 }

    private var fieldMessage: String? {
        switch result {
        case .some(.betaUsed): return "This account has already used a beta key."
        case .some(.giftUsed): return "This account has already used this code."
        case .some(.expired): return "This code has expired."
        case .some(.owned): return "You already have everything in this code."
        case .some(.invalid): return "That code is not valid or has been used."
        case .some(.locked): return "Too many tries. Wait an hour and try again."
        case .some(.offline): return session.problem ?? "Codes need a connection. Try again when you are online."
        default: return nil
        }
    }

    private func redeem() {
        guard canSubmit else { return }
        working = true
        Task {
            let r: StoreSession.CodeResult = await session.redeemCode(code)
            working = false
            result = r
            switch r {
            case .gift(let reward):
                MBHaptics.play(.rewardRise)
                code = ""
                onGift(reward)
            case .admin, .alreadyAdmin:
                code = ""
                await online.refreshStatus()
                close()
            case .beta(let gold):
                code = ""
                await online.refreshStatus()
                onGift(ServerGiftReward(gold: gold, items: [], boxes: [:]))
            default:
                MBHaptics.play(.refuse)
            }
        }
    }
}

extension ServerGiftReward {
    /// What a gift code gave, as the shared rewards: gold, each box, then new cosmetics.
    var unlockables: [Unlockable] {
        var out: [Unlockable] = []
        if gold > 0 { out.append(.gold(gold)) }
        for kind in BoxKind.allCases {
            if let n = boxes[kind.rawValue], n > 0 { out += Array(repeating: Unlockable.box(kind), count: min(n, 10)) }
        }
        for id in items { out.append(Unlockable(itemID: id) ?? .other("A cosmetic")) }
        return out
    }
}
