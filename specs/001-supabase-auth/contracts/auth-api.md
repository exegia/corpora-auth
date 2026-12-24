# Authentication client contract

The [Rust API](../../../docs/plugin/rust-api.mdx) and [browser API](../../../docs/plugin/javascript-api.mdx) implement the authentication lifecycle. The Rust client owns its session store and refresh task. Browser code uses one configured Supabase client. React hooks use that same browser client.

- Follow [configuration](../../../docs/plugin/configuration.mdx) for storage, callback ports and refresh.
- Return structured [errors](../../../docs/plugin/errors.mdx). Supabase authorizes operations on the signed-in account.
- Keep refresh tokens private to the session backend. Use sanitized session data in notifications.
- Deliver Rust notifications to registered listeners. Browser subscriptions forward supported Supabase events.
- For identity linking and passkeys, follow the feature-specific contracts in specs 003 and 004.
