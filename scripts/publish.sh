#!/usr/bin/env bash
# Optional crates.io step. Frontend consumers pin the Git release.
# shellcheck source=./lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

cd "$REPO_ROOT"

# note <markdown…> — to the job summary when there is one, to stdout always.
note() {
  info "$*"
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then echo "$*" >> "$GITHUB_STEP_SUMMARY"; fi
}

cmd_crate() {
  local name version
  name="$(sed -n 's/^name = "\(.*\)"$/\1/p' Cargo.toml | head -1)"
  version="$(sed -n 's/^version = "\(.*\)"$/\1/p' Cargo.toml | head -1)"

  heading "$name v$version -> crates.io"

  if [ -z "${CARGO_REGISTRY_TOKEN:-}" ]; then
    note "### Crate publish skipped"
    note ""
    note "\`CARGO_REGISTRY_TOKEN\` is not set, so \`$name v$version\` was not published to crates.io."
    note "Add it under **Settings → Secrets and variables → Actions** to start publishing the crate."
    return 0
  fi

  # 200 means this exact version is already there. Any other status (404 for a
  # crate that has never been published, or a transport failure) falls through
  # to cargo, which has the authoritative answer and its own error messages.
  if curl -fsSL -o /dev/null "https://crates.io/api/v1/crates/$name/$version"; then
    note "$name v$version is already on crates.io — skipping"
    return 0
  fi

  # --no-verify: `make build-plugin` (cargo publish --dry-run) already packaged
  # and compiled this exact tree in the `check` job on the release PR.
  cargo publish --no-verify
  ok "published $name v$version"
}

[ "${1:-}" = crate ] || die "usage: publish.sh crate"
cmd_crate
