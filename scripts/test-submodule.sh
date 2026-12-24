#!/usr/bin/env bash
# Verify the prepared packages outside the monorepo so workspace links can't
# hide a missing dependency, an invalid export or a second React instance.
set -euo pipefail
app="$(mktemp -d)"
trap 'rm -rf "$app"' EXIT
mkdir -p "$app/vendor/corpora-auth/dist-packages"
cp -R dist-packages/guest-js dist-packages/react "$app/vendor/corpora-auth/dist-packages/"
cd "$app"
cat > package.json <<'JSON'
{
  "private": true,
  "dependencies": {
    "@exegia/corpora-auth": "file:vendor/corpora-auth/dist-packages/guest-js",
    "@exegia/use-auth": "file:vendor/corpora-auth/dist-packages/react",
    "react": "^19.2.8",
    "react-dom": "^19.2.8"
  }
}
JSON
bun install --ignore-scripts
node --input-type=module <<'JS'
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { getSession } from "@exegia/corpora-auth";
import { getSession as webSession } from "@exegia/corpora-auth/web";
import * as hooks from "@exegia/use-auth";
assert.equal(webSession, getSession);
assert.equal(typeof hooks.useSession, "function");
assert.equal(hooks.getSession, getSession);
const fromHooks = createRequire(import.meta.resolve("@exegia/use-auth"));
assert.equal(fromHooks("react"), createRequire(import.meta.url)("react"));
JS
