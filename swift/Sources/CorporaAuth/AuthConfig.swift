import Foundation

public enum SessionPersistence: String, Sendable {
  case keychain
  case file
  case none
}

public struct OAuthConfig: Sendable {
  public var redirectURL: URL?
  public var flowTimeoutSeconds: TimeInterval

  public init(redirectURL: URL? = nil, flowTimeoutSeconds: TimeInterval = 300) {
    self.redirectURL = redirectURL
    self.flowTimeoutSeconds = flowTimeoutSeconds
  }
}

public struct AuthConfig: Sendable {
  public var url: URL
  public var publishableKey: String
  public var sessionPersistence: SessionPersistence
  public var autoRefresh: Bool
  public var oauth: OAuthConfig

  public init(
    url: URL,
    publishableKey: String,
    sessionPersistence: SessionPersistence = .keychain,
    autoRefresh: Bool = true,
    oauth: OAuthConfig = .init()
  ) {
    self.url = url
    self.publishableKey = publishableKey
    self.sessionPersistence = sessionPersistence
    self.autoRefresh = autoRefresh
    self.oauth = oauth
  }

  func validate() throws {
    guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
      let host = url.host, !host.split(separator: ".").isEmpty, url.user == nil, url.password == nil
    else {
      throw AuthError(kind: .configuration, message: "'url' must be an absolute http(s) URL")
    }
    if scheme == "http", !["localhost", "127.0.0.1", "::1", "[::1]"].contains(url.host?.lowercased() ?? "") {
      throw AuthError(kind: .configuration, message: "'url' must use https outside loopback development")
    }
    guard !publishableKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw AuthError(kind: .configuration, message: "missing 'publishableKey'; never use a Supabase secret or service-role key in a desktop app")
    }
    guard oauth.flowTimeoutSeconds.isFinite, oauth.flowTimeoutSeconds > 0, oauth.flowTimeoutSeconds <= 86_400 else {
      throw AuthError(kind: .configuration, message: "'oauth.flowTimeoutSeconds' must be greater than zero and at most one day")
    }
  }
}
