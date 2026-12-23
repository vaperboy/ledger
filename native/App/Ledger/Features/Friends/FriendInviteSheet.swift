import SwiftUI
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

enum InviteCode {
    static func image(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let code = filter.outputImage else { return nil }
        let paper: CIImage = CIImage(color: CIColor.white).cropped(to: code.extent.insetBy(dx: -3, dy: -3))
        let big: CIImage = code.composited(over: paper).transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let drawn = CIContext().createCGImage(big, from: big.extent) else { return nil }
        return UIImage(cgImage: drawn)
    }
}

struct FriendInviteSheet: View {
    var service: any OnlineService
    @State private var token: String?
    @State private var loaded = false
    @State private var busy = false
    @State private var failure: String?

    var body: some View {
        VStack(spacing: MB.Space.m) {
            if !loaded {
                MBSkeletonCard(kind: .half)
            } else if let token, let link = InviteLink.pageURL(token: token) {
                if let code = InviteCode.image(link.absoluteString) {
                    Image(uiImage: code).interpolation(.none).resizable().scaledToFit()
                        .frame(width: 192, height: 192)
                        .accessibilityLabel("Invite QR code")
                        .accessibilityIdentifier("friends-invite-qr")
                }
                Text("Scan with the camera, or share the link.").mbText(.caption, color: MB.inkSoft)
                ShareLink(item: InviteLink.message(link: link)) { Text("Share link") }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                Button("New link") { change { try await service.renewInvite() } }
                    .buttonStyle(MBSecondaryButtonStyle())
                Button("Turn off link") { change { try await service.revokeInvite(); return nil } }
                    .buttonStyle(MBQuietButtonStyle())
            } else {
                Text("Your invite link is off.").mbText(.body, color: MB.inkSoft)
                Button("Make a new link") { change { try await service.renewInvite() } }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            }
            if let failure { Text(failure).mbText(.caption, color: MB.loss) }
        }
        .frame(maxWidth: .infinity)
        .disabled(busy)
        .task { await load() }
    }

    private func load() async {
        do {
            token = try await service.inviteToken()
            loaded = true
        } catch {
            failure = OnlineWords.friendly(error)
        }
    }

    private func change(_ call: @escaping () async throws -> String?) {
        busy = true
        Task {
            do {
                token = try await call()
                loaded = true
                failure = nil
            } catch {
                failure = OnlineWords.friendly(error)
            }
            busy = false
        }
    }
}
