import SwiftUI
import Simulation

enum MBMomentStaging {
    static let lead = 800

    static func object(_ row: EventRow?) -> MBIcon? {
        switch row {
        case .firstSale: return .coinIn
        case .contractSigned, .tenderWon, .stakeBought, .loanApproved, .firstCompanyFounded, .laterCompanyFounded: return .signature
        case .companySold, .listed: return .forSale
        case .levelUp, .newRank: return .crown
        default: return nil
        }
    }
}

struct MBMomentObject: View {
    let icon: MBIcon
    let stage: Int
    let jumping: Bool

    private var shown: Bool { stage == 1 }

    var body: some View {
        ZStack {
            LinearGradient(colors: [.clear, MB.brassHi.opacity(0.5), MB.brassSpark.opacity(0.7), MB.brassHi.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom)
                .frame(width: 84, height: 560)
                .blur(radius: 14)
                .scaleEffect(x: shown ? 1 : 0.2, y: shown ? 1 : 0.1)
                .opacity(shown ? 1 : 0)
            ZStack {
                Circle().fill(MB.portraitWell)
                Circle().strokeBorder(MB.brass, lineWidth: MB.Stroke.rim)
                MBIconView(icon, size: 48, color: MB.brassSpark)
            }
            .frame(width: 112, height: 112)
            .shadow(color: MB.brassHi.opacity(0.5), radius: 22)
            .offset(y: shown ? 0 : 40)
            .scaleEffect(stage == 0 ? 0.5 : (shown ? 1 : 1.5))
            .opacity(shown ? 1 : 0)
            MBFourPoint().fill(Color(hex: 0xFFF8E4))
                .frame(width: 22, height: 22)
                .offset(x: 46, y: -46)
                .scaleEffect(shown ? 1 : 0.1)
                .opacity(shown ? 1 : 0)
        }
        .animation(jumping ? MBMotion.fade : (shown ? MBMotion.reward : MBMotion.exit), value: stage)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
