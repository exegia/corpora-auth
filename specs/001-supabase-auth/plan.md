# Supabase authentication implementation

See the [feature](spec.md), [data model](data-model.md) and [API contract](contracts/auth-api.md).

## Rust

Use `src/client.rs` for the public API and lifecycle. `src/config.rs` validates host configuration, `src/state.rs` serializes transitions and `src/engine.rs` handles GoTrue. Keep persistence, browser OAuth, native credential prompts and background refresh isolated behind their respective modules.

## Browser

Build `guest-js` and `react` from the same Git revision. Share a single configured Supabase client across the browser exports and hooks. The host supplies UI. Use `examples/web-app` for basic sign-in and the isolated consumer test for dependency resolution.

## Validation

Run `make ci test-submodule` for offline validation and `make test:e2e` against a local stack. Check OS credential prompts in a signed native host.
