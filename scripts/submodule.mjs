// Give the host app plain file dependencies, without workspace catalogs,
// development tools, or a second installation of React.
import { cpSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";

const read = (dir) => JSON.parse(readFileSync(`${dir}/package.json`, "utf8"));
const bindings = read("guest-js");
const hooks = read("react");

function stage(dir, { name, version, type, license }, fields) {
  const dest = `dist-packages/${dir}`;
  mkdirSync(dest, { recursive: true });
  rmSync(`${dest}/dist`, { recursive: true, force: true });
  cpSync(`${dir}/dist`, `${dest}/dist`, { recursive: true });
  const pkg = { name, version, private: true, type, license, ...fields };
  writeFileSync(`${dest}/package.json`, JSON.stringify(pkg, null, 2) + "\n");
}

stage("guest-js", bindings, {
  main: bindings.main,
  module: bindings.module,
  types: bindings.types,
  exports: bindings.exports,
  dependencies: bindings.dependencies,
});

const dependencies = { ...hooks.dependencies };
delete dependencies[bindings.name];
stage("react", hooks, {
  main: "./dist/index.js",
  types: "./dist/index.d.ts",
  exports: { ".": { types: "./dist/index.d.ts", import: "./dist/index.js" } },
  dependencies,
  peerDependencies: { ...hooks.peerDependencies, [bindings.name]: bindings.version },
});
