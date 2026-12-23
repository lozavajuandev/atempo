// Limits, a full server and the daily cleanup, only in the Cloudflare server. Starts its own: node --test limits.test.mjs
import assert from "node:assert/strict";
import { execFileSync, spawn } from "node:child_process";
import { createHash, randomBytes } from "node:crypto";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { setTimeout as wait } from "node:timers/promises";

const port = 8745, room = 3, day = 86_400;
const folder = mkdtempSync(join(tmpdir(), "focus-sync-"));
const wrangler = (...args) => ["node_modules/wrangler/bin/wrangler.js", ...args, "--persist-to", folder];
const hex = () => randomBytes(32).toString("hex");
const copy = (size = 60) => randomBytes(size).toString("base64");
/** People who already had an account when the server starts: the days since they made it and since their last upload. */
const seeded = { active: [400, 6], away: [400, 9], gone: [400], quiet: [300] };
const token = Object.fromEntries(Object.keys(seeded).map((name) => [name, hex()]));
let server;

/** Cloudflare sets this header itself in production. Only a local server believes ours. */
const status = async (address, token, method, path, body) => {
  const answer = await fetch(`http://127.0.0.1:${port}/v1/${path}`, { method, body, headers: { Authorization: `Bearer ${token}`, "CF-Connecting-IP": address } });
  await answer.arrayBuffer();
  return answer.status;
};
const count = (list, value) => list.filter((one) => one === value).length;
const night = async () => assert.equal((await fetch(`http://127.0.0.1:${port}/__scheduled`)).status, 200);
/** Limits start over every minute. Do not begin right before that. */
const settle = async () => { const left = 60_000 - (Date.now() % 60_000); if (left < 8000) await wait(left + 200); };

before(async () => {
  const run = (...args) => execFileSync(process.execPath, wrangler("d1", ...args, "--local"), { stdio: "ignore" });
  run("migrations", "apply", "focus-sync");
  run("execute", "focus-sync", "--command", Object.entries(seeded).map(([name, [made, uploaded]]) => {
    const id = createHash("sha256").update(token[name]).digest("hex"), ago = (days) => Math.floor(Date.now() / 1000) - days * day;
    return `INSERT INTO accounts VALUES ('${id}', ${ago(made)});`
      + (uploaded ? `INSERT INTO devices VALUES ('${id}', '${hex()}', '${copy()}', ${ago(uploaded)});` : "");
  }).join(" "));
  server = spawn(process.execPath, wrangler("dev", "--ip", "127.0.0.1", "--port", String(port), "--test-scheduled", "--var", `MAX_COPIES:${room}`), { stdio: "ignore" });
  for (let tries = 0; tries < 120; tries++) {
    if (await fetch(`http://127.0.0.1:${port}/`).then(() => true, () => false)) return;
    await wait(250);
  }
  throw new Error("The local server did not start");
});
after(async () => {
  server.kill();
  await new Promise((done) => server.once("exit", done));
  rmSync(folder, { recursive: true, force: true });
});

test("the daily cleanup drops copies from over a week ago and never the key of someone who was away", async () => {
  const from = "192.0.2.9";
  const copies = async (name) => {
    const answer = await fetch(`http://127.0.0.1:${port}/v1/devices`, { headers: { Authorization: `Bearer ${token[name]}`, "CF-Connecting-IP": from } });
    return answer.ok ? Object.keys(await answer.json()).length : answer.status;
  };
  const all = async () => Object.fromEntries(await Promise.all(Object.keys(seeded).map(async (name) => [name, await copies(name)])));
  assert.deepEqual(await all(), { active: 1, away: 1, gone: 0, quiet: 0 });
  // The day after, the account of who was away has no copy left to protect it.
  for (const when of ["first night", "second night"]) {
    await night();
    assert.deepEqual(await all(), { active: 1, away: 0, gone: 401, quiet: 0 }, when);
  }
  for (const name of ["active", "away", "quiet"]) assert.equal(await status(from, token[name], "DELETE", "account"), 204);
});

test("changing address inside one network does not reset its limits", async () => {
  await settle();
  const create = (address) => status(address, hex(), "POST", "account");
  // Sixteen networks of the same customer.
  const first = await Promise.all(Array.from({ length: 16 }, (_, n) => create(`2001:db8:1:${n.toString(16)}::${n + 1}`)));
  assert.deepEqual([count(first, 201), count(first, 429)], [10, 6]);
  assert.equal(await create("2001:db8:1::1"), 429, "The short way to write an address is still the same network");
  assert.equal(await create("2001:db8:2::1"), 201, "Another customer is not affected");
  const old = await Promise.all(Array.from({ length: 12 }, () => create("203.0.113.7")));
  assert.deepEqual([count(old, 201), count(old, 429)], [10, 2]);
  assert.equal(await create("203.0.113.8"), 201);

  const read = await Promise.all(Array.from({ length: 140 }, (_, n) => status(`2001:db8:3:1::${(n + 1).toString(16)}`, hex(), "GET", "account")));
  assert.deepEqual([count(read, 401), count(read, 429)], [120, 20]);
  assert.equal(await status("2001:db8:3:2::1", hex(), "GET", "account"), 401, "The home next door can still read");
});

test("a full server makes newcomers wait and never stops who is already in", async () => {
  await night();
  const [one, two, late] = [hex(), hex(), hex()], [mac, phone, other, tablet] = [hex(), hex(), hex(), hex()];
  const from = "198.51.100.4";
  const put = (token, device, size) => status(from, token, "PUT", `devices/${device}`, copy(size));
  for (const token of [one, two, late]) assert.equal(await status(from, token, "POST", "account"), 201);
  for (const [token, device] of [[one, mac], [one, phone], [two, other]]) assert.equal(await put(token, device), 200);
  assert.equal(await put(late, tablet), 503);
  assert.equal(await put(one, tablet), 503);
  assert.equal(await put(late, other), 503, "Using the name of the last device to come in opens nothing");
  assert.equal(await put(one, mac, 196_000), 200, "A device that is in can still grow to the largest copy");
  assert.equal(await status(from, two, "DELETE", `devices/${other}`), 204);
  assert.equal(await put(two, other), 200, "It had a place, so it can come back");
  assert.equal(await status(from, two, "DELETE", "account"), 204);
  assert.equal(await put(two, other), 401);
  assert.equal(await put(late, tablet), 503);
  await night();
  assert.equal(await put(late, tablet), 200, "A place that is left can be used from the next day");
  assert.equal(await put(one, hex()), 503);
});
