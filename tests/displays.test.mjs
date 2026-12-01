import { strict as assert } from "node:assert";
import { test } from "node:test";
import { readFileSync } from "node:fs";
import ts from "typescript";

const source = readFileSync(
  new URL("../src/displays.ts", import.meta.url),
  "utf8",
);
const module = { exports: {} };
new Function(
  "exports",
  "module",
  ts.transpile(source, { module: ts.ModuleKind.CommonJS }),
)(module.exports, module);
const { parseDisplays } = module.exports;
const display = {
  number: 1,
  id: 1,
  uuid: "sample-display",
  name: "Sample Display",
  primary: true,
  x: 0,
  y: 0,
  width: 1920,
  height: 1080,
  workX: 0,
  workY: 25,
  workWidth: 1920,
  workHeight: 1055,
  pixelWidth: 1920,
  pixelHeight: 1080,
};

test("accepts native display data and an actual empty list", () => {
  assert.deepEqual(parseDisplays(JSON.stringify([display])), [display]);
  assert.deepEqual(parseDisplays("[]"), []);
});

test("invalid bridge JSON and shapes reject in the async loading path", () => {
  for (const raw of [
    "{",
    "null",
    "{}",
    "[null]",
    "[{}]",
    JSON.stringify([{ ...display, width: "1920" }]),
    JSON.stringify([{ ...display, primary: 1 }]),
    JSON.stringify([display]).replace("1920", "1e999"),
  ]) {
    assert.throws(() => parseDisplays(raw));
  }
});
