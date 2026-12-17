#!/usr/bin/env node
// Runs esp-lint on every fixture and checks the rule ids it reports against the
// "-- expect:" line on the fixture's first line. Exit 1 on any difference.
//
//   node run-tests.mjs

import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const lint = path.join(here, "..", "esp-lint.mjs");
const fixtures = path.join(here, "fixtures");
let failed = 0;

for (const name of fs.readdirSync(fixtures).filter((f) => f.endsWith(".lua")).sort()) {
  const file = path.join(fixtures, name);
  const first = fs.readFileSync(file, "utf8").split(/\r?\n/)[0];
  const m = first.match(/^--\s*expect:(.*)$/);
  if (!m) { console.log(`SKIP ${name}: no "-- expect:" line`); continue; }
  const expected = [...new Set(m[1].trim().split(/\s+/).filter(Boolean))].sort();
  let out;
  try {
    out = execFileSync(process.execPath, [lint, "--json", file], { encoding: "utf8" });
  } catch (e) {
    out = e.stdout; // the linter exits 1 when it finds errors
  }
  const got = [...new Set(JSON.parse(out).map((f) => f.id))].sort();
  const missing = expected.filter((id) => !got.includes(id));
  const extra = got.filter((id) => !expected.includes(id));
  if (missing.length || extra.length) {
    failed++;
    console.log(`FAIL ${name}`);
    if (missing.length) console.log(`  missing: ${missing.join(" ")}`);
    if (extra.length) console.log(`  unexpected: ${extra.join(" ")}`);
  } else {
    console.log(`ok   ${name}`);
  }
}

console.log(failed ? `\n${failed} failed` : "\nall passed");
process.exit(failed ? 1 : 0);
