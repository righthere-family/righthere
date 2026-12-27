import AuthenticationServices
import CryptoKit
import Foundation
import Security
import Supabase

// MARK: - Apple Account

enum AppleAccount {
    struct Attempt {
        let nonce: String
        let hashedNonce: String

        init() {
            var bytes = [UInt8](repeating: 0, count: 32)
            _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
            nonce = bytes.map { String(format: "%02x", $0) }.joined()
            hashedNonce = SHA256.hash(data: Data(nonce.utf8))
                .map { String(format: "%02x", $0) }
                .joined()
        }
    }

    enum LinkOutcome {
        case linked
        case taken
        case failed
    }

    static var isLinked: Bool {
        guard let user = SupabaseHub.client?.auth.currentSession?.user else { return false }
        return hasApple(user)
    }

    static func linkedState() async -> Bool {
        guard let client = SupabaseHub.client, client.auth.currentSession != nil else { return false }
        guard let user = try? await client.auth.user() else { return isLinked }
        let linked = hasApple(user)
        if linked != isLinked {
            _ = try? await client.auth.refreshSession()
        }
        return linked
    }

    private static func hasApple(_ user: User) -> Bool {
        if user.identities?.contains(where: { $0.provider == "apple" }) == true {
            return true
        }
        guard case .array(let providers)? = user.appMetadata["providers"] else { return false }
        return providers.contains(.string("apple"))
    }

    static func credentials(
        _ result: Result<ASAuthorization, any Error>,
        attempt: Attempt
    ) -> OpenIDConnectCredentials? {
        guard case .success(let authorization) = result,
              let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let data = credential.identityToken,
              let token = String(data: data, encoding: .utf8)
        else { return nil }
        return OpenIDConnectCredentials(provider: .apple, idToken: token, nonce: attempt.nonce)
    }

    static func wasCancelled(_ result: Result<ASAuthorization, any Error>) -> Bool {
        guard case .failure(let error) = result else { return false }
        return (error as? ASAuthorizationError)?.code == .canceled
    }

    static func link(_ credentials: OpenIDConnectCredentials) async -> LinkOutcome {
        guard let client = SupabaseHub.client else { return .failed }
        do {
            if client.auth.currentSession == nil {
                try await client.auth.signInAnonymously()
            }
            _ = try await client.auth.linkIdentityWithIdToken(credentials: credentials)
            _ = try? await client.auth.refreshSession()
            return .linked
        } catch let error as AuthError where error.errorCode == .identityAlreadyExists {
            return .taken
        } catch {
            return .failed
        }
    }

    static func signIn(_ credentials: OpenIDConnectCredentials) async -> Bool {
        guard let client = SupabaseHub.client else { return false }
        return (try? await client.auth.signInWithIdToken(credentials: credentials)) != nil
    }
}
