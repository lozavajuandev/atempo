# Adding up devices · development

Atempo works offline. This is separate from the Sielio account of the suite, which only carries a name and an email. Connecting proves possession of a private key and sends no history. In the protocol below, an account is the space that key opens. **Add up automatically** uploads and reads snapshots while the app is open. It is off by default. Without it, **Sync now** uploads and reads once, and **Read only** downloads the account's latest snapshots.

## Try it on two Macs

1. On the host, run `python3 Sync/relay.py --database "$HOME/atempo-sync.sqlite"`. The standard-library test server binds to 127.0.0.1 on port 8743. Keep that terminal open.
2. On another Mac with SSH access to the host, run `ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:8743:127.0.0.1:8743 user@host`. Replace the SSH destination with your own. Both apps can now use the same loopback address. A separate server on each computer would create separate accounts.
3. In **Settings → Data → Add up my devices** on the first Mac, select **Create a key…**, save the generated key in a password manager and confirm. Enter that key and select **Connect** on the second one. The key cannot be recovered. Treat it like a password. Atempo keeps the key in memory until you disconnect or quit, or in the system keychain while **Add up automatically** is on. An ad hoc signed Mac build may ask for keychain permission after each update.
4. Turn on **Add up automatically** on each participating device. Today’s focus and the daily goal then match on all of them. Check the seven-day totals here and at the bottom of **Reports**. This rolling 168-hour summary is independent of the local report picker. A device can read other snapshots without uploading.
5. **Manage shared data** can remove this device’s copy or delete everything shared. Neither action changes local tracking. If another device still displays a downloaded snapshot, disconnect it there to clear its memory.

The Dev apps can join an account too. They share only their disposable sessions and never save the key. Use a separate test account so sample time does not mix with yours.

Both apps start with the Cloudflare server below. For these steps, enter `http://127.0.0.1:8743` under **Use another server**. Loopback on a phone refers to the phone, so an iPhone needs an HTTPS address. Do not expose this development server to the internet. The sample has no signup throttling, public-service abuse protection, managed backups, key rotation, revocation of individual credentials or recovery. Production needs these decisions, a security review, TLS, retention controls and an operating plan. Never log request headers, account keys or activities.

## Cloudflare server

[cloudflare](cloudflare) runs the same protocol on Workers and D1 over HTTPS, for people without their own server. It is open source, so anyone can deploy it to their own account.

- Run it locally with `npm install` and `npm run dev` in that folder. It listens on 127.0.0.1:8744. `npm test` checks the protocol and `RELAY=http://127.0.0.1:8743 npm test` runs the same checks on the Python relay. `SIELIO_RELAY=<address> ./scripts/test.sh` runs the Swift client against a chosen server.
- `https://focus-sync.sielio.workers.dev` is the default server in both apps, on the free plan. To host your own, run `npx wrangler login` and `npx wrangler d1 create focus-sync`, replace the ID in `wrangler.jsonc` and run `npm run deploy`. The ID is not a secret and gives no access. Then enter your address under **Use another server**.
- A new deployment can answer 404 with `error code: 1042` for about a minute while it spreads.
- It accepts 120 requests a minute per address and 10 new accounts, counted at each Cloudflare location. Addresses are used for that count and are not stored by the Worker. Request logs are off. Cloudflare still processes the traffic as the host.
- A copy is deleted 30 days after its last upload. An account without copies is deleted a year after it was created. Copies are limited to 256 KiB each.
- D1 keeps point-in-time recovery for 7 days on the free plan, so deleted ciphertext can remain there for that long.
- Past the free daily limits, requests fail until midnight UTC. Timers and local history keep working.

## Decision and protocol

People want one focus total when a phone and computer overlap. Local-only reports cannot combine devices. iCloud would exclude an independent Android client. A small self-hosted HTTP service gives each platform the same contract while keeping app and site history local. The service uses SQLite from Python 3.9+ and knows only opaque identifiers and ciphertext. No external account provider or third-party SDK is required.

- The account key is 32 random bytes encoded as standard Base64. HKDF-SHA256 uses the UTF-8 salt `atempo-v1`, 32 output bytes and separate UTF-8 info strings `auth`, `metrics`, and `device/<uppercase installation UUID>`. Only the lowercase hex auth derivative goes into the Bearer header. The server indexes its SHA-256 digest. The device derivative gives an opaque lowercase hex path component. Use only a trusted server. A party with the bearer can read ciphertext, replace or delete records.
- POST /v1/account creates a namespace. GET checks access, DELETE removes the account and cascades to all records. PUT /v1/devices/{id} replaces one snapshot and answers with the same map as GET, so one request uploads and reads. An empty 204 from an older server means the client has to GET. DELETE removes it, and GET /v1/devices returns a JSON map from installation ID to payload. The bearer scopes every query. Repeated uploads replace the same row. The relay limits accounts to 12 snapshots of 512 KiB each.
- A snapshot contains `active` and `focus` arrays of start/end Unix milliseconds, merged after exclusions. Two optional fields follow: `goal` with `minutes` (0 for no limit) and `changed` in Unix milliseconds, and `platform` (`mac` or `iphone`). Clients ignore fields and platforms they do not know. The goal with the latest `changed` wins. AES-256-GCM uses the metrics derivative, a fresh random nonce and the device path component as authenticated UTF-8 data. The transport body is Base64(nonce || ciphertext || tag). The relay still observes sizes, timing and identifiers. The current protocol does not protect against replay or omission by a malicious server.
- Each client clips both streams to the rolling window and merges each separately. Focus counts running Atempo timer segments, including time away. Mac activity counts eligible foreground intervals. Local **Active focus** measures their intersection and remains distinct. Apple Screen Time, app and website names, labels and individual session IDs never enter this protocol.
- The Python relay retains the last upload until overwritten, explicitly removed or the account is deleted. Seven days is the capture window, not an expiry policy. Resync after changing exclusions or deleting history to replace the server copy. Existing backups and offline copies are separate.

Run `./scripts/test.sh` for a temporary loopback server and synthetic clients, account separation, retry, removal and deletion checks.
