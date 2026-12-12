import SwiftUI
import Simulation

struct RedeemCodeCard: View {
    var onGift: (ServerGiftReward) -> Void
    private let session = StoreSession.shared
    @State private var code = ""
    @State private var working = false
    @State private var result: StoreSession.CodeResult?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Type or paste a gift code you were given. It adds in-game gold, boxes or items to your account.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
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
        }
    }

    private var canSubmit: Bool { !working && code.filter { $0.isLetter || $0.isNumber }.count >= 12 }

    private var fieldMessage: String? {
        switch result {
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
            if case .gift(let reward) = r {
                MBHaptics.play(.rewardRise)
                code = ""
                onGift(reward)
            } else {
                MBHaptics.play(.refuse)
            }
        }
    }
}

extension ServerGiftReward {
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
