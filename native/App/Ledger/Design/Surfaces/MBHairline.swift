import SwiftUI

/// A one-point horizontal divider in the hairline colour.
struct MBHairline: View {
    var body: some View {
        Rectangle()
            .fill(MB.hair)
            .frame(height: MB.Stroke.hair)
            .accessibilityHidden(true)
    }
}
