# Changelog

All notable changes are recorded here. Dates use YYYY-MM-DD.

## [Unreleased]

### Changed

- 2026-12-22 — Lunch is offered once a day on Mac. After it, the same button, the break screen and ⌘⇧L offer **Go AFK** until the next day, for 5 to 60 minutes. It holds the session like lunch does and asks when the time passes, without the fire. Before lunch, AFK is in the menu beside the button, so stepping out does not use up the day’s lunch. Coming back within ten minutes does not count as lunch. Only the start of the latest lunch is kept, on this Mac.

- 2026-12-22 — The menu bar panel is now the walker’s trip. The mountain fills its width and the trail replaces the progress bar: footprints behind him, or plain marks when app time is not recorded, and the way ahead in dots. The flag past the summit shows the time you arrive. Pull it to add five minutes at a time, or to choose the length before starting. Point at the trail to see the time of day at any point, with pauses left out. Click the walker to pause: he sits on a stone and the flag drops, then he gets up and goes on. **+5 min** does the same as the flag. The panel is now in Spanish and English, and it stops drawing when closed.

- The hiker has a new look everywhere he appears, on Mac, iPhone and the widget: one plain silhouette with a brimmed hat, a pole and a bright pack, the same color as his footprints and the flag. His feet land heel first and stay planted, his knees bend with the slope and he plants the pole with each stride. He is also larger beside the timer.

- A Mac that sleeps during a break now counts that time as rest instead of pausing the break. Focus still pauses. App and site time is not recorded while the break covers the screen.

- The iPhone home screen now shares the guide’s mountain, with a walker that climbs as the timer runs. Choose a duration, start a guided breath or adjust distractions from home. Screen Time and account settings are under Activity and account. The iPhone Dev app accepts `--focus-home` for an in-memory preview.

- The Mac pause now releases the panel even when AppKit skips an animation completion, so a later visit can show the pause again.

- Build Sielio Focus.app for native and universal packages. Keep the original executable and bundle identifiers. The development preview has an ad hoc signature and no notarization.

- Renamed the Mac, widget and iPhone interfaces to Sielio Focus. Existing preferences, activity history, app groups and bundle identifiers keep their original keys.

### Added

- 2026-12-23 — Set your working hours for each day of the week on Mac and check in and out. Turn it on under **Settings → Workday**. When your hours start, a small panel at the top of the display asks if you are starting. When they end, it asks if you are done, or gives you 30 more minutes. It never interrupts focus, and a break offers **Check out** once your hours are over. Said late, it can use the time that was set. The menu panel and Today show how long you have worked, without lunch or time AFK. **Reports** lists every workday, where you can correct times or add one, and **Export CSV** includes them. If you forget to check out, the day ends when the Mac was last used, marked as a guess until you review it. Checking out also ends the session in progress. Workdays stay on this Mac. ⌘⇧I checks in and out.

- 2026-12-22 — Create a Sielio account or sign in from the foot of the sidebar on Mac, for now with Google. It is the same account as in Calendar, optional, and carries only a name and an email. Manage it or sign out under Settings → Data. What was called “Sielio account” is now **Add up my devices**: it keeps its own private key, its saved copies and its server, and the account never sees it.

- 2026-12-22 — Tell Sielio Focus you are going to lunch on Mac, from the menu panel, the main window, a break or ⌘⇧L. Your session waits where it is, nothing is recorded and the screen shows when you plan to be back while the hiker sits by a small fire. Choose 30 minutes to an hour and a half beside the button, or add 15 minutes at any time. When the time passes it asks if you are back, and nothing starts until you say so. Lunch counts as the break it was long enough for. It follows the clock while the Mac sleeps, survives a restart and ends by itself after four hours. It is not saved in your history.

- 2026-12-22 — Breaks on Mac now start by themselves when focus ends and cover every display. The hiker walks in, asks for a rest and sits down while the moon fills, with the time left beside him. A small warning appears 30 seconds before, with one or five more minutes of focus or resting right away. During the break you can go back for five more minutes, skip it, or hide it with Escape. When it ends, the next session waits on the same screen. Choose how breaks arrive, the warning and whether the next focus starts by itself under **Settings → Focus → Breaks**, or keep starting them by hand as before.

- 2026-12-22 — Set your own cycle on Mac: 1 to 12 focus sessions with short breaks and a long one at the end, or short breaks only. Change it with **Adjust** beside the timer, in the custom timer or in each profile. A strip shows the whole cycle to scale. The guide now offers one-minute breaks. Saved settings and profiles keep their lengths and the long break after four sessions.

- 2026-12-22 — A sync server for Cloudflare Workers and D1 in `Sync/cloudflare`, with request limits, expiring copies and no request logs. Uploading now returns the other devices’ copies in the same request. Automatic adding up runs every five minutes instead of every minute, and still runs right after a session or goal changes. Both apps suggest the Sielio server, so signing in only needs the key. Self-hosting stays under **Use another server**.

- 2026-12-22 — Choose each session’s length beside the timer on iPhone and Mac: 25, 30 or 45 minutes, any other length from 5 minutes to 3 hours, or **Open**, which counts up until you finish. The guide, profiles and custom timer offer the same choices. The walker keeps climbing without reaching the summit during an open session. A forgotten one stops after 12 hours. Clocks show hours from 60 minutes on. Saved lengths such as 20 or 60 minutes keep working under **Other**.

- 2026-12-22 — Set aside up to twelve hours of focus a day, or leave the day without a limit. Today’s total is always visible. Adjust it from Today on Mac or from the new Your day page on iPhone. With a Sielio account, turn on **Add up my devices** to combine today’s focus from iPhone and Mac automatically. Overlaps count once and the latest goal applies to every device. It is off by default, stays encrypted and keeps the key in the system keychain. The account screens are now in Spanish and English. Both Dev apps can join a test account with their disposable sessions.

- 2026-12-21 — Sielio Focus can pause selected websites and their subdomains on Mac during focus. Choose browsers independently of tracking. Open a fresh tab or pause the timer and return to the original after a breath.

- 2026-12-18 — Block apps on Mac during focus. Pick them from a searchable grid in the guide or under Settings → Focus. Opening one hides it without quitting it and covers the display with the mountain, the hiker at the session’s current point and an invitation to take one breath. Go back to your task, or pause the session and open the app. Blocking ends with the session and during breaks or pauses. It needs no extra permission. Websites are not blocked. Tracking app time is now its own choice in the guide, shown as footprints on the trail.

- 2026-12-18 — The guide now opens with two slow breaths over a full-screen landscape, then carries the hiker to the next step. The second step asks what would help you focus: one task at a time, apps, calm sessions or timers. Choices appear on the mountain, change real settings and decide which steps follow. Sessions can start with a task note on both platforms. Mac sessions can now start with the 8-second breath that iPhone already had.

- 2026-12-18 — Added separate local development apps for Mac and iPhone. Restart setup, revisit any step and exercise timers without collecting real activity. The mobile Dev scheme runs the same SwiftUI screens in Mac Catalyst or an installed iOS Simulator, with a simulated app picker.
- 2026-12-18 — Mac and iPhone now offer a skippable English and Spanish focus guide. Choose session length, short breaks on Mac or a breathing cue on iPhone, and an optional daily reference. The daily prompt counts local focus time and leaves the timer running. Tracking and Screen Time are opt-in. Existing Mac profiles and completed setup are preserved.

- Optional key-based sign-in and manual encrypted seven-day snapshots. Shared totals merge overlapping intervals across devices. Local app tracking and local report definitions remain unchanged.
- Free iPhone prototype with a guided breath, timer, individual Screen Time authorization, scheduled shields and a private daily usage report. Requires signing and on-device validation.
- 2026-12-17: Atempo follows the system appearance by default. Choose Light or Dark in Settings → Appearance to change the dashboard, reports, menu panel and timers. The moving olive and mountain adapt to the chosen palette.
- 2026-12-17: Settings → Appearance now controls Dock visibility and a draggable desktop timer in two sizes. A WidgetKit extension shares the mountain artwork and uses a local timer snapshot when signed with an App Group.
- 2026-12-17: A hiker now climbs with active focus time on the dashboard and in the menu. Pauses hold the position and Reduce Motion disables the walking cycle. The menu uses the Atempo sunrise and sizes to its controls so profile buttons stay clear of the timer.
- 2026-12-17: A gentle breeze moves the olive leaves in the dashboard timer. The silent loop is bundled with Atempo, pauses when the dashboard is inactive and respects Reduce Motion.
- 2026-12-17: Sunrise app icon and sidebar, warm dark palette, serif headings, lighter countdown and a still olive landscape for focus sessions. Updated Today, menu panel, profiles, onboarding and reports. The local icon generator now produces exact pixel sizes on Retina displays.
- 2026-12-17: The bilingual landing page moved to the independent Astro repository `atempo-landing`. CI and `scripts/package-source.sh` now package only the app source archive.
- 2026-10-15: Real local app icons in activity, app rankings, browser settings, and rules, with a shared memory cache and missing-app fallback. No icon downloads or persistent image data.
- 2026-10-15: Stable report colors by category, stacked daily category bars, mint focus marks, cyan hourly bars, and colored metric/ranking/profile cues. Category chart data reconciles with screen totals.
- 2026-10-15: Local focus profiles in Settings: create, edit, duplicate, delete, and choose a profile in the dashboard/menu timer. Session/checkpoint snapshots retain the original name and timer configuration after profile edits/deletion; CSV appends profile ID/name columns.
- 2026-10-15: Monthly reports, daily/hourly distributions, measured focus share, and per-profile timer/active-focus/completion totals, including timer-only and legacy sessions. Current periods compare equal elapsed durations (capped by the shorter prior period); completed periods compare full calendar periods, with explicit date ranges and missing-capture explanations.
- 2026-10-15: Versioned preference decoding accepts legacy payloads, supplies missing defaults, preserves existing choices, and rejects corrupt/unsupported versions. Fourteen additional deterministic core/storage/preference tests cover profile snapshots, legacy payloads, calendar/DST boundaries, clipping, exclusions, and CSV safety (44 tests total).
- Git repository, agentic harness, product/design documentation, backlog, and acceptance criteria.
- 2026-10-09: Spanish product research comparing 11 focus/activity applications using official sources, Apple documentation, and micro-break evidence; static audit of Atempo's current implementation.
- 2026-10-09: Proposed 0.2/0.3/0.4 improvement roadmap with 27 feature/foundation/discovery tickets, dependencies, migration safeguards, and acceptance criteria. Initial priorities are local app icons, work schedules, and preference-based onboarding. Documentation only; features remain pending.

### Fixed
- 2026-12-23: Security review of adding up devices and the Sielio account. The app stops reading a server that sends more than any real answer and gives each request two minutes in all. Local builds use the hardened runtime, so another program cannot load its own code into the app. When macOS does not let an updated build remove what an earlier one saved in the keychain, turning off **Add up automatically**, disconnecting and signing out now say so. Signing in again explains it too, instead of asking to try again forever.
- 2026-12-23: The Cloudflare sync server counts a whole IPv6 network as one address. When it is full, only new devices wait and the ones already in keep updating. It drops each copy about a week after its last upload instead of a month, and an account goes a year after its last copy, so time away never closes one. The Python relay takes every device of an account at once, where macOS used to refuse some.
- 2026-12-22: Full-screen pauses and breaks always end up opaque. With a locked display AppKit does not advance the fade, which could leave a transparent panel taking clicks.
- 2026-12-17: Stop new tab queries for excluded browsers. Invalidate cached hostnames and outstanding results when capture eligibility changes. Build the local icon under `build/` without overwriting the tracked Xcode asset.
- 2026-10-15: Reopening Atempo after closing its dashboard restores the existing window while keeping menu bar operation active; confirmed in native preview.
- 2026-10-15: Simplified Settings into Focus, Tracking, Apps & sites, and Data. Profiles can be selected/edited directly, app rules can be searched and edited inline, and installed apps can be added with the native app picker instead of typing bundle IDs.
- 2026-10-15: Replaced the menu bar monogram with an always-present alarm-clock symbol. Added direct dashboard/report/settings/tracking actions, one-click timer profile buttons, a current-period shortcut, and shorter report summaries.
- 2026-10-15: Report activity queries load the necessary current/previous/today ranges without loading intervening months; results are deduplicated by interval ID. Legacy sessions are filtered by intersection after decoding candidates. Analytics are cached between checkpoints and report/settings changes.
- 2026-10-15: Unreadable preferences cannot be overwritten through settings changes. Storage retry restores the existing checkpoint before writing when initialization failed. Failed preference writes keep the prior in-memory settings.
- Atempo sets its black/neon-blue icon directly at launch to replace stale Dock icons after rebuilding in place.
- Menu bar uses the Atempo monogram; icon assets regenerate on each build and use a new bundle resource name/build revision.

## [0.1.0] — 2026-10-09

### Added
- Native macOS 14+ application with menu bar controls, Today, Reports, Settings, and first-run onboarding.
- Configurable Pomodoro focus/break sessions, manual transitions, long breaks every four completions, pause/resume, and notifications.
- Automatic foreground app tracking, idle trimming, sleep/session handling, and optional Safari/Chrome/Dia hostname tracking.
- Local SwiftData history and timer recovery, categories/exclusions, daily/weekly metrics, CSV exports, and date-range/all-history deletion.
- Launch at login, GPL-3.0 license, macOS CI, shared Xcode project, reproducible app/universal builds, and signing/notarization scripts.
- 30 automated tests covering timer transitions, activity accounting, calendar boundaries, CSV safety, and SwiftData checkpoint/deletion behavior.

### Changed
- Product name is **Atempo**, with a custom angular A icon and a modern brutalist black/neon-blue visual identity.
- Early development history/preferences remain available after the rebrand.
- Adjacent checkpoint fragments merge in the timeline; website breakdowns do not inflate screen totals.

### Known limitations
- Browser permission grants/revocation, sleep/lock/user switching, VoiceOver, and Intel runtime checks require manual release validation.
- Public artifacts require Developer ID signing/notarization credentials; current local artifacts have ad hoc signatures.
- The workspace prohibits writing `.agents`; the requested harness is staged in `agent-harness/`.

