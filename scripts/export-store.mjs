import {
  cp,
  lstat,
  mkdir,
  mkdtemp,
  readFile,
  readdir,
  rm,
  writeFile,
} from "node:fs/promises";
import { execFileSync } from "node:child_process";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("../", import.meta.url));
const destination = process.argv[2];
if (!destination)
  throw new Error("Usage: node scripts/export-store.mjs <empty-output-folder>");
const target = path.resolve(destination);
await mkdir(target, { recursive: true });
if ((await readdir(target)).length)
  throw new Error("The Store output folder must be empty.");

// Explicit inputs prevent tests, reports, per-extension licenses, scratch files
// and generated binaries from leaking into the Store submission.
const exactFiles = new Set([
  ".gitignore",
  "assets/icon.png",
  "README.md",
  "CHANGELOG.md",
  "eslint.config.js",
  "tsconfig.json",
  "swift/Package.swift",
  "swift/Package.resolved",
  "scripts/refresh-swift-interface.mjs",
  "package-lock.json",
]);
const tracked = execFileSync("git", ["ls-files", "-z"], { cwd: root })
  .toString()
  .split("\0")
  .filter(Boolean);
const inputs = tracked.filter(
  (file) =>
    exactFiles.has(file) ||
    file.startsWith("src/") ||
    file.startsWith("swift/Sources/") ||
    (file.startsWith("metadata/") && file.endsWith(".png")),
);
for (const relative of inputs) {
  if (!(await lstat(path.join(root, relative))).isFile())
    throw new Error(`Store inputs must be regular files: ${relative}`);
  const output = path.join(target, relative);
  await mkdir(path.dirname(output), { recursive: true });
  await cp(path.join(root, relative), output);
}
const manifest = JSON.parse(
  await readFile(path.join(root, "package.json"), "utf8"),
);
delete manifest.version;
manifest.scripts = Object.fromEntries(
  ["build", "dev", "lint", "fix-lint", "publish", "prebuild", "predev"].map(
    (name) => [name, manifest.scripts[name]],
  ),
);
await writeFile(
  path.join(target, "package.json"),
  JSON.stringify(manifest, null, 2) + "\n",
);
const cache = await mkdtemp(
  path.join(os.tmpdir(), "display-manager-store-cache-"),
);
try {
  execFileSync(
    "npm",
    [
      "install",
      "--package-lock-only",
      "--ignore-scripts",
      "--offline",
      "--no-audit",
      "--no-fund",
      "--cache",
      cache,
    ],
    { cwd: target, stdio: "pipe" },
  );
} finally {
  await rm(cache, { recursive: true, force: true });
}
console.info(`Store sources exported to ${target}`);
