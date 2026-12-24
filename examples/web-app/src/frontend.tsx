/**
 * This file is the entry point for the React app, it sets up the root
 * element and renders the App component to the DOM.
 *
 * It is included in `src/index.html`.
 */

import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { configureWeb } from "@exegia/corpora-auth/web";
import { App } from "./App";
import { readSupabaseConfig } from "./supabase-config";

// Configure the client before any hooks run.
// Cached on `import.meta.hot.data` for the same reason the root below is:
// `bun --hot` re-runs this module on every edit, and re-configuring would swap
// the GoTrue client (and its refresh timer) underneath a mounted tree.
if (!import.meta.hot.data.authConfigured) {
  configureWeb(readSupabaseConfig());
  import.meta.hot.data.authConfigured = true;
}

const elem = document.getElementById("root")!;
const app = (
  <StrictMode>
    <App />
  </StrictMode>
);

// https://bun.com/docs/bundler/hot-reloading#import-meta-hot-data
(import.meta.hot.data.root ??= createRoot(elem)).render(app);
