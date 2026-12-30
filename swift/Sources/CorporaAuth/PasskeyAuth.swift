@_spi(Experimental) import Supabase
import Foundation
import AuthenticationServices

func isPasskeyCancellation(_ error: any Error) -> Bool {
  error is CancellationError || (error as? ASAuthorizationError)?.code == .canceled
}

extension Passkey {
  init(_ passkey: PasskeyListItem) {
    id = passkey.id
    friendlyName = passkey.friendlyName
    createdAt = passkey.createdAt
    lastUsedAt = passkey.lastUsedAt
  }
}

@available(iOS 16.0, macOS 13.0, *)
extension SupabaseAuth {
  /// Reports whether this package can call Apple's native passkey API on this OS.
  /// Hardware availability can still change at prompt time.
  public func passkeyCapability() -> PasskeyCapability {
    PasskeyCapability(usable: true, reason: nil)
  }

  @MainActor
  public func registerPasskey(presentationAnchor: ASPresentationAnchor) async throws -> PasskeyRegistrationResult {
    do {
      let passkey = try await client.auth.registerPasskey(presentationAnchor: presentationAnchor)
      await publish(.passkeysChanged)
      return PasskeyRegistrationResult(status: .completed, passkey: Passkey(passkey))
    } catch let error where isPasskeyCancellation(error) {
      return PasskeyRegistrationResult(status: .cancelled, passkey: nil)
    } catch {
      throw AuthError.map(error)
    }
  }

  @MainActor
  public func signInWithPasskey(presentationAnchor: ASPresentationAnchor) async throws -> PasskeySignInResult {
    do {
      let response = try await client.auth.signInWithPasskey(presentationAnchor: presentationAnchor)
      guard case .session(let session) = response else {
        throw AuthError(kind: .unknown, message: "passkey sign-in did not establish a session")
      }
      return PasskeySignInResult(status: .completed, session: AuthSession(session).sanitized)
    } catch let error where isPasskeyCancellation(error) {
      return PasskeySignInResult(status: .cancelled, session: nil)
    } catch {
      throw AuthError.map(error)
    }
  }

  public func listPasskeys() async throws -> [Passkey] {
    do { return try await client.auth.listPasskeys().map(Passkey.init) }
    catch { throw AuthError.map(error) }
  }

  public func renamePasskey(id: String, friendlyName: String) async throws -> Passkey {
    guard (1...120).contains(friendlyName.count) else {
      throw AuthError(kind: .configuration, message: "passkey friendlyName must contain 1 to 120 characters")
    }
    do {
      let passkey = Passkey(try await client.auth.renamePasskey(id: id, friendlyName: friendlyName))
      await publish(.passkeysChanged)
      return passkey
    }
    catch { throw AuthError.map(error) }
  }

  public func deletePasskey(id: String) async throws {
    do {
      try await client.auth.deletePasskey(id: id)
      await publish(.passkeysChanged)
    }
    catch { throw AuthError.map(error) }
  }

  public func passkeyRegistrationOptions() async throws -> PasskeyChallenge {
    do {
      let challenge = try await client.auth.getPasskeyRegistrationOptions()
      return PasskeyChallenge(challengeID: challenge.challengeId, options: challenge.options, expiresAt: Date(timeIntervalSince1970: challenge.expiresAt))
    } catch { throw AuthError.map(error) }
  }

  public func passkeyRegistrationVerify(challengeID: String, credential: AnyJSON) async throws -> Passkey {
    do {
      let passkey = Passkey(try await client.auth.verifyPasskeyRegistration(challengeId: challengeID, credentialResponse: credential))
      await publish(.passkeysChanged)
      return passkey
    }
    catch { throw AuthError.map(error) }
  }

  public func passkeyAuthenticationOptions() async throws -> PasskeyChallenge {
    do {
      let challenge = try await client.auth.getPasskeyAuthenticationOptions()
      return PasskeyChallenge(challengeID: challenge.challengeId, options: challenge.options, expiresAt: Date(timeIntervalSince1970: challenge.expiresAt))
    } catch { throw AuthError.map(error) }
  }

  public func passkeyAuthenticationVerify(challengeID: String, credential: AnyJSON) async throws -> AuthSession {
    do {
      let response = try await client.auth.verifyPasskeyAuthentication(challengeId: challengeID, credentialResponse: credential)
      guard case .session(let session) = response else {
        throw AuthError(kind: .unknown, message: "passkey verification did not establish a session")
      }
      return AuthSession(session)
    } catch { throw AuthError.map(error) }
  }
}
