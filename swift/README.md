# Corpora Auth for Swift

`CorporaAuth` is a SwiftPM authentication client for SwiftUI and other Apple app hosts. It wraps Supabase Auth behind the same account and session concepts as the Rust client. The host owns screens and presentation; this package owns the auth client, persistence, refresh and typed models.

Windows desktop apps use the Rust `corpora-auth` client. SwiftUI and Apple's AuthenticationServices APIs are Apple-platform APIs.

## Add the package

Add `corpora-auth/swift` as a local Swift package, or add the `CorporaAuth` product from that directory to your Xcode project. The package pins `supabase-swift` 2.48.0 because that release provides the native passkey API used here.

```swift
import CorporaAuth
import Foundation

let auth = try await AuthBuilder(
  identifier: "co.exegia.corpora",
  config: AuthConfig(
    url: URL(string: "https://YOUR_PROJECT_REF.supabase.co")!,
    publishableKey: "sb_publishable_YOUR_KEY"
  )
).build()
```

Use a stable identifier for your application. The default store uses that identifier to keep sessions separate in Keychain. For local Supabase, use the project URL and publishable/anon key shown by `supabase status`; the usual local URL is `http://127.0.0.1:54321`.

For hosted projects, find the URL and publishable key in **Supabase Dashboard → Project Settings → API Keys**. A publishable key is safe to include in a desktop app when access policies are configured correctly. Never put a `sb_secret_...` key or legacy `service_role` key in the app.

## First sign-in

```swift
let session = try await auth.signInWithPassword(
  email: emailField,
  password: passwordField
)
print("Signed in as \(session.user.email ?? "unknown")")

try await auth.signOut()
```

The client restores a saved session during `build()`, refreshes it through Supabase Auth, and persists changes to Keychain by default. Keep one client alive per account/session namespace and share it across views.

## Observe sign-in state

```swift
Task {
  for await change in auth.authStateChanges {
    switch change.event {
    case .signedIn, .tokenRefreshed:
      showSignedInApp(change.session)
    case .signedOut:
      showSignIn()
    default:
      break
    }
  }
}
```

Cancel the task when the owner view model or app service is discarded. Event payloads contain a `SanitizedSession` and never contain a refresh token.

## Available methods

| Area | Methods |
| --- | --- |
| Setup and session | `AuthBuilder.build()`, `session()`, `user()`, `currentSession`, `currentUser`, `refreshSession()`, `signOut()` |
| Account | `signUp(email:password:data:)`, `signInWithPassword(email:password:)`, `updateUser(email:password:data:)`, `resetPasswordForEmail(_:redirectTo:)` |
| Email and phone OTP | `signInWithOTP(_:redirectTo:)`, `verifyOTP(_:token:kind:)` with `OtpTarget.email` or `.phone` |
| OAuth and identities | `startOAuthFlow(provider:presentationAnchor:scopes:redirectTo:)`, `cancelOAuthFlow()`, `identities()`, `linkIdentity(provider:presentationAnchor:scopes:redirectTo:)`, `unlinkIdentity(_:)` |
| Passkeys | `passkeyCapability()`, `registerPasskey`, `signInWithPasskey`, `listPasskeys`, `renamePasskey`, `deletePasskey`, and two-step challenge/verify methods |

All network methods throw `AuthError`. Its `kind` is one of `invalidCredentials`, `emailAlreadyRegistered`, `emailNotConfirmed`, `otpExpired`, `network`, `configuration`, `sessionExpired`, `oauthFlowInterrupted`, `rateLimited`, `permissionDenied`, `identityAlreadyLinked`, `lastSignInMethod`, `passkeyChallengeExpired`, `passkeyVerificationFailed`, `passkeyUnsupported`, or `unknown`. Keep `message` for logs and developer diagnostics; use app-owned text in UI.

## Email links and password recovery

Set `oauth.redirectURL` to the registered app callback or HTTPS universal link.
When the app receives a sign-in or recovery link, call `try await auth.session(from: url)`
with the same session store used to request the email. If you overrode the destination
for that request, pass the same trusted `redirectTo:` value here. Never derive the
expected destination from the received link. After a successful recovery exchange,
collect the new password and call `try await auth.updateUser(password: newPassword)`.
An in-memory client must stay alive throughout the exchange.

## OAuth and account linking

Configure a redirect URL with a custom app scheme in `Info.plist` and in **Authentication → URL Configuration → Redirect URLs** in Supabase. Pass the active app window as `presentationAnchor` on the main actor. The client opens a native system authentication session and Supabase handles PKCE. `cancelOAuthFlow()` cancels an active sign-in. `linkIdentity` uses the same native provider flow and returns the refreshed identity list.

The Rust client instead opens the system browser and listens on configured loopback ports. That Rust-only callback-port setting is not used by this Swift package.

## Passkeys

Native passkey prompts require iOS 16+ or macOS 13+. Add `webcredentials:YOUR_RP_ID` to the app's Associated Domains entitlement and host an `apple-app-site-association` file for that relying-party domain. Enable passkeys in Supabase Auth. The package keeps Supabase's experimental passkey import inside its own implementation; consumers use the stable `CorporaAuth` methods shown above.

`passkeyCapability()` reports platform API availability, not whether an authenticator is present or project configuration is correct. Handle cancellation as a normal `.cancelled` result. The two-step options/verify methods let a host supply its own authenticator ceremony. Supabase's experimental import is confined to `PasskeyAuth.swift`.

## Storage and tests

Keychain is the default. Set `sessionPersistence` to `.file` for the user's Application Support directory or `.none` for a private in-memory session that lasts only as long as the client. For a host-owned store, implement Supabase's `AuthLocalStorage` and pass it with `AuthBuilder.sessionStore(_:)`. Tests can inject a `URLSession` with a custom `URLProtocol` through `urlSession(_:)`.

Run the package suite with:

```sh
cd corpora-auth/swift
swift test
```

## Rust parity boundaries

Swift covers the Rust client's account, session, email/phone OTP, OAuth, identity and passkey methods. Swift has no Rust `refreshBufferSecs` control: Supabase Swift owns its refresh timing. Swift OAuth uses an app redirect scheme instead of Rust's loopback listener. Native OS passkeys still need signed app/device verification; mocked tests cannot verify Associated Domains, Touch ID, Face ID or iCloud Keychain behavior.
