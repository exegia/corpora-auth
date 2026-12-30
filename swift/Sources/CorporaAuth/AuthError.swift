import Foundation
import Supabase

public enum AuthErrorKind: String, Codable, Sendable {
  case invalidCredentials
  case emailAlreadyRegistered
  case emailNotConfirmed
  case otpExpired
  case network
  case configuration
  case sessionExpired
  case oauthFlowInterrupted
  case rateLimited
  case permissionDenied
  case identityAlreadyLinked
  case lastSignInMethod
  case passkeyChallengeExpired
  case passkeyVerificationFailed
  case passkeyUnsupported
  case unknown
}

public struct AuthError: Error, Codable, Sendable, LocalizedError, Equatable {
  public let kind: AuthErrorKind
  public let message: String
  public let retryAfterSeconds: UInt64?

  public init(kind: AuthErrorKind, message: String, retryAfterSeconds: UInt64? = nil) {
    self.kind = kind
    self.message = message
    self.retryAfterSeconds = retryAfterSeconds
  }

  public var errorDescription: String? { "\(kind.rawValue): \(message)" }
}

extension AuthError {
  static func map(_ error: any Error) -> AuthError {
    if let error = error as? AuthError { return error }
    if let error = error as? URLError {
      let kind: AuthErrorKind = error.code == .cancelled ? .oauthFlowInterrupted : .network
      return AuthError(kind: kind, message: error.localizedDescription)
    }
    let description: String
    let text: String
    let retryAfterSeconds: UInt64?
    if let error = error as? Supabase.AuthError {
      description = error.message
      var details = "\(error.errorCode.rawValue) \(error.message)"
      if case .api(_, _, _, let response) = error {
        retryAfterSeconds = response.value(forHTTPHeaderField: "Retry-After").flatMap(UInt64.init)
      } else {
        retryAfterSeconds = nil
      }
      if case .api(_, _, let data, _) = error {
        details += " \(String(decoding: data, as: UTF8.self))"
      }
      text = details.lowercased()
    } else {
      description = String(describing: error)
      text = description.lowercased()
      retryAfterSeconds = nil
    }
    let kind: AuthErrorKind
    if text.contains("invalid_credentials") || text.contains("invalid login credentials") || text.contains("invalid_grant") {
      kind = .invalidCredentials
    } else if text.contains("user_already_exists") || text.contains("email_exists") || text.contains("already registered") {
      kind = .emailAlreadyRegistered
    } else if text.contains("email_not_confirmed") || text.contains("email not confirmed") {
      kind = .emailNotConfirmed
    } else if text.contains("otp_expired") || text.contains("otp_disabled") || text.contains("token has expired or is invalid") {
      kind = .otpExpired
    } else if text.contains("identity_already_exists") {
      kind = .identityAlreadyLinked
    } else if text.contains("single_identity_not_deletable") || text.contains("last sign-in") {
      kind = .lastSignInMethod
    } else if text.contains("passkey") && text.contains("expired") {
      kind = .passkeyChallengeExpired
    } else if text.contains("passkey") && (text.contains("credential") || text.contains("webauthn")) {
      kind = .passkeyVerificationFailed
    } else if text.contains("insufficient_aal") || text.contains("no_authorization") || text.contains("not_admin") {
      kind = .permissionDenied
    } else if text.contains("manual_linking_disabled") || text.contains("passkey_disabled") {
      kind = .configuration
    } else if text.contains("rate limit") || text.contains("over_request_rate_limit") || text.contains("over_email_send_rate_limit") {
      kind = .rateLimited
    } else if text.contains("refresh_token") || text.contains("session expired") || text.contains("sessionmissing") || text.contains("session_not_found") {
      kind = .sessionExpired
    } else if text.contains("cancel") || text.contains("oauth") || text.contains("flowstate") {
      kind = .oauthFlowInterrupted
    } else if text.contains("network") || text.contains("urlsession") || text.contains("timed out") || text.contains("offline") {
      kind = .network
    } else {
      kind = .unknown
    }
    return AuthError(kind: kind, message: description, retryAfterSeconds: retryAfterSeconds)
  }
}
