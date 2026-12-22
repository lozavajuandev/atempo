# Atempo agent instructions

Read `agent-harness/README.md`, `PRODUCT.md`, `DESIGN.md`, and `BACKLOG.md` before changing the project.

- Keep the app fully native, local, and compatible with macOS 14+.
- Never persist full URLs, page/window titles, input content, or screenshots.
- Foreground activity is a single stream; website breakdowns must not inflate totals.
- Keep timer and metric behavior in AtempoCore with injected clocks and deterministic tests.
- Update root `CHANGELOG.md` and `BACKLOG.md` with meaningful changes and evidence.
- Run `./scripts/test.sh` and `./scripts/build-app.sh` before handing off implementation changes.
- Do not replace failed storage with an empty database or discard errors silently.
- The opt-in account is the only networking. Do not add telemetry, other accounts, or automatic updates.
- Do not publish, push, or claim signing/notarization without credentials and authorization.

