// The §5.8 check, the Worker's side: every sample in schema/samples/valid passes the schema, every one in
// schema/samples/invalid is refused. The game's Rust test reads the same files.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { Validator } from "@cfworker/json-schema";

const dir = new URL("../schema/", import.meta.url);
const read = (p) => JSON.parse(readFileSync(new URL(p, dir), "utf8"));
const batch = new Validator(read("events.schema.json"), "2020-12", false);
const del = new Validator(read("delete.schema.json"), "2020-12", false);

for (const kind of ["valid", "invalid"]) {
  for (const f of readdirSync(new URL(`samples/${kind}/`, dir))) {
    test(`${kind}/${f}`, () => {
      const r = batch.validate(read(`samples/${kind}/${f}`));
      assert.equal(r.valid, kind === "valid", JSON.stringify(r.errors.slice(-3)));
    });
  }
}

test("delete body", () => {
  assert.ok(del.validate({ v: 1, id: "3f2b8c1e-9a4d-4e6f-8b2a-1c3d5e7f9a0b" }).valid);
  assert.ok(!del.validate({ v: 1, id: "3f2b8c1e-9a4d-4e6f-8b2a-1c3d5e7f9a0b", why: "x" }).valid);
});
