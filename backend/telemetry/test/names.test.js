import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { text } from "../names.js";

test("src/names.json names every mission in modern-iaf/data (npm run names)", () => {
  assert.equal(readFileSync(new URL("../src/names.json", import.meta.url), "utf8"), text());
});
