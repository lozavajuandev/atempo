# Optional Atempo accounts · development

Atempo works offline. Signing in proves possession of an account key and sends no history. Only **Sync last 7 days** uploads a snapshot. **Refresh** downloads the account's latest snapshots. There is no automatic job.

## Try it on two Macs

1. On the host, run `python3 Sync/relay.py --database "$HOME/atempo-sync.sqlite"`. The standard-library test server binds to 127.0.0.1 on port 8743. Keep that terminal open.
2. On another Mac with SSH access to the host, run `ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:8743:127.0.0.1:8743 user@host`. Replace the SSH destination with your own. Both apps can now use the same loopback address. A separate server on each computer would create separate accounts.
3. In **Settings → Data → Across devices** on the first Mac, select **Create an account…**, save the generated key in a password manager and confirm. Use that key under **Sign in** on the second one. The key cannot be recovered. Treat it like a password. Atempo keeps the signed-in session in memory until sign-out or quit.
4. Select **Sync last 7 days** on each participating device. On the first one, select **Refresh**. Check the totals here and at the bottom of **Reports**. This rolling 168-hour summary is independent of the local report picker. A device can read other snapshots without uploading.
5. **Manage shared data** can remove this device’s copy or delete the entire account. Neither action changes local tracking. If another device still displays a downloaded snapshot, sign out there to clear its memory.

An iPhone needs an HTTPS endpoint it can reach. Loopback on the phone refers to the phone. Do not expose this development server to the internet. The sample has no signup throttling, public-service abuse protection, managed backups, key rotation, revocation of individual credentials or recovery. Production needs these decisions, a security review, TLS, retention controls and an operating plan. Never log request headers, account keys or activities. No public instance is configured.

## Decision and protocol

People want one focus total when a phone and computer overlap. Local-only reports cannot combine devices. iCloud would exclude an independent Android client. A small self-hosted HTTP service gives each platform the same contract while keeping app and site history local. The service uses SQLite from Python 3.9+ and knows only opaque identifiers and ciphertext. No external account provider or third-party SDK is required.

- The account key is 32 random bytes encoded as standard Base64. HKDF-SHA256 uses the UTF-8 salt `atempo-v1`, 32 output bytes and separate UTF-8 info strings `auth`, `metrics`, and `device/<uppercase installation UUID>`. Only the lowercase hex auth derivative goes into the Bearer header. The server indexes its SHA-256 digest. The device derivative gives an opaque lowercase hex path component. Use only a trusted server. A party with the bearer can read ciphertext, replace or delete records.
- POST /v1/account creates a namespace. GET checks access, DELETE removes the account and cascades to all records. PUT /v1/devices/{id} replaces one snapshot, DELETE removes it, and GET /v1/devices returns a JSON map from installation ID to payload. The bearer scopes every query. Repeated uploads replace the same row. The relay limits accounts to 12 snapshots of 512 KiB each.
- A snapshot contains only `active` and `focus` arrays of start/end Unix milliseconds, merged after exclusions. AES-256-GCM uses the metrics derivative, a fresh random nonce and the device path component as authenticated UTF-8 data. The transport body is Base64(nonce || ciphertext || tag). The relay still observes sizes, timing and identifiers. The current protocol does not protect against replay or omission by a malicious server.
- Each client clips both streams to the rolling window and merges each separately. Focus counts running Atempo timer segments, including time away. Mac activity counts eligible foreground intervals. Local **Active focus** measures their intersection and remains distinct. Apple Screen Time, app and website names, labels and individual session IDs never enter this protocol.
- The server retains the last upload until overwritten, explicitly removed or the account is deleted. Seven days is the capture window, not an expiry policy. Resync after changing exclusions or deleting history to replace the server copy. Existing backups and offline copies are separate.

Run `./scripts/test.sh` for a temporary loopback server and synthetic clients, account separation, retry, removal and deletion checks.
