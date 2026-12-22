// Run against either relay: RELAY=http://127.0.0.1:8744 node --test contract.test.mjs
import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import * as http from "node:http";
import * as https from "node:https";
import { test } from "node:test";

const base = process.env.RELAY ?? "http://127.0.0.1:8744";
const hex = () => randomBytes(32).toString("hex");
const copy = (size = 60) => randomBytes(size).toString("base64");
const call = (token, method, path, body, headers = {}) => fetch(`${base}/v1/${path}`, {
  method, body, headers: { ...(token && { Authorization: `Bearer ${token}` }), "Content-Type": "application/octet-stream", ...headers },
});
const status = async (...args) => { const answer = await call(...args); await answer.arrayBuffer(); return answer.status; };

test("accounts are separate and deletion is complete", async () => {
  const [one, two, mac, phone] = [hex(), hex(), hex(), hex()];
  assert.equal(await status(one, "GET", "account"), 401);
  assert.equal(await status(one, "PUT", `devices/${mac}`, copy()), 401);
  assert.equal(await status(one, "POST", "account"), 201);
  assert.equal(await status(one, "POST", "account"), 409);
  assert.equal(await status(two, "POST", "account"), 201);
  const [first, second, newer] = [copy(), copy(), copy()];
  assert.equal(await status(one, "PUT", `devices/${mac}`, first), 200);
  const answer = await call(one, "PUT", `devices/${phone}`, second);
  assert.deepEqual(await answer.json(), { [mac]: first, [phone]: second }, "One request uploads and reads");
  assert.equal(answer.headers.get("cache-control"), "no-store");
  assert.equal(await status(one, "PUT", `devices/${mac}`, newer), 200);
  assert.deepEqual(await (await call(one, "GET", "devices")).json(), { [mac]: newer, [phone]: second });
  assert.deepEqual(await (await call(two, "GET", "devices")).json(), {});
  assert.equal(await status(two, "DELETE", `devices/${mac}`), 204);
  assert.equal(Object.keys(await (await call(one, "GET", "devices")).json()).length, 2);
  assert.equal(await status(one, "DELETE", `devices/${phone}`), 204);
  assert.equal(await status(one, "DELETE", "account"), 204);
  assert.equal(await status(one, "GET", "devices"), 401);
  assert.equal(await status(one, "PUT", `devices/${mac}`, first), 401);
  assert.equal(await status(one, "POST", "account"), 201);
  assert.deepEqual(await (await call(one, "GET", "devices")).json(), {}, "A new account never finds old copies");
  for (const token of [one, two]) await status(token, "DELETE", "account");
});

test("rejects anything outside the protocol", async () => {
  const [token, device] = [hex(), hex()];
  assert.equal(await status(null, "GET", "account"), 401);
  assert.equal(await status("short", "GET", "account"), 401);
  assert.equal(await status(token, "POST", "account", undefined, { Origin: "https://example.com" }), 403);
  assert.equal(await status(token, "POST", "account"), 201);
  assert.equal(await status(token, "PUT", `devices/${device}`, "AAAA"), 413);
  assert.equal(await status(token, "PUT", `devices/${device}`, "é".repeat(40)), 400);
  assert.equal(await status(token, "PUT", `devices/${device}`, copy(400_000)), 413);
  assert.equal(await status(token, "PUT", "devices/abc", copy()), 404);
  assert.equal(await status(token, "GET", "devices/../../etc"), 404);
  const chunked = await new Promise((resolve) => {
    const sent = (base.startsWith("https:") ? https : http).request(`${base}/v1/devices/${device}`, { method: "PUT", headers: { Authorization: `Bearer ${token}`, "Transfer-Encoding": "chunked" } },
      (answer) => { answer.resume(); resolve(answer.statusCode); });
    // A server may hang up instead of reading it all.
    sent.on("error", () => resolve(499));
    sent.end(copy(400_000));
  });
  assert.ok(chunked >= 400, "Hiding the size does not get a large body through");
  assert.deepEqual(await (await call(token, "GET", "devices")).json(), {});
  await status(token, "DELETE", "account");
});

test("keeps at most twelve devices, even at the same time", async () => {
  const token = hex();
  assert.equal(await status(token, "POST", "account"), 201);
  const ids = Array.from({ length: 14 }, hex);
  const answers = await Promise.all(ids.map((id) => status(token, "PUT", `devices/${id}`, copy())));
  assert.deepEqual(answers.sort(), [...Array(12).fill(200), 409, 409]);
  const kept = Object.keys(await (await call(token, "GET", "devices")).json());
  assert.equal(kept.length, 12);
  assert.equal(await status(token, "PUT", `devices/${kept[0]}`, copy()), 200, "A known device can always update");
  await status(token, "DELETE", "account");
});
