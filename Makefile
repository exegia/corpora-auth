# corpora-auth — repository task runner.
#
#   make                 # list targets
#   make setup           # install everything
#   make build test      # build all artifacts, run all suites
#
SHELL := /bin/bash

REPO_ROOT := $(CURDIR)
SCRIPTS   := $(REPO_ROOT)/scripts
WEB       := $(REPO_ROOT)/examples/web-app

BUN ?= bun

# `--frozen-lockfile` in CI (the workflows set it), a plain install locally.
INSTALL_FLAGS ?=

PKG_BINDINGS := @exegia/corpora-auth
PKG_UI       := @exegia/use-auth
PKG_WEB      := web-app
CRATE        := corpora-auth

export REPO_ROOT SCRIPTS WEB BUN PKG_BINDINGS PKG_UI PKG_WEB CRATE

.DEFAULT_GOAL := help

# ---------------------------------------------------------------- meta

.PHONY: help
help: ## Show this help
	@echo ""
	@echo "  corpora-auth"
	@echo ""
	@awk 'BEGIN {FS = "## "} \
		/^# -+ [a-z]/ { sub(/^# -+ /, ""); printf "\n  \033[1m%s\033[0m\n", $$0; next } \
		/^[a-zA-Z0-9_\\:-]+:.*## / { \
			target = $$1; \
			if (match(target, /[^\\]:/)) target = substr(target, 1, RSTART); \
			gsub(/\\/, "", target); \
			printf "    \033[36m%-20s\033[0m %s\n", target, $$2 }' \
		"$(REPO_ROOT)/Makefile"
	@echo ""
	@echo ""

# ---------------------------------------------------------------- setup

.PHONY: setup
setup: install doctor ## Install dependencies and preflight the toolchain

.PHONY: install
install: ## bun install across the workspace (INSTALL_FLAGS=--frozen-lockfile in CI)
	@cd "$(REPO_ROOT)" && $(BUN) install $(INSTALL_FLAGS)

.PHONY: doctor
doctor: ## Check Bun, Node and Rust
	@$(BUN) --version && node --version && cargo --version

# ---------------------------------------------------------------- run

dev\:web: dev-web ## Run the web example (Bun dev server, hot reload, port 3000)
dev-web: build-ui
	@cd "$(WEB)" && $(BUN) run dev

start\:web: start-web ## Serve the web example in production mode
start-web: build-ui
	@cd "$(WEB)" && $(BUN) run start

# ---------------------------------------------------------------- build

# The `area:thing` names are aliases over plain-named rules. GNU make accepts an
# escaped colon in a target but does not resolve one in a *prerequisite* list, so
# every dependency below is expressed between the plain names.

.PHONY: build
build: build-web build-crate ## Build bindings, hooks and the Rust crate

build\:bindings: build-bindings ## Build @exegia/corpora-auth (tsup, esm+cjs+dts)
build-bindings:
	@cd "$(REPO_ROOT)" && $(BUN) run --filter '$(PKG_BINDINGS)' build

build\:ui: build-ui ## Build @exegia/use-auth into react/dist (needs the bindings' dist)
build-ui: build-bindings
	@cd "$(REPO_ROOT)" && $(BUN) run --filter '$(PKG_UI)' build

build\:crate: build-crate ## Verify the Rust crate packages cleanly for crates.io (cargo publish --dry-run)
build-crate:
	@"$(SCRIPTS)/build-crate.sh"

build\:web: build-web ## Build the web example's frontend bundle
build-web: build-ui
	@cd "$(WEB)" && $(BUN) run build

build\:docker: build-docker ## Build the Linux CI toolchain image (CI publishes it to GHCR)
build-docker:
	@"$(SCRIPTS)/build-docker.sh" --verify

docker\:shell: docker-shell ## Build the image and open a shell in it with the repo mounted
docker-shell:
	@"$(SCRIPTS)/build-docker.sh" --shell

.PHONY: submodule test-submodule
submodule: ## Build private file dependencies for an app using this Git submodule
	@$(BUN) install --frozen-lockfile
	@$(MAKE) --no-print-directory build-ui
	@node scripts/submodule.mjs

test-submodule: submodule ## Install both packages in a clean consumer and load the entry points
	@bash scripts/test-submodule.sh

# ---------------------------------------------------------------- test

.PHONY: test
test: test-rust test-ui ## Run every offline suite on this host (Rust + UI)

test\:rust: test-rust ## cargo test for the auth crate
test-rust:
	@cd "$(REPO_ROOT)" && cargo test

test\:swift: test-swift ## SwiftPM tests for the native Apple client
test-swift:
	@cd "$(REPO_ROOT)/swift" && swift test

test\:bindings: test-bindings ## Run @exegia/corpora-auth's test script
test-bindings:
	@cd "$(REPO_ROOT)" && $(BUN) run --filter '$(PKG_BINDINGS)' test

test\:workspaces: test-workspaces ## Run the `test` script in every workspace package
test-workspaces: build-bindings
	@cd "$(REPO_ROOT)" && $(BUN) run --filter '*' test

# The UI suite imports @exegia/corpora-auth, which resolves through the
# workspace link to guest-js/dist — so the bindings have to be built first. This
# is the same ordering the `check` job in .github/workflows/pr.yml relies on.
test\:ui: test-ui ## vitest for @exegia/use-auth (builds the bindings first)
test-ui: build-bindings
	@cd "$(REPO_ROOT)" && $(BUN) run --filter '$(PKG_UI)' test

test\:e2e: test-e2e ## Full auth lifecycle against the local Supabase stack
test-e2e:
	@set -eu; eval "$$(supabase status -o env | sed 's/^/export /')"; \
	SUPABASE_E2E_URL="$$API_URL" SUPABASE_E2E_KEY="$$ANON_KEY" \
	cargo test --test e2e_lifecycle -- --ignored --nocapture

# ---------------------------------------------------------------- quality

.PHONY: check
check: lint typecheck ## Lint and type-check everything

.PHONY: lint
lint: ## cargo fmt --check + clippy for the Rust library
	@cd "$(REPO_ROOT)" && cargo fmt --check
	@cd "$(REPO_ROOT)" && cargo clippy --all-targets -- -D warnings

.PHONY: fmt
fmt: ## Format the Rust sources
	@cd "$(REPO_ROOT)" && cargo fmt

.PHONY: typecheck
typecheck: typecheck-ui typecheck-web ## tsc --noEmit across the TypeScript packages

# Same ordering `test-ui` needs, and for the same reason: the hooks import
# @exegia/corpora-auth, which resolves through the workspace link to
# guest-js/dist. Without this the whole package type-checks against a module
# that does not exist — every import becomes TS2307 and everything downstream
# of it implicit `any`. Only shows up on a cold tree, which is why `make ci`
# has to be verified after `make clean:build`.
typecheck\:ui: typecheck-ui ## tsc --noEmit for @exegia/use-auth (builds the bindings first)
typecheck-ui: build-bindings
	@cd "$(REPO_ROOT)" && $(BUN) run --filter '$(PKG_UI)' typecheck

# Resolves @exegia/use-auth through react/dist, so the package has to be built first.
typecheck\:web: typecheck-web ## tsc --noEmit for the web example
typecheck-web: build-ui
	@cd "$(REPO_ROOT)" && $(BUN) run --filter '$(PKG_WEB)' typecheck

# ---------------------------------------------------------------- release

# Everything .github/workflows/*.yml does is one of these, so a workflow step is
# always a one-line `make` and always reproducible locally. See .github/WORKFLOW.md
# for the branch flow they implement.
#
#   BUMP=major|minor|patch   which version `release:branch` cuts next
#   VERSION=x.y.z            an explicit version, overriding BUMP
#   RANGE=a..b               commit range for `release:notes`
#   BASE/HEAD/TITLE          the PR `pr:guard` validates
#   BRANCH                   the branch `release:pr` / `release:delete` acts on
BUMP    ?= minor
VERSION ?=
RANGE   ?=
BRANCH  ?=

export BUMP VERSION RANGE BRANCH

.PHONY: ci
ci: install check test build ## Everything CI runs on a pull request

pr\:guard: pr-guard ## Validate a PR's base, branch name and title (env: BASE, HEAD, TITLE)
pr-guard:
	@"$(SCRIPTS)/release.sh" guard

version\:current: version-current ## Print the version the three manifests declare
version-current:
	@"$(SCRIPTS)/version.sh" current

version\:next: version-next ## Print the version after the newest vX.Y.Z tag (env: BUMP)
version-next:
	@"$(SCRIPTS)/version.sh" next "$(BUMP)"

version\:set: version-set ## Write VERSION into both packages and the crate, refresh lockfiles
version-set:
	@"$(SCRIPTS)/version.sh" set "$(VERSION)"

version\:check: version-check ## Fail unless both packages and the crate agree on one version
version-check:
	@"$(SCRIPTS)/version.sh" check

release\:notes: release-notes ## Print a markdown changelog for RANGE (default origin/main..HEAD)
release-notes:
	@"$(SCRIPTS)/release.sh" notes

release\:pr: release-pr ## Open or refresh the draft release PR into main (env: BRANCH)
release-pr:
	@"$(SCRIPTS)/release.sh" pr

release\:branch: release-branch ## Cut release/v<next> from main with the versions bumped
release-branch:
	@"$(SCRIPTS)/release.sh" branch

release\:delete: release-delete ## Delete a remote branch, tolerating one already gone (env: BRANCH)
release-delete:
	@"$(SCRIPTS)/release.sh" delete

release\:tag: release-tag ## Tag v<version> and publish the GitHub Release
release-tag:
	@"$(SCRIPTS)/release.sh" tag

publish\:crate: publish-crate ## Publish corpora-auth to crates.io (skips without a token)
publish-crate:
	@"$(SCRIPTS)/publish.sh" crate

rulesets\:diff: rulesets-diff ## List the rulesets GitHub currently has
rulesets-diff:
	@"$(SCRIPTS)/release.sh" rulesets

rulesets\:apply: rulesets-apply ## Push .github/rulesets/*.json to GitHub (matched by name)
rulesets-apply:
	@"$(SCRIPTS)/release.sh" rulesets --apply

# ---------------------------------------------------------------- supabase

.PHONY: supabase-up
supabase-up: ## Start the local Supabase stack
	@cd "$(REPO_ROOT)" && supabase start

.PHONY: supabase-down
supabase-down: ## Stop the local Supabase stack
	@cd "$(REPO_ROOT)" && supabase stop

.PHONY: supabase-status
supabase-status: ## Show local Supabase service URLs and keys
	@cd "$(REPO_ROOT)" && supabase status

# ---------------------------------------------------------------- clean

.PHONY: clean
clean: ## Remove node_modules, build output, Cargo targets and generated files
	@"$(SCRIPTS)/clean.sh"

clean\:build: clean-build ## Remove build output only, keeping node_modules
clean-build:
	@"$(SCRIPTS)/clean.sh" --keep-deps

clean\:dry: clean-dry ## Show what clean would remove, without removing it
clean-dry:
	@"$(SCRIPTS)/clean.sh" --dry-run

# Declared last so both spellings of every target are covered in one place.
.PHONY: dev\:web start\:web dev-web start-web
.PHONY: build\:bindings build\:ui build\:crate build\:web build\:docker docker\:shell
.PHONY: build-bindings build-ui build-crate build-web build-docker docker-shell
.PHONY: test\:rust test\:bindings test\:workspaces test\:ui test\:e2e
.PHONY: test-rust test-bindings test-workspaces test-ui test-e2e
.PHONY: typecheck\:ui typecheck\:web typecheck-ui typecheck-web
.PHONY: pr\:guard version\:current version\:next version\:set version\:check
.PHONY: pr-guard version-current version-next version-set version-check
.PHONY: release\:notes release\:pr release\:branch release\:delete release\:tag
.PHONY: release-notes release-pr release-branch release-delete release-tag
.PHONY: publish\:crate rulesets\:diff rulesets\:apply
.PHONY: publish-crate rulesets-diff rulesets-apply
.PHONY: clean\:build clean\:dry clean-build clean-dry
