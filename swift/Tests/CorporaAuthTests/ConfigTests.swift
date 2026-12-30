import AuthenticationServices
import XCTest
@testable import CorporaAuth

final class ConfigTests: XCTestCase {
  func testAcceptsHostedHTTPSAndLoopbackHTTP() throws {
    try AuthConfig(url: URL(string: "https://project.supabase.co")!, publishableKey: "sb_publishable_example").validate()
    try AuthConfig(url: URL(string: "http://127.0.0.1:54321")!, publishableKey: "local-anon-key").validate()
  }

  func testOnlyExpectedCallbackCompletesBrowserFlow() {
    let callback = URL(string: "example.reader://auth/callback")!
    XCTAssertTrue(OAuthBrowser.matches(URL(string: "example.reader://auth/callback?code=example")!, callback: callback))
    XCTAssertFalse(OAuthBrowser.matches(URL(string: "example.reader://other/callback")!, callback: callback))
    XCTAssertFalse(OAuthBrowser.matches(URL(string: "example.reader://auth/other")!, callback: callback))
    XCTAssertFalse(OAuthBrowser.isAppCallback(URL(string: "https://example.com")!))
  }

  func testOAuthTimeoutCancelsPendingOperation() async {
    do {
      _ = try await OAuthCoordinator().run(timeout: 0.02) {
        try await Task.sleep(for: .seconds(2))
        throw CancellationError()
      }
      XCTFail("Expected timeout")
    } catch {
      XCTAssertEqual((error as? AuthError)?.kind, .oauthFlowInterrupted)
    }
  }

  func testRejectsEmptyProjectHost() {
    XCTAssertThrowsError(try AuthConfig(url: URL(string: "https://...")!, publishableKey: "key").validate())
  }

  func testPasskeyPromptCancellation() {
    XCTAssertTrue(isPasskeyCancellation(ASAuthorizationError(.canceled)))
    XCTAssertTrue(isPasskeyCancellation(CancellationError()))
    XCTAssertFalse(isPasskeyCancellation(ASAuthorizationError(.failed)))
  }

  func testRejectsInsecureRemoteURL() {
    XCTAssertThrowsError(try AuthConfig(url: URL(string: "http://example.com")!, publishableKey: "key").validate())
  }

  func testRejectsMissingPublishableKey() {
    XCTAssertThrowsError(try AuthConfig(url: URL(string: "https://project.supabase.co")!, publishableKey: "  ").validate())
  }

  func testURLLoadingErrorsUseTypedCodes() {
    XCTAssertEqual(AuthError.map(URLError(.cannotFindHost)).kind, .network)
    let offline = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
    XCTAssertEqual(AuthError.map(offline).kind, .network)
    XCTAssertEqual(AuthError.map(URLError(.cancelled)).kind, .oauthFlowInterrupted)
  }

  func testErrorClassificationKeepsInvalidCredentialsTyped() {
    let error = AuthError.map(NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "invalid_credentials"]))
    XCTAssertEqual(error.kind, .invalidCredentials)
  }
}
