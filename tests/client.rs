mod common;

use std::sync::Arc;

use common::{stored_session_json, SharedStore};
use corpora_auth::persistence::MemoryStore;
use corpora_auth::{AuthBuilder, AuthConfig, ErrorKind, SessionPersistence};

fn config() -> AuthConfig {
    AuthConfig {
        url: Some("http://127.0.0.1:54321".into()),
        publishable_key: Some("test-key".into()),
        ..Default::default()
    }
}

#[tokio::test]
async fn restores_before_returning_and_stops_refresh_on_drop() {
    let store = Arc::new(MemoryStore::new());
    store.set_raw(stored_session_json("stored", 3600));
    let client = AuthBuilder::new("test.app", config())
        .session_store(SharedStore(store.clone()))
        .build()
        .await
        .unwrap();
    assert_eq!(client.session().await.unwrap().access_token, "stored");
    tokio::task::yield_now().await;
    drop(client);
    tokio::time::timeout(std::time::Duration::from_secs(1), async {
        while Arc::strong_count(&store) != 1 {
            tokio::task::yield_now().await;
        }
    })
    .await
    .expect("refresh task held the store after the client was dropped");
}

#[tokio::test]
async fn validates_storage_scope_before_using_credentials() {
    let result = AuthBuilder::new(" ", config()).build().await;
    assert!(matches!(result, Err(e) if e.kind == ErrorKind::Configuration));
    let file_config = AuthConfig {
        session_persistence: SessionPersistence::File,
        ..config()
    };
    let result = AuthBuilder::new("test.app", file_config)
        .data_dir("relative")
        .build()
        .await;
    assert!(matches!(result, Err(e) if e.kind == ErrorKind::Configuration));
}

#[tokio::test]
async fn ephemeral_client_starts_signed_out() {
    let config = AuthConfig {
        session_persistence: SessionPersistence::None,
        auto_refresh: false,
        ..config()
    };
    let client = AuthBuilder::new("test.app", config).build().await.unwrap();
    assert!(client.session().await.is_none());
}
