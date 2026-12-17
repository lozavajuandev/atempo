# Agentic harness

This directory holds the requested `.agents` harness. The current workspace grants only read access to `.agents`; writes were rejected by the sandbox. When permissions allow, move this directory to `.agents` and update the reference in root `AGENTS.md`.

## Work cycle

1. Inspect current code and backlog; choose a bounded task with acceptance criteria.
2. Implement within the native macOS and local privacy constraints.
3. Run relevant deterministic tests, `./scripts/test.sh`, and `./scripts/build-app.sh`.
4. Update `CHANGELOG.md` and `BACKLOG.md` with changes, evidence, and limitations.
5. Review the diff and commit a coherent change. Never commit private activity data.

## Responsibility map

- Core: clocks, Pomodoro transitions, interval accounting, categories, calendar metrics, CSV.
- Platform: AppKit, idle/session events, browser Apple Events, SwiftData, notifications, login item.
- Interface: Today, Reports, Settings, onboarding, menu bar, accessibility.
- Release: build/package scripts, CI, documentation, signing instructions.

Single-agent workflow by default. Delegate only when requested. Never mark an unperformed manual check complete.

