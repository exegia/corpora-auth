# Implementation Plan: Account Linking

**Branch**: `003-account-linking` | **Date**: 2026-07-21 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/003-account-linking/spec.md`

## Technical Context

**Language/Version**: Rust 1.80+ (client commands, REST calls, flow) + TypeScript 5.x / React 19 (bindings + block)

**Primary Dependencies**: existing only — `reqwest` via the engine's `RestClient` (the supabase-lib-rs crate has no identity-linking support, so these are direct GoTrue REST calls like PKCE/verify), existing `oauth.rs` loopback machinery, coss ui primitives, zod. No new dependencies.

**Storage**: none — identities live server-side; the client caches nothing (list is fetched on demand, FR-002/US2 staleness edge case)

**Testing**: `cargo test` + wiremock for the three commands, the authenticated link flow, and error-code mapping; Vitest + Testing Library + axe for the block and `useIdentities` hook; example-app scenarios in quickstart.md; live-stack E2E extension for link/unlink

**Target Platform**: native Rust apps (macOS, Windows, Linux)

**Project Type**: client commands + bindings + UI-kit block + example wiring + docs

**Performance Goals**: identity list renders within one round-trip (no polling; refresh on the change event); link round-trip bounded by the existing `oauth.flowTimeoutSecs`; all operations within the 15 s network budget (SC-003)

**Scale/Scope**: 3 client commands + 1 event, ~2 new error kinds, 3 guest-js bindings + 1 hook, 1 UI block, wiremock + UI test suites, example settings screen, docs

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

`.specify/memory/constitution.md` is still an unratified template — no derivable gates (same status as features 001/002). Defaults all satisfied:

- **Library-first**: client commands + kit block, independently testable; example is a consumer. ✅
- **Test-first**: wiremock contract tests and block tests specified per story before implementation. ✅
- **Simplicity**: no new dependencies; reuses the existing PKCE/loopback flow. ✅
- **Observability**: new failure categories are distinguishable (`identityAlreadyLinked`, `lastSignInMethod`) and mapped to user-facing messages. ✅

**Post-Phase-1 re-check**: design introduces no new projects or dependencies; two new error kinds are additive to the existing taxonomy. No violations; Complexity Tracking empty. *Standing recommendation: `/speckit-constitution`.*

## Project Structure

### Documentation (this feature)

```text
specs/003-account-linking/
├── plan.md              # This file (/speckit-plan command output)
├── research.md          # Phase 0 output (/speckit-plan command)
├── data-model.md        # Phase 1 output (/speckit-plan command)
├── quickstart.md        # Phase 1 output (/speckit-plan command)
├── contracts/           # Phase 1 output (/speckit-plan command)
│   └── identity-api.md  # Commands, event, bindings, block
└── tasks.md             # Phase 2 output (/speckit-tasks command - NOT created by /speckit-plan)
```

### Source Code (repository root)

```text
src/
├── engine.rs            # + RestClient identity calls: list/authorize-url(link)/unlink,
│                        #   PKCE exchange reused; error-code classification additions
├── error.rs             # + ErrorKind::IdentityAlreadyLinked, ErrorKind::LastSignInMethod
│                        #   (+ classify_auth_text entries incl. manual_linking_disabled → Configuration)
├── models.rs            # + Identity model, IdentitiesChangedPayload (or AuthChangeEvent variant)
├── state.rs             # + link-flow state hooks (reuses OAuthInFlight), identities-changed emission
├── oauth.rs             # run_flow generalized: authorize-URL builder injected (sign-in vs link)
└── client.rs           # + Rust-side API for the three operations

guest-js/
├── index.ts             # + getIdentities, linkIdentity, unlinkIdentity, onIdentitiesChanged (via event)
└── types.ts             # + Identity, new AuthErrorKind members

ui/src/
├── hooks/use-identities.ts          # list + refresh-on-event + link/unlink actions
├── blocks/linked-accounts.tsx       # <LinkedAccounts /> settings block
├── blocks/__tests__/linked-accounts.test.tsx
└── hooks/__tests__/use-identities.test.ts

tests/
├── identities.rs        # wiremock: list/link-flow/unlink, error mapping, guardrails
└── e2e_lifecycle.rs     # + identity list smoke on live stack (link needs a real provider — manual)

```

**Structure Decision**: Mirrors feature 001's layering exactly — REST specifics stay inside `engine.rs`'s `RestClient`, state transitions in `state.rs`, thin commands, sanitize-at-the-boundary. The link round-trip generalizes `oauth.rs::run_flow` by injecting the authorize-URL construction instead of duplicating the loopback/PKCE code.

## Complexity Tracking

> No constitution violations to justify — table intentionally empty.
