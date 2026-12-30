import AuthenticationServices
import Foundation
import Supabase

public struct AuthBuilder: Sendable {
  private let identifier: String
  private let config: AuthConfig
  private let storageOverride: (any AuthLocalStorage)?
  private let urlSession: URLSession

  public init(identifier: String, config: AuthConfig) {
    self.identifier = identifier
    self.config = config
    storageOverride = nil
    urlSession = .shared
  }

  private init(identifier: String, config: AuthConfig, storage: (any AuthLocalStorage)?, urlSession: URLSession) {
    self.identifier = identifier
    self.config = config
    storageOverride = storage
    self.urlSession = urlSession
  }

  public func sessionStore(_ store: any AuthLocalStorage) -> Self {
    Self(identifier: identifier, config: config, storage: store, urlSession: urlSession)
  }

  /// Inject a URLSession for deterministic tests or app-specific networking.
  public func urlSession(_ session: URLSession) -> Self {
    Self(identifier: identifier, config: config, storage: storageOverride, urlSession: session)
  }

  public func build() async throws -> SupabaseAuth {
    do {
      try config.validate()
      guard identifier.range(of: #"^[A-Za-z0-9][A-Za-z0-9.-]*$"#, options: .regularExpression) != nil else {
        throw AuthError(kind: .configuration, message: "identifier must be a reverse-DNS style name using letters, digits, dots, and hyphens")
      }
      let storage: any AuthLocalStorage
      if let storageOverride {
        storage = storageOverride
      } else {
        switch config.sessionPersistence {
        case .keychain: storage = KeychainSessionStore(service: identifier)
        case .file:
          storage = try FileSessionStore(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(identifier, isDirectory: true))
        case .none: storage = EphemeralSessionStore()
        }
      }
      let options = SupabaseClientOptions(
        auth: .init(
          storage: storage,
          redirectToURL: config.oauth.redirectURL,
          flowType: .pkce,
          autoRefreshToken: config.autoRefresh
        ),
        global: .init(session: urlSession)
      )
      let client = SupabaseClient(supabaseURL: config.url, supabaseKey: config.publishableKey, options: options)
      _ = try? await client.auth.session
      return SupabaseAuth(client: client, config: config)
    } catch {
      throw AuthError.map(error)
    }
  }
}

public final class SupabaseAuth: Sendable {
  let client: SupabaseClient
  private let config: AuthConfig
  private let oauth = OAuthCoordinator()
  private let eventHub = AuthEventHub()

  fileprivate init(client: SupabaseClient, config: AuthConfig) {
    self.client = client
    self.config = config
  }

  public var currentSession: AuthSession? { client.auth.currentSession.map(AuthSession.init) }
  public var currentUser: AuthUser? { client.auth.currentUser.map(AuthUser.init) }

  public func session() async throws -> AuthSession? {
    do { return AuthSession(try await client.auth.session) }
    catch {
      let mapped = AuthError.map(error)
      if currentSession == nil, mapped.kind == .sessionExpired { return nil }
      throw mapped
    }
  }

  public func user() -> AuthUser? { client.auth.currentUser.map(AuthUser.init) }

  public func signUp(email: String, password: String, data: [String: AnyJSON]? = nil) async throws -> SignUpResult {
    do {
      switch try await client.auth.signUp(email: email, password: password, data: data) {
      case .session(let session): return SignUpResult(status: .signedIn, session: AuthSession(session).sanitized)
      case .user: return SignUpResult(status: .pendingConfirmation, session: nil)
      }
    } catch { throw AuthError.map(error) }
  }

  public func signInWithPassword(email: String, password: String) async throws -> AuthSession {
    do { return AuthSession(try await client.auth.signIn(email: email, password: password)) }
    catch { throw AuthError.map(error) }
  }

  public func signInWithOTP(_ target: OtpTarget, redirectTo: URL? = nil) async throws {
    do {
      switch target {
      case .email(let email): try await client.auth.signInWithOTP(email: email, redirectTo: redirectTo)
      case .phone(let phone): try await client.auth.signInWithOTP(phone: phone)
      }
    } catch { throw AuthError.map(error) }
  }

  public func verifyOTP(_ target: OtpTarget, token: String, kind: OtpKind) async throws -> AuthSession {
    do {
      let response: AuthResponse
      switch target {
      case .email(let email):
        guard let type = EmailOTPType(rawValue: kind.rawValue) else {
          throw AuthError(kind: .configuration, message: "OTP kind '\(kind.rawValue)' does not apply to email")
        }
        response = try await client.auth.verifyOTP(email: email, token: token, type: type)
      case .phone(let phone):
        guard let type = MobileOTPType(rawValue: kind.rawValue) else {
          throw AuthError(kind: .configuration, message: "OTP kind '\(kind.rawValue)' does not apply to phone")
        }
        response = try await client.auth.verifyOTP(phone: phone, token: token, type: type)
      }
      guard case .session(let session) = response else {
        throw AuthError(kind: .emailNotConfirmed, message: "OTP was accepted but did not establish a session")
      }
      return AuthSession(session)
    } catch { throw AuthError.map(error) }
  }

  public func signOut() async throws {
    await oauth.cancel()
    do { try await client.auth.signOut() }
    catch { throw AuthError.map(error) }
  }

  public func refreshSession() async throws -> AuthSession {
    do { return AuthSession(try await client.auth.refreshSession()) }
    catch { throw AuthError.map(error) }
  }

  /// Finish an email link with the same client's PKCE state. The expected
  /// destination must come from trusted app configuration, never the link itself.
  @discardableResult
  public func session(from url: URL, redirectTo: URL? = nil) async throws -> AuthSession {
    guard let target = redirectTo ?? config.oauth.redirectURL,
      OAuthBrowser.matches(url, callback: target, allowUniversalLink: true)
    else {
      throw AuthError(kind: .configuration, message: "Unexpected authentication callback.")
    }
    do { return AuthSession(try await client.auth.session(from: url)) }
    catch { throw AuthError.map(error) }
  }

  public func resetPasswordForEmail(_ email: String, redirectTo: URL? = nil) async throws {
    do { try await client.auth.resetPasswordForEmail(email, redirectTo: redirectTo) }
    catch { throw AuthError.map(error) }
  }

  public func updateUser(email: String? = nil, password: String? = nil, data: [String: AnyJSON]? = nil) async throws -> AuthUser {
    do {
      var attributes = UserAttributes()
      attributes.email = email
      attributes.password = password
      attributes.data = data
      return AuthUser(try await client.auth.update(user: attributes))
    } catch { throw AuthError.map(error) }
  }

  public var authStateChanges: AsyncStream<AuthChangePayload> {
    AsyncStream { continuation in
      let task = Task {
        let listenerID = UUID()
        await eventHub.add(listenerID, continuation: continuation)
        for await change in client.auth.authStateChanges {
          continuation.yield(AuthChangePayload(event: Self.map(change.event), session: change.session.map(AuthSession.init).map(\.sanitized)))
        }
        await eventHub.remove(listenerID)
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }

  @MainActor
  public func startOAuthFlow(provider: String, presentationAnchor: ASPresentationAnchor, scopes: [String]? = nil, redirectTo: URL? = nil) async throws -> AuthSession {
    guard let provider = Provider(rawValue: provider) else {
      throw AuthError(kind: .configuration, message: "unsupported OAuth provider '\(provider)'")
    }
    guard let callback = redirectTo ?? config.oauth.redirectURL, OAuthBrowser.isAppCallback(callback) else {
      throw AuthError(kind: .configuration, message: "OAuth requires an app redirect URL with a registered URL scheme")
    }
    do {
      let browser = OAuthBrowser(anchor: presentationAnchor)
      let session = try await oauth.run(timeout: config.oauth.flowTimeoutSeconds) {
        let url = try self.client.auth.getOAuthSignInURL(
          provider: provider, scopes: scopes?.joined(separator: " "), redirectTo: callback
        )
        let result = try await browser.open(url, callback: callback)
        try Task.checkCancellation()
        return try await self.client.auth.session(from: result)
      }
      return AuthSession(session)
    } catch { throw AuthError.map(error) }
  }

  public func cancelOAuthFlow() async { await oauth.cancel() }

  public func identities() async throws -> [AuthIdentity] {
    do { return try await client.auth.userIdentities().map(AuthIdentity.init) }
    catch { throw AuthError.map(error) }
  }

  @MainActor
  public func linkIdentity(provider: String, presentationAnchor: ASPresentationAnchor, scopes: [String]? = nil, redirectTo: URL? = nil) async throws -> [AuthIdentity] {
    guard let provider = Provider(rawValue: provider) else {
      throw AuthError(kind: .configuration, message: "unsupported OAuth provider '\(provider)'")
    }
    guard let callback = redirectTo ?? config.oauth.redirectURL, OAuthBrowser.isAppCallback(callback) else {
      throw AuthError(kind: .configuration, message: "identity linking requires an app redirect URL with a registered URL scheme")
    }
    do {
      guard let userID = currentUser?.id else {
        throw AuthError(kind: .sessionExpired, message: "Sign in before linking an identity.")
      }
      let browser = OAuthBrowser(anchor: presentationAnchor)
      _ = try await oauth.run(timeout: config.oauth.flowTimeoutSeconds) {
        let flow = try await self.client.auth.getLinkIdentityURL(
          provider: provider, scopes: scopes?.joined(separator: " "), redirectTo: callback
        )
        let result = try await browser.open(flow.url, callback: callback)
        try Task.checkCancellation()
        guard self.currentUser?.id == userID else {
          throw AuthError(kind: .oauthFlowInterrupted, message: "Account changed during linking.")
        }
        let session = try await self.client.auth.session(from: result)
        guard session.user.id.uuidString == userID else {
          try? await self.client.auth.signOut(scope: .local)
          throw AuthError(kind: .oauthFlowInterrupted, message: "Linked account did not match.")
        }
        return session
      }
      let identities = try await identities()
      await eventHub.publish(AuthChangePayload(event: .identitiesChanged, session: currentSession?.sanitized))
      return identities
    } catch { throw AuthError.map(error) }
  }

  public func unlinkIdentity(_ identityID: String) async throws -> [AuthIdentity] {
    do {
      let current = try await client.auth.userIdentities()
      guard let identity = current.first(where: { $0.identityId.uuidString.caseInsensitiveCompare(identityID) == .orderedSame }) else {
        throw AuthError(kind: .configuration, message: "identity '\(identityID)' is not linked to this account")
      }
      try await client.auth.unlinkIdentity(identity)
      let identities = try await identities()
      await eventHub.publish(AuthChangePayload(event: .identitiesChanged, session: currentSession?.sanitized))
      return identities
    } catch { throw AuthError.map(error) }
  }

  private static func map(_ event: Supabase.AuthChangeEvent) -> AuthChangeEvent {
    switch event {
    case .initialSession: .initialSession
    case .signedIn: .signedIn
    case .signedOut: .signedOut
    case .tokenRefreshed: .tokenRefreshed
    case .passwordRecovery: .passwordRecovery
    case .userUpdated: .userUpdated
    default: .userUpdated
    }
  }

  func publish(_ event: AuthChangeEvent) async {
    await eventHub.publish(AuthChangePayload(event: event, session: currentSession?.sanitized))
  }
}

actor OAuthCoordinator {
  private var task: (id: UUID, value: Task<Session, any Error>)?

  func run(timeout: TimeInterval, operation: @escaping @Sendable () async throws -> Session) async throws -> Session {
    guard task == nil else { throw AuthError(kind: .oauthFlowInterrupted, message: "another OAuth flow is already running") }
    let id = UUID()
    let current = Task {
      try await withThrowingTaskGroup(of: Session.self) { group in
        group.addTask { try await operation() }
        group.addTask {
          try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
          throw AuthError(kind: .oauthFlowInterrupted, message: "OAuth flow timed out")
        }
        guard let result = try await group.next() else {
          throw AuthError(kind: .oauthFlowInterrupted, message: "OAuth flow ended without a session")
        }
        group.cancelAll()
        return result
      }
    }
    task = (id, current)
    defer { if task?.id == id { task = nil } }
    return try await withTaskCancellationHandler {
      try await current.value
    } onCancel: {
      current.cancel()
    }
  }

  func cancel() { task?.value.cancel() }
}
