import { strict as assert } from "node:assert";
import { test } from "node:test";
import {
  mkdtempSync,
  readFileSync,
  readdirSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { execFileSync } from "node:child_process";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

test("Store export keeps runtime sources and build hooks while excluding repository material", () => {
  const output = mkdtempSync(
    path.join(tmpdir(), "display-manager-store-test-"),
  );
  try {
    const script = fileURLToPath(
      new URL("../scripts/export-store.mjs", import.meta.url),
    );
    execFileSync(process.execPath, [script, output], { stdio: "pipe" });
    const manifest = JSON.parse(
      readFileSync(path.join(output, "package.json")),
    );
    const lock = JSON.parse(
      readFileSync(path.join(output, "package-lock.json")),
    );
    assert.equal(manifest.version, undefined);
    assert.equal(lock.version, undefined);
    assert.equal(lock.packages[""].version, undefined);
    assert.deepEqual(lock.packages[""].dependencies, manifest.dependencies);
    assert.equal(manifest.scripts.test, undefined);
    assert.equal(manifest.scripts["test:geometry"], undefined);
    assert.equal(manifest.scripts["export:store"], undefined);
    assert.equal(
      manifest.scripts.prebuild,
      "node scripts/refresh-swift-interface.mjs",
    );
    assert.deepEqual(readdirSync(path.join(output, "scripts")), [
      "refresh-swift-interface.mjs",
    ]);
    for (const file of [
      "tests",
      "LICENSE",
      "ARCHITECTURE.md",
      "VALIDATION.md",
      "REVIEW.md",
      "TESTING.md",
      "DEVELOPMENT.md",
      "node_modules",
      "dist",
      ".github",
    ]) {
      assert.equal(readdirSync(output).includes(file), false, file);
    }
    for (const relative of [
      "src/list-displays.tsx",
      "swift/Sources/DisplayManager/WindowEngine.swift",
    ]) {
      assert.deepEqual(
        readFileSync(path.join(output, relative)),
        readFileSync(new URL(`../${relative}`, import.meta.url)),
      );
    }
    writeFileSync(path.join(output, "preserve.txt"), "existing files");
    assert.throws(() =>
      execFileSync(process.execPath, [script, output], { stdio: "pipe" }),
    );
    assert.equal(
      readFileSync(path.join(output, "preserve.txt"), "utf8"),
      "existing files",
    );
  } finally {
    rmSync(output, { recursive: true, force: true });
  }
});
