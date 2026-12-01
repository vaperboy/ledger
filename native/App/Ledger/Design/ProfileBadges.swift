import SwiftUI

/// The badges shown beside a name.
struct ProfileBadgeRow: View {
    var ids: [String]

    var body: some View {
        ForEach(ids, id: \.self) { (id: String) in
            if let b = ProfileBadge(rawValue: id) { ProfileBadgeMark(badge: b) }
        }
    }
}
