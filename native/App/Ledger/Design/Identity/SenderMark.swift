import SwiftUI

struct SenderMark<Fallback: View>: View {
    let face: MBArtKey?
    let crest: MBArtKey?
    let name: String
    @ViewBuilder let fallback: () -> Fallback

    var body: some View {
        if let face {
            MBPortrait(face: face, name: name, mood: nil, size: .m, label: name, ring: .none)
        } else if let crest {
            CompanyCrest(art: crest, size: .s44, label: name)
        } else {
            fallback()
        }
    }
}
