<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/corpora-dark.svg">
    <img src="docs/images/corpora-light.svg" alt="Corpora" width="320">
  </picture>

# Corpora Auth

</div>

Supabase authentication for Rust, Swift and browser apps. The clients support password and OTP flows, OAuth, session refresh, account linking and passkeys.

| Client | Start here |
| --- | --- |
| `CorporaAuth` | [Add the local Swift package](swift/README.md) for iOS 16+ and macOS 13+ |
| `corpora-auth` | [Build a Rust client](docs/plugin/rust-api.mdx) with Tokio and native session storage |
| `@exegia/corpora-auth` | [Configure the browser client](docs/quickstart.mdx) with Supabase |
| `@exegia/use-auth` | [Use React hooks](react/README.md) for sessions, onboarding, identities and passkeys |

## Installation

[Pin the Git submodule](docs/plugin/installation.mdx) and use a Cargo path or local Bun file dependencies.
The browser packages are private. For an existing Supabase client, call `configureWeb({ client: supabase.auth })` before rendering.

## Development

Run `make setup` and `make ci test-submodule` from the root. To try the [web example](examples/web-app/README.md), configure its local environment and run `make dev:web`.

See [contributor commands](docs/contributing/commands.mdx) and the [release workflow](.github/WORKFLOW.md).

## License

Licensed under either of [Apache License, Version 2.0](./LICENSE-APACHE) or [MIT license](./LICENSE-MIT) at your option.

Unless you explicitly state otherwise, any contribution intentionally submitted for inclusion in this work by you, as defined in the Apache-2.0 license, shall be dual licensed as above, without any additional terms or conditions.
