// Sielio Focus relay for Cloudflare Workers and D1. It speaks the protocol in ../README.md and only
// ever sees opaque identifiers and ciphertext. Never log requests, headers, addresses or bodies.
const MAX_BYTES = 256 * 1024;
const MAX_DEVICES = 12;
const DAY = 86400;

const reply = (status, value) => new Response(value === undefined ? null : JSON.stringify(value), {
  status,
  headers: { "Cache-Control": "no-store", "Content-Type": "application/json", "X-Content-Type-Options": "nosniff" },
});
const now = () => Math.floor(Date.now() / 1000);
const digest = async (text) => [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)))]
  .map((byte) => byte.toString(16).padStart(2, "0")).join("");
const allowed = async (limiter, key) => (await limiter.limit({ key })).success;

/** Stop reading as soon as the body is too large, whatever Content-Length claims. */
async function read(request) {
  const declared = request.headers.get("Content-Length") ?? "";
  if (!/^[0-9]{1,7}$/.test(declared) || +declared < 40 || +declared > MAX_BYTES) return { status: 413 };
  const parts = [];
  let size = 0;
  for await (const chunk of request.body ?? []) {
    size += chunk.byteLength;
    if (size > MAX_BYTES) return { status: 413 };
    parts.push(chunk);
  }
  const text = await new Blob(parts).text();
  return size === +declared && /^[a-zA-Z0-9+/]+={0,2}$/.test(text) ? { text } : { status: 400 };
}

async function route(request, env) {
  const url = new URL(request.url);
  if (url.protocol !== "https:" && url.hostname !== "127.0.0.1") return reply(403);
  // Browsers send Origin. The apps never do.
  if (request.headers.has("Origin")) return reply(403);
  const address = request.headers.get("CF-Connecting-IP") ?? "local";
  if (!(await allowed(env.PER_ADDRESS, address))) return reply(429);
  const bearer = /^Bearer ([a-f0-9]{64})$/.exec(request.headers.get("Authorization") ?? "");
  if (!bearer) return reply(401);
  const account = await digest(bearer[1]);
  const { method } = request;
  const db = env.DB;
  const known = () => db.prepare("SELECT 1 AS known FROM accounts WHERE id=?").bind(account);
  const devices = () => db.prepare("SELECT device, payload FROM devices WHERE account=?").bind(account);
  const byDevice = ({ results }) => Object.fromEntries(results.map((row) => [row.device, row.payload]));

  if (url.pathname === "/v1/account") {
    if (method === "POST") {
      if (!(await allowed(env.NEW_ACCOUNTS, address))) return reply(429);
      const { meta } = await db.prepare("INSERT OR IGNORE INTO accounts VALUES (?,?)").bind(account, now()).run();
      return reply(meta.changes ? 201 : 409);
    }
    if (method === "GET") return reply((await known().first()) ? 200 : 401);
    if (method === "DELETE") {
      const [, removed] = await db.batch([
        db.prepare("DELETE FROM devices WHERE account=?").bind(account),
        db.prepare("DELETE FROM accounts WHERE id=?").bind(account),
      ]);
      return reply(removed.meta.changes ? 204 : 401);
    }
    return reply(405);
  }
  if (url.pathname === "/v1/devices") {
    if (method !== "GET") return reply(405);
    const [found, list] = await db.batch([known(), devices()]);
    return found.results.length ? reply(200, byDevice(list)) : reply(401);
  }
  const device = /^\/v1\/devices\/([a-f0-9]{64})$/.exec(url.pathname)?.[1];
  if (!device) return reply(404);
  if (method === "DELETE") {
    const [found] = await db.batch([known(), db.prepare("DELETE FROM devices WHERE account=? AND device=?").bind(account, device)]);
    return reply(found.results.length ? 204 : 401);
  }
  if (method !== "PUT") return reply(405);
  const body = await read(request);
  if (body.status) return reply(body.status);
  // One transaction, so a deleted account never gets a copy back. The answer saves the client a second request.
  const [found, stored, list] = await db.batch([
    known(),
    db.prepare(`INSERT INTO devices SELECT ?1, ?2, ?3, ?4
                WHERE EXISTS (SELECT 1 FROM accounts WHERE id=?1)
                  AND (SELECT COUNT(*) FROM devices WHERE account=?1 AND device<>?2) < ${MAX_DEVICES}
                ON CONFLICT(account, device) DO UPDATE SET payload=excluded.payload, updated=excluded.updated`)
      .bind(account, device, body.text, now()),
    devices(),
  ]);
  if (!found.results.length) return reply(401);
  return stored.meta.changes ? reply(200, byDevice(list)) : reply(409);
}

export default {
  async fetch(request, env) {
    try { return await route(request, env); } catch { return reply(503); }
  },
  /** A copy only describes seven days. Drop it a month after its last upload, and empty accounts after a year. */
  async scheduled(_, env) {
    await env.DB.batch([
      env.DB.prepare("DELETE FROM devices WHERE updated < ?").bind(now() - 30 * DAY),
      env.DB.prepare("DELETE FROM accounts WHERE created < ? AND id NOT IN (SELECT account FROM devices)").bind(now() - 365 * DAY),
    ]);
  },
};
