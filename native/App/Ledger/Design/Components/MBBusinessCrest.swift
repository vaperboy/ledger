import SwiftUI

struct MBBusinessCrest: View {
    let art: MBArtKey?
    let mark: EmblemSpec?
    let size: MBCrestWell.Size
    let label: String

    var body: some View {
        if let mark {
            EmblemView(spec: roundMark(mark), size: size.rawValue)
                .overlay(Circle().strokeBorder(MB.brass, lineWidth: MB.Stroke.rim))
                .padding(2)
                .background(Circle().fill(MB.ground.opacity(0.8)))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityAddTraits(.isImage)
        } else {
            MBCrestWell(art: art, size: size, label: label)
        }
    }

    private func roundMark(_ spec: EmblemSpec) -> EmblemSpec {
        var round: EmblemSpec = spec
        round.shape = .round
        return round
    }
}
