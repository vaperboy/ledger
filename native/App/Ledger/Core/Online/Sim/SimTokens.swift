import Foundation

struct SimTokens: IdentityTokenProvider {
    static let session = SupabaseSession(accessToken: "sim", refreshToken: "sim", expiresAt: Date(timeIntervalSince1970: 4_102_444_800),
                                         userID: "sim-me", createdAt: Date(timeIntervalSince1970: 1_700_000_000), provider: nil)

    func currentUserID() async -> String? { Self.session.userID }
    func holdsAccount() async -> Bool { true }
    func establish(createIfMissing: Bool) async throws -> SupabaseSession { Self.session }
    func validSession() async throws -> SupabaseSession { Self.session }
    func renewed(rejected: SupabaseSession) async throws -> SupabaseSession { Self.session }
    func link(_ provider: SignInProvider) async throws -> SupabaseSession { Self.session }
    func linkApple(idToken: String, nonce: String) async throws -> SupabaseSession { Self.session }
    func signInExisting(_ request: SignInRequest) async throws -> SupabaseSession { Self.session }
    func adopt(_ session: SupabaseSession) async {}
    func release(_ session: SupabaseSession) async {}
    func enabledProviders() async -> [SignInProvider]? { nil }
    func discard() async {}
}
