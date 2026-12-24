//! Supabase authentication for native Rust applications.
//!
//! Build a [`SupabaseAuth`] client with [`AuthBuilder`] inside a Tokio runtime.
//! The client restores the session before returning and owns its refresh task.

pub mod ceremony;
mod client;
pub mod config;
pub mod error;
pub mod models;
pub mod persistence;

// Internal machinery, public for integration tests and advanced embedding.
#[doc(hidden)]
pub mod engine;
#[doc(hidden)]
pub mod oauth;
#[doc(hidden)]
pub mod refresh;
#[doc(hidden)]
pub mod state;

pub use ceremony::{Availability, CeremonyOutcome, CeremonyProvider};
pub use client::{AuthBuilder, SupabaseAuth};
pub use config::{AuthConfig, SessionPersistence, ValidatedConfig};
pub use engine::{OtpKind, OtpTarget};
pub use error::{Error, ErrorKind, Result};
pub use models::{
    AuthChangeEvent, AuthChangePayload, Passkey, PasskeyCapability, PasskeyChallenge,
    PasskeyFlowStatus, PasskeyRegistrationResult, PasskeySignInResult, SanitizedSession, Session,
    SignUpResult, SignUpStatus, User,
};
pub use state::ListenerHandle;

#[cfg(test)]
pub(crate) mod test_fixtures {
    use serde_json::json;

    /// Raw camelCase session JSON as persisted by the stores.
    ///
    /// Its only consumer is `file_store_writes_0600`, which is `#[cfg(unix)]`
    /// (file-mode assertions do not apply on Windows) — so allow it to be dead
    /// there, while keeping dead-code a hard error on unix.
    #[cfg_attr(not(unix), allow(dead_code))]
    pub fn session_json(access_token: &str, expires_in_secs: i64) -> serde_json::Value {
        json!({
            "accessToken": access_token,
            "refreshToken": "refresh-token",
            "expiresAt": (chrono::Utc::now() + chrono::Duration::seconds(expires_in_secs))
                .to_rfc3339(),
            "tokenType": "bearer",
            "user": {
                "id": "00000000-0000-0000-0000-000000000001",
                "email": "user@example.com",
                "phone": null,
                "emailConfirmedAt": null,
                "phoneConfirmedAt": null,
                "lastSignInAt": null,
                "createdAt": chrono::Utc::now().to_rfc3339(),
                "updatedAt": chrono::Utc::now().to_rfc3339(),
                "userMetadata": {},
                "appMetadata": {}
            }
        })
    }
}
