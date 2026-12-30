import Foundation
import Supabase

public struct AuthUser: Sendable, Equatable {
  public let id: String
  public let email: String?
  public let phone: String?
  public let emailConfirmedAt: Date?
  public let phoneConfirmedAt: Date?
  public let lastSignInAt: Date?
  public let createdAt: Date?
  public let updatedAt: Date?
  public let userMetadata: [String: AnyJSON]
  public let appMetadata: [String: AnyJSON]

  init(_ user: User) {
    id = user.id.uuidString
    email = user.email
    phone = user.phone
    emailConfirmedAt = user.emailConfirmedAt
    phoneConfirmedAt = user.phoneConfirmedAt
    lastSignInAt = user.lastSignInAt
    createdAt = user.createdAt
    updatedAt = user.updatedAt
    userMetadata = user.userMetadata
    appMetadata = user.appMetadata
  }
}

public struct AuthSession: Sendable, Equatable {
  public let accessToken: String
  public let refreshToken: String
  public let expiresAt: Date
  public let tokenType: String
  public let user: AuthUser

  init(_ session: Session) {
    accessToken = session.accessToken
    refreshToken = session.refreshToken
    expiresAt = Date(timeIntervalSince1970: session.expiresAt)
    tokenType = session.tokenType
    user = AuthUser(session.user)
  }

  public var sanitized: SanitizedSession {
    SanitizedSession(accessToken: accessToken, expiresAt: expiresAt, tokenType: tokenType, user: user)
  }
}

public struct SanitizedSession: Sendable, Equatable {
  public let accessToken: String
  public let expiresAt: Date
  public let tokenType: String
  public let user: AuthUser
}

public enum AuthChangeEvent: String, Sendable {
  case initialSession = "INITIAL_SESSION"
  case signedIn = "SIGNED_IN"
  case signedOut = "SIGNED_OUT"
  case tokenRefreshed = "TOKEN_REFRESHED"
  case passwordRecovery = "PASSWORD_RECOVERY"
  case userUpdated = "USER_UPDATED"
  case identitiesChanged = "IDENTITIES_CHANGED"
  case passkeysChanged = "PASSKEYS_CHANGED"
}

public struct AuthChangePayload: Sendable, Equatable {
  public let event: AuthChangeEvent
  public let session: SanitizedSession?
}

public enum SignUpStatus: Sendable { case signedIn, pendingConfirmation }
public struct SignUpResult: Sendable {
  public let status: SignUpStatus
  public let session: SanitizedSession?
}

public enum OtpTarget: Sendable, Equatable {
  case email(String)
  case phone(String)
}

public enum OtpKind: String, Sendable {
  case signup
  case invite
  case magiclink
  case recovery
  case emailChange = "email_change"
  case email
  case sms
  case phoneChange = "phone_change"
}

public struct AuthIdentity: Sendable, Equatable, Identifiable {
  public var id: String { identityID }
  public let identityID: String
  public let providerSubject: String
  public let provider: String
  public let email: String?
  public let createdAt: Date?
  public let lastSignInAt: Date?

  init(_ identity: UserIdentity) {
    identityID = identity.identityId.uuidString
    providerSubject = identity.id
    provider = identity.provider
    email = identity.identityData?["email"]?.stringValue
    createdAt = identity.createdAt
    lastSignInAt = identity.lastSignInAt
  }
}

public struct Passkey: Sendable, Equatable, Identifiable {
  public let id: String
  public let friendlyName: String?
  public let createdAt: Date
  public let lastUsedAt: Date?

}

public struct PasskeyCapability: Sendable, Equatable {
  public let usable: Bool
  public let reason: String?
}

public struct PasskeyChallenge: Sendable {
  public let challengeID: String
  public let options: AnyJSON
  public let expiresAt: Date
}

public enum PasskeyFlowStatus: Sendable { case completed, cancelled }
public struct PasskeyRegistrationResult: Sendable {
  public let status: PasskeyFlowStatus
  public let passkey: Passkey?
}
public struct PasskeySignInResult: Sendable {
  public let status: PasskeyFlowStatus
  public let session: SanitizedSession?
}
