# Contributing

Read `AGENTS.md` and the product constraints before starting. Keep changes focused and update `CHANGELOG.md` and `BACKLOG.md` when behavior changes.

Run `./scripts/test.sh` and `./scripts/build-app.sh`. Test domain behavior with injected dates/monotonic timestamps, not sleeps. Platform tests use in-memory SwiftData containers. Never include real activity databases, permission screenshots containing private URLs, credentials, or exports in a commit.

Changes to storage schema need an explicit migration plan and fixtures from the previous version. Changes to browser adapters need live selected-tab/window tests plus denial/revocation checks. Preserve graceful app-level fallback.

Pull requests should describe the concrete user behavior, validation performed, and remaining manual checks. Contributions are licensed under GPL-3.0.

## Before sharing a bug report

Include the macOS version, CPU architecture, Atempo revision and steps using fictional app or domain names. Try to reproduce with `--preview` when possible. Redact usernames, hostnames, file paths, profile names and activity from logs. Never attach a real database or export. Report privacy issues privately to the maintainer before posting details publicly.

## Source archive

Run `./scripts/package-source.sh` after committing changes to generate the source download. Keep web changes in the separate `atempo-landing` repository. Neither Astro nor Node is required to build the macOS app.
