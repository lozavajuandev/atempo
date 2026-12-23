# Backlog

## Working hours, check in and check out — 2026-12-23

- [x] Hours for each weekday, nights included, and a check in and check out from the menu panel, the window, the keyboard and a small question at the top of the display. Lunch and time AFK stay out of the total. Corrections, workdays added by hand, reports and CSV.
- [x] 147 tests passed, including nights, a clock change, wrong clicks, a time said later than it happened, a forgotten check out, someone who never came back from lunch, asking again later, corrections made while the day goes on, deletion and a history file saved before workdays existed. Type-checked the iPhone targets and built the Mac app.
- [x] Opened a copy of a real history file with the new format: the same 3,638 intervals before and after.
- [x] Drove the real question, panel and break screen offscreen through a day with synthetic clicks: check in, lunch, the hours ending during focus, half an hour more, check out from the break and from the panel. Reviewed every state in light, dark, Spanish and English.
- [ ] On an unlocked display: the question over full-screen apps and with VoiceOver, typing times in Settings, opening the correction from the menu panel, and a real check out forgotten overnight with the Mac asleep.
- [ ] Each Mac keeps its own workdays. Decide whether they should add up like focus does.
- [ ] Decide whether app time should only be recorded between the check in and the check out.

## Away from the keyboard — 2026-12-22

- [x] Lunch once a day, then AFK in the panel, the window, the break screen and the keyboard until the next day. AFK before lunch from the menu beside the button.
- [x] 124 tests passed, including a wrong click, a restart, midnight in a fixed time zone, focus started without saying so, a forgotten lunch and one saved by the previous version. Type-checked the iPhone targets and built the Mac app.
- [x] Drove the real panel and break screen offscreen: the same click goes to lunch and, 45 simulated minutes later, AFK. Then back from the panel, a break turned into AFK and the question when the time came. Reviewed every state in light and dark.
- [ ] On an unlocked display: the AFK item in the lunch menu, the menu bar icon beside the time, and the notification with the screen hidden.
- [ ] Lunch taken without telling the app is still offered. Decide whether it needs a way to say so.

## One account for the suite — 2026-12-22

- [x] Sign in on Mac with the Sielio account through the browser and a loopback address, with the name at the foot of the sidebar and Manage and Sign out under Data. Renamed the device key to “Add up my devices” on Mac and iPhone, without changing saved keys or the protocol.
- [x] 121 tests passed, including strangers at the loopback address, starting over, cancelling, a bad exchange, offline and a session closed elsewhere. Type-checked the iPhone targets and built the Mac app.
- [x] Ran the real code against a local copy of the account service with Chrome: sign up, return, the app listed on the account page, closing it there and noticing it here. Reviewed every state offscreen in light and dark.
- [ ] On an unlocked display: sign in with Google in the installed app, and the keychain prompt after an update.
- [ ] iPhone needs a return address of its own in the account service before it can sign in.
- [ ] Decide whether the account should offer an easier way to carry the device key to another device, without Sielio being able to read it.

## Lunch — 2026-12-22

- [x] Leave for lunch from the menu panel, the window, a break or the keyboard. The session waits, tracking stops and the menu bar shows the time to be back. Asks once when the time passes, and never starts anything by itself.
- [x] 118 tests passed, including restart, sleep, more time once late, which break lunch replaces, a break that becomes lunch, a forgotten lunch and older settings.
- [x] Drove the real panel and break screen through a whole lunch on frames outside the displays: a synthetic click to leave, walking in, sitting, the fire, coming back, resuming, a break turned into lunch, the question when the time came and “Not now”. Reviewed every state offscreen in light and dark.
- [ ] On an unlocked display: a real lunch with the Mac asleep and the password on return, the notification with the screen hidden, the length menu in the panel, VoiceOver and Reduce Motion.
- [ ] Decide whether lunch should appear in reports. It is not recorded today.

## The menu panel as a trip — 2026-12-22

- [x] Mountain across the panel, trail as progress, arrival time on the flag, a flag to pull, the time at any point, and a walker who sits and gets up. States for ready, breath, running, open, paused, break and break next, with tasks, profiles and blocked apps.
- [x] Simplified the hiker to one silhouette with a bright pack, keeping his tested stride. Compared three versions and reviewed the chosen one from 21 to 300 points in both appearances.
- [x] 113 tests passed, including the time of day at any point of a session with pauses, the trail under the pointer and the steps of the flag. Type-checked the iPhone targets and built the Mac app.
- [x] Drove the real panel with synthetic mouse events in a window outside the displays: longer and shorter before starting, only longer once started, pause and resume from the walker. This found the clock flashing another number when the flag was let go, now fixed. Reviewed every state offscreen in light and dark, and the running, ready and nearly finished ones in English.
- [x] Measured an optimized build over five seconds in each state: 6 to 10 % of one core walking, 7.5 % paused and 1 % once the panel is closed.
- [ ] On an unlocked display, from the real menu bar: the pointer changes, hover on the trail, trackpad ticks, the panel’s height when its content changes, Reduce Motion, VoiceOver and its adjustable flag.

## Breaks that take the screen — 2026-12-22

- [x] Breaks start when focus ends and cover every display, with a warning, more minutes, skip, hide and a waiting next session. Three ways for a break to arrive, optional automatic focus, and cycles of 1 to 12 sessions or short breaks only, in the timer, custom settings and profiles.
- [x] Redrew the hiker with a real stride, tested for planted feet, bone lengths and jerks on every slope. Reviewed eight points of the stride, standing, seated and sizes from 21 to 300 points in both appearances.
- [x] 110 tests passed, including cycles, added minutes, a postponed break, sleep during a break, older settings and checkpoints, the breath before focus and samples. Type-checked every iPhone target and built the Mac app.
- [x] Drove the real panels through whole cycles on frames outside the displays: warning, two curtains, one display removed, the waiting session, the long break, five more minutes and automatic focus. This found curtains stuck at zero opacity while the Mac was locked, now fixed. Reviewed offscreen renders in Spanish and English, light and dark, wide and vertical.
- [x] Ran the break twice on an unlocked Mac mini over another app, with a disposable session. The warning left the keyboard alone, the curtain faded in evenly, covered the display, took the keyboard without switching apps and gave the screen back when skipped. This found the next session’s time showing while the screen faded away, now fixed and checked offscreen.
- [ ] On an unlocked display: a whole break to its end, full-screen apps, several real displays, Escape and Return, Reduce Motion, VoiceOver, and real sleep and wake.
- [ ] Decide whether a break should wait during a call or a shared screen. Nothing detects them today, so the break covers them unless it is postponed.
- [ ] Decide whether iPhone should offer breaks. It has none yet.

## Cloudflare sync server — 2026-12-22

- [x] Worker and D1 schema with the existing protocol, one request per sync, 12 devices of 256 KiB, limits per address, 30-day expiry and a yearly cleanup of empty accounts.
- [x] The same contract tests pass on the local Worker and on the Python relay, including simultaneous uploads. The Swift client passed its account tests against both. Checked the scheduled cleanup and the new-account limit with synthetic rows.
- [x] Deployed to `focus-sync.sielio.workers.dev`. The contract and the Swift client’s account tests passed against the public address, and it is now the default server in both apps.
- [x] Security review on 2026-12-23, by the agent in charge and by a second one that saw neither its notes nor its findings. No way was found to read, change or delete someone else’s time, and there are no secrets in the repository. It led to counting IPv6 networks, a ceiling of 1,700 copies that never stops the devices already in, weekly expiry, a cap on what the app reads, the hardened runtime on local builds and honest keychain messages.
- [x] 150 tests passed, and the contract on both servers. The limits, the ceiling, the expiry, the cap on answers and the keychain messages have tests that failed before the change. On a local copy: a database with 80 accounts and 120 copies kept everything after the migration and the version in use kept working with it, 520 new devices racing for 200 places got exactly 200, and 1,700 copies of the largest size take 447 of the 500 MB. Tried the keychain code between two builds in a temporary keychain, a slow answer against the time limit, and the preview against a library that tries to load itself: it entered the old build and not the new one.
- [x] Deployed the reviewed server on 2026-12-23, migration first. The contract passed against the public address and left no accounts or copies behind.
- [ ] Before announcing it: the paid Cloudflare plan with a spending limit, an address of our own, and a decision on key rotation and recovery.

## Session lengths — 2026-12-22

- [x] 25, 30 and 45 minutes, another length from 5 minutes to 3 hours, and open sessions on Mac, the menu panel, the widget, iPhone and the guide.
- [x] 91 tests passed, including restart and pause during an open session, the 12-hour stop, older saved windows, profiles and the widget clock. Type-checked every iPhone target and reviewed offscreen renders with sample data in both languages, large type and dark appearance.
- [ ] On a signed iPhone: blocking for sessions shorter than 15 minutes. Screen Time rejects shorter monitoring, so the schedule starts in the past. Also check that an open session unblocks at the end and after 12 hours.

## Longer days and one total across devices — 2026-12-22

- [x] Daily goal from half an hour to twelve, or no limit, in the guide, Today on Mac and Your day on iPhone. Opt-in automatic adding up through the account, with a shared goal.
- [x] 84 tests passed, including overlaps, older settings and goals, removal of a shared copy, sign-out during a request and a real loopback relay. Built the Mac app and both Dev apps and type-checked every iPhone target.
- [x] Ran the Mac and iPhone interfaces against a temporary relay with sample time. Both showed 2 h 43 min and the iPhone adopted the Mac’s goal. Checked a keychain round trip with a synthetic key. Reviewed small, large type, dark, Spanish and English renders offscreen.
- [ ] On an unlocked display and a signed iPhone: tapping through sign-in, the keychain prompt after a Mac update, network loss, background and midnight.
- [ ] Choose HTTPS hosting for the relay before the iPhone app can use an account outside this Mac. See Account hardening below.

## Sielio Focus on iPhone — 2026-12-21

- [x] Carry the mountain and walker into the timer. Keep the duration, guided start and distraction choices together. Group the report and account under Activity and account.
- [x] Reviewed Catalyst views with sample data in English and Spanish, light and dark appearance, compact height, denied access, app selection, breathing and an active session. Added a Dev launch option for repeating the home preview.
- [x] Passed 80 Mac and shared tests, built the Mac app, checked both mobile variants and built the unsigned device app with FocusMonitor and UsageReport.
- [ ] Check VoiceOver, large type, Reduce Motion and Screen Time authorization, reporting and blocking on a signed physical iPhone.

## Website pauses on Mac — 2026-12-21

- [x] Add independent site and browser choices under Focus. Reuse the foreground Automation query for Safari, Chrome and Dia. Never record activity from a blocking-only check. Suppress checks on breaks and invalidate pending decisions on consent, foreground and timer changes.
- [x] 80 deterministic tests passed, including domain boundaries, preferences, opt-in, exclusion and stale requests. Compiled the three new-tab scripts and reviewed the settings form with sample data.
- [x] Offscreen integration check with a simulated foreground browser and tab responses. Reproduced a stuck pause when AppKit skipped its animation completion. After the fix, a second visit, pause, resume and turning off the list worked without recording activity. The test did not send Apple Events to a real browser.
- [ ] Exercise real Automation grants, denial and revocation in each browser. Verify returning in a new tab, multiple displays and full-screen windows. This is a voluntary pause after navigation. It does not filter network traffic or mute background audio.

## Sielio Focus display name — 2026-12-21

- [x] Update the display name on Mac, widget and iPhone, preserving identifiers, history and settings. All 74 Mac tests passed and the Mac app built locally.
- [x] Mounted the Sielio Focus preview DMG read-only and verified the app and widget names, ad hoc signature, both architectures and Applications link.
- [ ] Verify on a physical iPhone. Obtain Developer ID signing and notarization for a stable release.

## App blocking on Mac — 2026-12-18

- [x] Choose apps in the guide or Settings → Focus. Opening one during a running focus session hides it and shows the pause. It never quits an app. Breaks, paused sessions and the time between sessions leave apps alone.
- [x] Deterministic core tests for when the pause appears, holds and leaves, plus preference, guide and app catalog tests (74 in total).
- [x] Real blocker against a disposable app: hidden without a permission prompt, still running, pause on screen, reopened by pausing the session and hidden again on resume. The activation event was posted by hand because the display was locked.
- [ ] On an unlocked display: opening from the Dock and app switcher, full-screen apps, slow launches, several displays, Return and Escape, Reduce Motion and VoiceOver.
- [x] Use voluntary website pauses via Automation (AT-401).

## Breathing and focus choices in the guide — 2026-12-18

- [x] Primary breath in step one and a four-choice second step on Mac and iPhone. Tests cover breath timing, the route for each choice, consent, clearing a task when the option is turned off, and cancelling or skipping the breath before a Mac session. All 67 tests passed. Built the Mac release, the unsigned iOS app and both Dev apps.
- [x] Captured the full iPhone flow in Mac Catalyst in Spanish light and English dark. Rendered the breathing scene and the Mac guide, timer and menu panel offscreen. The Mac was locked, so the moving scene was checked from logged draw values and fixed frames.
- [ ] Watch the scene live on both platforms. Check Reduce Motion, VoiceOver announcements, large text and iPhone haptics on a device.
- [x] Decide whether Mac should pause distracting apps during focus. Yes: see App blocking on Mac above.

## Local development — 2026-12-18

- [x] Disposable Mac and mobile builds with a Dev menu, repeatable setup, direct access to each step, sample reports on Mac and simulated restrictions on mobile. The regular app can keep running separately.
- [x] All 62 tests passed, including a full Mac reset after a running timer and sample data. Built the regular Mac app, unsigned iOS app, Dev simulator target and both local Dev apps. Relaunch replaced only the Dev processes. Inspected isolated Mac and Catalyst onboarding views and the mobile home screen.
- [ ] Verify the interactive flow in an iOS Simulator once the runtime is installed. The simulator build alone does not verify the OS prompts or actual shielding on a signed iPhone.

## Focus rhythm — 2026-12-18

- [x] Six-step, skippable setup on Mac and iPhone. Review from Focus settings or the idle iPhone screen. Local timer minutes support an optional daily rest prompt.
- [x] 61 tests passed including consent, profile preservation, legacy settings, midnight boundaries, overlapping time and breaks. Built the Mac app, checked all iOS targets and built for a generic unsigned iPhone. Reviewed isolated SwiftUI previews on macOS and Mac Catalyst in both appearances.
- [ ] Test first launch, cancellation, saved choices after relaunch, Dynamic Type, VoiceOver, denial and revocation on a signed iPhone. Verify shields end on time. Work schedules and initial app exclusions remain part of AT-103.

## Accounts and mobile — 2026-12-17

- [x] Optional key-based accounts, encrypted manual sync and rolling seven-day totals. All 58 tests and Mac builds passed on both Macs. A separate synthetic run over SSH produced 35 minutes from two overlapping 25-minute intervals on both devices. The test account was deleted and both server tables verified empty. Reviewed Settings in light and dark with sample data.
- [x] iPhone prototype and two Screen Time extensions. Device SDK checks passed on both Macs. Unsigned generic iOS build verified both embedded extensions. No simulator or physical iPhone run.
- [ ] [Mobile validation](Mobile/README.md) on a signed iPhone, Family Controls distribution approval, local app breakdown, voluntary limits, accessibility review and Android discovery.
- [ ] [Account hardening](Sync/README.md), device revocation, recovery, retention, abuse controls, security review and HTTPS hosting before any public deployment.

## Visual identity — 2026-12-17

- [x] System, Light and Dark themes. Checked a running preview through all three appearances with its desktop panel. Verified the light timer, mountain, menu, settings, olive and widget artwork using fictional data. Older preferences default to System. WidgetKit sync still requires a shared signing team.

- [x] Add a menu-bar-only option and small and medium desktop timers. Verified activation policy changes, 158 × 158 and 338 × 158 panels and removal in a synthetic preview. All 52 tests passed. Both the app and embedded widget built for Apple silicon and Intel.
- [ ] Verify WidgetKit gallery installation, countdown, pauses, reloads and timeline budgets with both targets signed by the same Apple team. The local ad hoc builds have no shared App Group.

- [x] Use the Atempo sunrise in the menu and show a mountain ascent during focus. A constrained SwiftUI host reproduced a 190pt panel for 333pt of content. The panel now requests its full height. A synthetic eight-second session reached the summit and held there for the next break. Verified all 50 tests and local builds on two Macs, plus arm64 and x86_64 in the universal app. Verify the live menu with different display scales.

- [x] Animate only the olive canopy and keep the original artwork as a fallback. Verified playback, loop rollover, inactive pause and player teardown in a local SwiftUI host. Both app bundles contain the same clip. All 47 tests passed and the universal build contains arm64 and x86_64.
- [ ] Check the macOS Reduce Motion switch on a target Mac with the dashboard open.
- [x] Match the bilingual landing page with a sunrise mark, natural tones and a bundled olive landscape. Keep the timer legible and the menu panel compact. No changes to activity collection or timer accounting.
- [x] Verified 47 tests and both local and universal builds. Inspected native views with fictional data, including the running timer at 850 × 620, reports, settings and the menu panel. The in-memory render does not verify system window chrome or live keyboard and VoiceOver behavior.
- [ ] Exercise sidebar focus and keyboard navigation, assistive technologies and live system permissions on the target Macs.

## Open-source preview — 2026-12-17

- [x] Bilingual landing and fictional sample day moved to the separate Astro project `atempo-landing`. Only GPL source packaging remains here. The native interface remains English.
- [x] AT-002 (partial) — browser eligibility now honors app exclusions and invalidates stale results across pauses, inactivity, browser changes and opt-out. 47 automated tests passed (33 core + 14 macOS). Local app and universal build passed, with both arm64 and x86_64 slices. Live Automation and Intel runtime checks remain open.
- [ ] Before publishing, confirm the public owner, use a public-safe author address, review Git history separately from the source ZIP and verify the hosted download.
- [ ] Before offering a binary, complete the manual checks below, including Developer ID, notarization and testing on a clean Mac.
- [ ] Next product milestone — complete AT-002/102 so users can limit collection to work hours. Verify an overnight schedule, idle return and a pause spanning a schedule boundary before introducing the schedule in onboarding.

## V1 implementation

- [x] Initialize Git on main and establish root product/design documentation.
- [ ] Place harness in `.agents` (blocked: workspace explicitly grants read-only access; staged in `agent-harness`).
- [x] Deterministic timer, categories, interval accounting, reports, CSV.
- [x] Foreground/idle/session tracking and Safari/Chrome/Dia adapters.
- [x] SwiftData persistence, recovery checkpoints, errors, export/deletion.
- [x] Native Today, Reports, Settings, onboarding, and menu bar.
- [x] Notifications, launch at login, packaging, Xcode project, CI.
- [x] Rename to Atempo with a custom angular A icon and black/neon-blue brutalist interface.
- [x] Refresh the Dock icon at launch, use the monogram in the menu bar, and regenerate packaged icon assets on every build.
- [x] Automated tests and build validation: 24 core tests + 6 storage/adapter tests pass; release app and universal Xcode build succeed.
- [x] Inspect live native onboarding, Today, Reports, and Settings; confirm foreground collection and preserved history after rebrand.

## Manual release checks

- [ ] Grant/deny/revoke Automation for all three browsers; verify selected tabs/windows.
- [ ] Idle return, sleep/wake, lock/unlock, and fast user switching.
- [ ] Keyboard navigation, VoiceOver, light/dark appearance, notification denial.
- [ ] Controlled live activity reconciles with reports and CSV.
- [ ] Developer ID signing/notarization and Apple silicon/Intel compatibility.

Universal binaries compile for arm64 and x86_64; Intel runtime testing remains unperformed. Public signing/notarization awaits Developer ID credentials. Live permission grants, sleep/user switching, and VoiceOver checks remain release gates.

## Product research and improvement plan — 2026-10-09

- [x] Compare 11 focus/activity products using official sources and review the current code without accessing private activity history.
- [x] Document findings, product tradeoffs, phased improvements, dependencies, and acceptance criteria in [RESEARCH.md](RESEARCH.md) and [ROADMAP.md](ROADMAP.md).

The items below are proposals, not implemented features. Version numbers 0.2/0.3/0.4 are suggested development milestones, not release dates. Existing v1 release gates above remain open.

### Foundations

- [ ] [AT-001](ROADMAP.md#at-001) — Versioned preferences and compatible migration preserving existing choices. P0.
- [ ] [AT-002](ROADMAP.md#at-002) — Central tracking policy, work-schedule boundaries, and asynchronous browser safeguards. P0.
- [ ] [AT-003](ROADMAP.md#at-003) — Versioned persistence/session payloads and range-limited history queries before expanding sessions/reports. P0.
- [ ] [AT-004](ROADMAP.md#at-004) — Accuracy, permissions, accessibility, and release validation for each implementation increment. P0.

### 0.2 proposal — My workday

- [x] [AT-101](ROADMAP.md#at-101) — Real local app icons shared by timeline, rankings, browser settings, and rules. Delivered 2026-10-15 with memory cache, refresh on application lifecycle/activation, and generic fallback.
- [ ] [AT-102](ROADMAP.md#at-102) — Workday editor: weekdays, split/overnight shifts, capture limits, temporary overrides. P1.
- [ ] [AT-103](ROADMAP.md#at-103) — Extend the rhythm guide with work schedules and app exclusions once schedule support lands. P1.
- [ ] [AT-104](ROADMAP.md#at-104) — Searchable app picker and inline category/exclusion editing. P1.
- [ ] [AT-105](ROADMAP.md#at-105) — Organized Settings, Spanish/English localization, keyboard and VoiceOver flows. P1.
- [ ] [AT-106](ROADMAP.md#at-106) — Shared capture status, browser detail availability, and clear metric definitions. P1.

### 0.3 proposal — Intentional sessions

- [ ] [AT-201](ROADMAP.md#at-201) — Optional session intention, lightweight label, and reflection. P1.
- [ ] [AT-202](ROADMAP.md#at-202) — Reusable focus profiles with session snapshots. P1.
- [ ] [AT-203](ROADMAP.md#at-203) — macOS 14-compatible App Intents/Shortcuts for timer and tracking actions. P1.
- [ ] [AT-204](ROADMAP.md#at-204) — Optional floating timer and menu-oriented operation. P2.
- [ ] [AT-205](ROADMAP.md#at-205) — Quiet, configurable break reminders and optional workday summary. P2.

### 0.4 proposal — Reports and data control

- [ ] [AT-301](ROADMAP.md#at-301) — Monthly/custom reports, hourly distribution, and fair period comparisons. P1.
- [ ] [AT-302](ROADMAP.md#at-302) — Voluntary goals and non-workday exceptions with explicit units. P1.
- [ ] [AT-303](ROADMAP.md#at-303) — Explainable local insights and profile-aligned time metrics. P2.
- [ ] [AT-304](ROADMAP.md#at-304) — Manual/offline entries and corrections with separate source/accounting. P2.
- [ ] [AT-305](ROADMAP.md#at-305) — Portable versioned JSON backup/import, conflict preview, and atomic recovery. P1.
- [ ] [AT-306](ROADMAP.md#at-306) — Optional retention policy and clearer local data management. P2.
- [ ] [AT-307](ROADMAP.md#at-307) — User-defined categories and explicit subdomain matching. P2.

### Discovery candidates — no implementation commitment

- [ ] [AT-401](ROADMAP.md#at-401) — Validate native/browser distraction blocking, permissions, and distribution. Native app blocking shipped on 2026-12-18. Website pauses use Automation. Live browser validation is still open.
- [ ] [AT-402](ROADMAP.md#at-402) — Validate opt-in EventKit calendar integration and minimal event storage.
- [ ] [AT-403](ROADMAP.md#at-403) — Investigate additional browsers and per-browser private-mode capabilities.
- [ ] [AT-404](ROADMAP.md#at-404) — Validate count-up/extended sessions and licensed local ambient audio.
- [ ] [AT-405](ROADMAP.md#at-405) — Validate lightweight projects and integration needs; cloud, teams, AI, and automatic updates need separate product decisions.

Recommended implementation start: AT-001 → AT-101 → AT-002/102. Research/documentation does not complete any feature or manual validation ticket.

## Delivered increment — 2026-10-15: analytics and focus profiles

- [x] Local profile CRUD in Settings, dashboard/menu profile selection, immutable profile/timer copies in sessions and checkpoints, and appended profile columns in CSV. The custom timer remains available, and every session starts manually.
- [x] Day/week/month reports with explicit current/previous comparison ranges. Incomplete periods compare equal elapsed time, limited to the shorter period; complete periods compare full calendar intervals. Added daily totals, hourly distribution, focus share, profile totals, and timer-only/uncaptured-time explanations.
- [x] Compatible versioned preferences with missing-field defaults and rejection of corrupt/future data. Reading failure prevents settings overwrite; save failure retains previous in-memory choices.
- [x] Activity fetched only for the required report/comparison/today ranges; interval IDs deduplicated. Report aggregates cached until checkpoints or report/settings changes.
- [x] 44 deterministic tests pass (33 core + 11 storage/preferences), including original 30 tests. Coverage includes profile recovery, legacy JSON, profile CSV escaping, shorter prior months, zero/future ranges, DST repeated/missing hours, exclusions, and cross-boundary sessions.

Roadmap scope remains deliberately partial: AT-001 still needs broader preference validation/migration fixtures; AT-003 still needs versioned persistence envelopes/schema, indexed session-end queries, historical database migration fixtures, and performance profiling. Legacy session candidates must still be decoded to find their end dates. AT-202 still needs aligned-app/site choices; AT-301 still needs custom ranges, filters, and drill-down. AT-303 insights/alignment metrics and goals are not implemented by this increment. These parent tickets remain open.

- [x] `./scripts/test.sh` and `./scripts/build-app.sh` succeed on this Apple silicon Mac; the release bundle is at `dist/Atempo.app` with a local ad hoc signature. Sandbox cache and CoreData notification-registration diagnostics appear during tests; all 44 assertions/tests pass without replacing storage.
- [x] Single-agent native visual review at the default 1080 × 760 window using transient preview frames: Today/profile selector, weekly/monthly Reports, and Settings/profile creation. Empty name disables Save; a valid sample profile saves and appears in the timer selector. Existing black/blue tokens, native controls, typography, and layout are preserved; `DESIGN.md` needed no change. No screenshots were persisted and no web detector was used for SwiftUI.
- [ ] Finish live profile edit/delete and menu-bar flows, hourly/empty-report interaction, minimum-window layout, keyboard/VoiceOver, and controlled real-activity/CSV reconciliation. Profile selection/start/pause was verified in the subsequent simplicity increment below. Existing browser/idle/sleep/Intel/signing release gates remain open.

## Delivered increment — 2026-10-15: fewer clicks and clearer reports

- [x] Shared 24pt local app icons in Today, rankings, browser settings, and app rules. AppKit resolution runs in view tasks with an in-memory cache; application launch/termination and returning to Atempo invalidate the cache. Missing applications use a generic app symbol. Icons keep their original colors and are never persisted with activity.
- [x] Settings groups Focus, Tracking, Apps & sites, and Data. Profile selection and editing are direct; recorded-app categories/exclusions can be changed inline. Added rule search and a native installed-app picker, removing the need to enter application bundle IDs. Advanced data deletion still requires confirmation.
- [x] Timer profiles use one-click buttons; Edit profiles opens the relevant settings pane. Menu panel exposes Today, Reports, Settings, tracking, and Quit directly. Reports has a current-period shortcut, concise comparisons, and disclosures for secondary explanations/history. Removed the timer slogan and reduced countdown size to 88pt.
- [x] Permanent Atempo sunrise menu symbol in ready/running/paused states, with remaining time beside it during a session. Closing the dashboard keeps the menu bar active; opening Atempo again restores the window.
- [x] Stable category colors and stacked daily bars, mint focus marks, cyan hourly bars, colored summaries/rankings, and text legends. Category data comes from AtempoCore and reconciles with the single foreground stream. Updated `DESIGN.md` and its sidecar for the user-requested palette and interaction changes.
- [x] `./scripts/test.sh`: 44 tests pass (33 core + 11 storage/preferences), including category-stack totals across DST and range clipping. `./scripts/build-app.sh` succeeds for the local Apple silicon app. Existing sandbox cache/CoreData notification diagnostics remain non-failing.
- [x] Single-agent native preview review at 1080 × 760: real Dia/Slack/Xcode icons; one-click Learning selection → 45 minutes; start/pause/end; organized Focus and Apps & sites settings; weekly color chart; inline Dia exclusion changes 12h30m to 8h20m and removes its website breakdown; close/reopen restores the dashboard. Transient frames only; no screenshots were saved. Sample state changes were in memory.
- [x] Calculated contrast of new data colors against the dark surface is at least 4.95:1; category labels and dashed focus marks also convey meaning. No web detector was run for native SwiftUI.
- [ ] Manual follow-up: missing/reinstalled/multiple-install app resolution, complete menu-panel interaction in all timer states, native app-picker and browser permission flows, minimum-window/VoiceOver checks, and real-history reconciliation. AT-104/105 remain partial: localization and broader installed-app discovery are still pending. Existing release gates remain open.

