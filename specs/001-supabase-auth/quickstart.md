# Validate Supabase authentication

1. Run `make setup` followed by `make ci test-submodule`.
2. Start a local Supabase stack with `make supabase-up` and run `make test:e2e`.
3. Configure [the browser example](../../examples/web-app/README.md) and run `make dev:web`. Exercise sign-in, reload, session restore and sign-out.
4. In a native host, [construct the client](../../docs/plugin/rust-api.mdx) and test persistence across restart, expiry, cancellation and account changes.

See the [API contract](contracts/auth-api.md) and [provider prerequisites](../../docs/plugin/provider-setup.mdx).
