import SwiftUI

struct MBHairline: View {
    var body: some View {
        Rectangle()
            .fill(MB.hair)
            .frame(height: MB.Stroke.hair)
            .accessibilityHidden(true)
    }
}
