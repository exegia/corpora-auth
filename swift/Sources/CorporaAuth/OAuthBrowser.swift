import AuthenticationServices
import Foundation

/// Each flow owns its presentation anchor and resumes its caller exactly once,
/// including when the system supplies no callback after cancellation.
@MainActor
final class OAuthBrowser: NSObject, ASWebAuthenticationPresentationContextProviding {
  private let anchor: ASPresentationAnchor
  private var session: ASWebAuthenticationSession?
  private var continuation: CheckedContinuation<URL, any Error>?

  init(anchor: ASPresentationAnchor) {
    self.anchor = anchor
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    anchor
  }

  nonisolated static func isAppCallback(_ url: URL) -> Bool {
    guard let scheme = url.scheme?.lowercased() else { return false }
    return !["http", "https", "file", "data", "javascript"].contains(scheme)
      && url.user == nil && url.password == nil && url.fragment == nil
  }

  nonisolated static func matches(_ result: URL, callback: URL, allowUniversalLink: Bool = false) -> Bool {
    let universal = allowUniversalLink && callback.scheme?.lowercased() == "https" && callback.host != nil
    return (universal || isAppCallback(callback)) && result.scheme?.lowercased() == callback.scheme?.lowercased()
      && result.host?.lowercased() == callback.host?.lowercased()
      && result.port == callback.port && result.path == callback.path
      && result.user == nil && result.password == nil
  }

  func open(_ url: URL, callback: URL) async throws -> URL {
    try await withTaskCancellationHandler {
      try Task.checkCancellation()
      return try await withCheckedThrowingContinuation { continuation in
        self.continuation = continuation
        let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callback.scheme) {
          [weak self] result, _ in
          Task { @MainActor in
            guard let result, Self.matches(result, callback: callback) else {
              self?.interrupt()
              return
            }
            self?.finish(.success(result))
          }
        }
        self.session = session
        session.presentationContextProvider = self
        if !session.start() { interrupt() }
      }
    } onCancel: {
      Task { @MainActor in self.interrupt() }
    }
  }

  private func interrupt() {
    session?.cancel()
    finish(.failure(AuthError(kind: .oauthFlowInterrupted, message: "OAuth was interrupted.")))
  }

  private func finish(_ result: Result<URL, any Error>) {
    let pending = continuation
    continuation = nil
    session = nil
    pending?.resume(with: result)
  }
}
