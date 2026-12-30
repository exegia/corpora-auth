import Foundation
import Supabase
import XCTest
@testable import CorporaAuth

final class MockAuthTests: XCTestCase {
  private let accountID = "00000000-0000-0000-0000-000000000001"

  private func mockSignIn() -> URLSession {
    MockAuthURLProtocol.setResponse(
      status: 200,
      body: """
        {
          "access_token":"mock-access",
          "token_type":"bearer",
          "expires_in":3600,
          "expires_at":4102444800,
          "refresh_token":"mock-refresh",
          "user":{
            "id":"\(accountID)",
            "aud":"authenticated",
            "role":"authenticated",
            "email":"reader@example.test",
            "phone":"",
            "created_at":"2025-01-01T00:00:00Z",
            "updated_at":"2025-01-01T00:00:00Z",
            "app_metadata":{},
            "user_metadata":{}
          }
        }
        """
    )

    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MockAuthURLProtocol.self]
    return URLSession(configuration: configuration)
  }

  func testRecoveryLinkExchangesCodeOnlyAtConfiguredDestination() async throws {
    let target = URL(string: "https://app.example.test/recovery")!
    let auth = try await AuthBuilder(
      identifier: "test.recovery",
      config: AuthConfig(url: URL(string: "https://project.supabase.test")!,
                         publishableKey: "test-publishable-key", sessionPersistence: .none,
                         oauth: OAuthConfig(redirectURL: target))
    ).urlSession(mockSignIn()).build()
    MockAuthURLProtocol.setResponse(status: 200, body: "{}")
    try await auth.resetPasswordForEmail("reader@example.test")
    _ = mockSignIn()
    do {
      try await auth.session(from: URL(string: "https://other.example.test/recovery?code=example")!)
      XCTFail("Unexpected callback accepted")
    } catch let error as CorporaAuth.AuthError {
      XCTAssertEqual(error.kind, .configuration)
    }
    XCTAssertNil(MockAuthURLProtocol.lastRequest)
    let session = try await auth.session(from: URL(string: "https://app.example.test/recovery?code=example")!)
    XCTAssertEqual(session.user.id, accountID)
    XCTAssertEqual(auth.currentUser?.id, accountID)
    XCTAssertEqual(MockAuthURLProtocol.lastRequest?.url?.path, "/auth/v1/token")
    XCTAssertEqual(MockAuthURLProtocol.lastRequest?.url?.query, "grant_type=pkce")
  }

  func testEphemeralSessionIsAvailableOnlyToItsClient() async throws {
    let builder = AuthBuilder(
      identifier: "test.ephemeral",
      config: AuthConfig(url: URL(string: "https://project.supabase.test")!,
                         publishableKey: "test-publishable-key", sessionPersistence: .none)
    ).urlSession(mockSignIn())
    let auth = try await builder.build()
    _ = try await auth.signInWithPassword(email: "reader@example.test", password: "mock-password")
    let active = try await auth.session()
    XCTAssertEqual(active?.user.id, accountID)
    let other = try await builder.build()
    XCTAssertNil(other.currentSession)
    MockAuthURLProtocol.setResponse(status: 204, body: "")
    try await auth.signOut()
    XCTAssertNil(auth.currentSession)
    let signedOut = try await auth.session()
    XCTAssertNil(signedOut)
  }

  func testPasswordSignInUsesMockAccountAndPersistsSession() async throws {
    let urlSession = mockSignIn()
    let storage = MemorySessionStore()
    let auth = try await AuthBuilder(
      identifier: "test.desktop",
      config: AuthConfig(url: URL(string: "https://project.supabase.test")!, publishableKey: "test-publishable-key", sessionPersistence: .none)
    )
    .sessionStore(storage)
    .urlSession(urlSession)
    .build()

    let session = try await auth.signInWithPassword(email: "reader@example.test", password: "mock-password")

    XCTAssertEqual(session.user.id, accountID)
    XCTAssertEqual(session.accessToken, "mock-access")
    XCTAssertEqual(session.refreshToken, "mock-refresh")
    XCTAssertEqual(auth.currentSession?.user.email, "reader@example.test")
    XCTAssertFalse(storage.keys.isEmpty, "session wasn't persisted; keys: \(storage.keys)")
    XCTAssertEqual(MockAuthURLProtocol.lastRequest?.url?.path, "/auth/v1/token")
    XCTAssertEqual(URLComponents(url: MockAuthURLProtocol.lastRequest!.url!, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "password")

    let restored = try await AuthBuilder(
      identifier: "test.desktop",
      config: AuthConfig(url: URL(string: "https://project.supabase.test")!, publishableKey: "test-publishable-key", sessionPersistence: .none)
    ).sessionStore(storage).urlSession(urlSession).build()
    XCTAssertEqual(restored.currentSession?.accessToken, "mock-access")
  }

  func testMockGoTrueErrorMapsToInvalidCredentials() async throws {
    MockAuthURLProtocol.setResponse(
      status: 400,
      body: "{\"code\":400,\"error_code\":\"invalid_credentials\",\"msg\":\"Invalid login credentials\"}"
    )
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MockAuthURLProtocol.self]
    let auth = try await AuthBuilder(
      identifier: "test.desktop",
      config: AuthConfig(url: URL(string: "https://project.supabase.test")!, publishableKey: "test-publishable-key", sessionPersistence: .none)
    ).urlSession(URLSession(configuration: configuration)).build()

    do {
      _ = try await auth.signInWithPassword(email: "reader@example.test", password: "wrong")
      XCTFail("expected a typed auth error")
    } catch let error as CorporaAuth.AuthError {
      XCTAssertEqual(error.kind, .invalidCredentials, "message: \(error.message)")
    }
  }
}

final class FileSessionStoreTests: XCTestCase {
  func testWritesOwnerOnlyAndDeletesTheStoredValue() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = try FileSessionStore(directory: directory)
    let value = Data("mock account session".utf8)

    try store.store(key: "session-key", value: value)
    XCTAssertEqual(try store.retrieve(key: "session-key"), value)
    #if !os(Windows)
      let file = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).first)
      let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
      XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
    #endif
    try store.remove(key: "session-key")
    XCTAssertNil(try store.retrieve(key: "session-key"))
  }
}

private final class MemorySessionStore: AuthSessionStore, @unchecked Sendable {
  private let lock = NSLock()
  private var values: [String: Data] = [:]
  var keys: [String] { lock.withLock { Array(values.keys) } }

  func store(key: String, value: Data) throws { lock.withLock { values[key] = value } }
  func retrieve(key: String) throws -> Data? { lock.withLock { values[key] } }
  func remove(key: String) throws { _ = lock.withLock { values.removeValue(forKey: key) } }
}

private final class MockAuthURLProtocol: URLProtocol, @unchecked Sendable {
  private static let lock = NSLock()
  nonisolated(unsafe) private static var status = 200
  nonisolated(unsafe) private static var body = Data()
  nonisolated(unsafe) private static var request: URLRequest?

  static var lastRequest: URLRequest? { lock.withLock { request } }

  static func setResponse(status: Int, body: String) {
    lock.withLock {
      self.status = status
      self.body = Data(body.utf8)
      request = nil
    }
  }

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    let response = Self.lock.withLock { () -> (Int, Data) in
      Self.request = request
      return (Self.status, Self.body)
    }
    let http = HTTPURLResponse(url: request.url!, statusCode: response.0, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
    client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: response.1)
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}
