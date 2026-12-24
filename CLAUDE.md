# Corpora Auth

Use `make help` from the repository root. `make setup` installs the Bun workspace and checks tools. Run `make ci test-submodule` before opening a PR. See [branch and release rules](.github/WORKFLOW.md).

## Ownership

- `src/client.rs` exposes `AuthBuilder` and `SupabaseAuth`. Build inside Tokio and keep the handle alive for refresh.
- `src/state.rs` owns session transitions. Keep persistence, refresh and listener updates consistent. Test races against sign-out and session replacement.
- `src/engine.rs` handles GoTrue requests. `src/oauth.rs` manages the system browser and loopback. `src/ceremony/` provides platform passkey prompts.
- `guest-js/src/web.ts` implements the browser API. Both exports share a single configured client. `react/` supplies headless hooks, and `examples/web-app/` is the runnable example.
- Consumers pin Git revisions. Keep browser manifests private and test the generated file dependencies outside the workspace.

## Local development

Use `make test:rust` and `make test:ui` for focused suites. `make test:e2e` needs a local Supabase stack. Keep credentials out of logs, fixtures and commits.

- Keep Bun 1.5.0 aligned in `package.json` and `docker/Dockerfile`. Bun 1.3.2 left the previous workspace versions in `bun.lock` during a release bump. Run `make version:check` before opening the release PR.
- **Escaped-colon Make targets** (`build\:ui`) work as target names but are silently ignored as _prerequisites_. Every rule is a plain name with the `area:thing` form as an alias; express dependencies between the plain names.
- **macOS ships GNU Make 3.81** — no `.ONESHELL`, and awk has no lazy quantifiers, so `help`-style target parsing needs explicit anchoring rather than `.*?`.
- **`.specify/memory/constitution.md` is an unfilled template.** Not authoritative. Actual design docs per feature live in `specs/00N-*/`.
- **The docs site cannot be published from CI, and GitHub Pages is a dead end.** Mintlify emits no static build on a non-Enterprise plan: `mint export` is Enterprise-gated and produces a Node `serve.js` bundle rather than a static tree, and the static-export REST API 403s below Enterprise. Scraping `mint dev` looks tempting and isn't — every absolute `/_next/…` chunk and RSC payload 404s once Pages serves the site under a subpath. Publishing is the **Mintlify GitHub App**, which watches the deploy branch (`main`) and redeploys on merge with no workflow involved — **not yet connected for this repo**, so nothing is live until someone creates a Mintlify project for `exegia/corpora-auth` (monorepo mode, path `/docs`). The org's one existing deployment, `exegia`, is the Corpora platform docs; repointing it would replace them. `.github/workflows/docs.yml` only gates links; it never publishes.
