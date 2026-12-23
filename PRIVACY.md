# Privacy

Atempo works offline without an account. The Sielio account and adding up devices are optional, separate, and the only parts that use the network. There is no telemetry, crash uploader or analytics SDK.

## Setting a rhythm

The guide starts in timer-only mode on a new installation. Skipping discards the draft. Session preferences and the daily focus goal stay on the device unless you turn on automatic adding up in an account. Progress uses existing local timer intervals. Trying a breath in the guide creates no session. If you choose to write down a task, the latest one stays in this device’s settings until you replace it or turn the option off. It is not added to history, exports, widgets or shared snapshots. On Mac, enabling app tracking keeps existing browser choices. Blocking apps is a separate choice and does not turn tracking on. On iPhone, choosing to pause apps can request Screen Time access after you save. The timer works if you decline. Switching to timer only clears the current app selection without revoking system permission.

## Sielio account, in development

One optional account for Calendar, Focus and Inbox. Nothing contacts it until you choose **Create account or sign in** on Mac. Your browser opens the account page, where you continue with Google, and comes back to an address that only this Mac can reach and that closes afterwards. The [account service](https://sielio-account.sielio.workers.dev), hosted on Cloudflare, stores your name, email, Google account identifier and which Sielio apps you signed in to, with the day you signed in and the day of last use. It never receives your time, apps, sites, tasks or device key.

This Mac keeps your name and email in its settings and the session in the system keychain. Opening **Settings → Data** while signed in asks the service whether the session is still open and for your current name. **Sign out** erases both here and closes the session there, or tells you when macOS did not let this version erase what an earlier one saved in the keychain. **Manage…** opens the page where you can change your name, close other apps’ sessions or delete the account. An unused session is deleted after 180 days. The iPhone prototype does not use this account yet.

## Adding up devices, in development

This does not use the Sielio account. Connecting a key contacts the chosen server only on request and shares nothing. Your key stays on the client. Keep a copy in a password manager. The app forgets it when you disconnect or quit unless **Add up automatically** is on, which saves the key and server address in this device’s keychain. Disconnecting or turning the option off removes that entry, or tells you when macOS did not allow it. Anyone with the key can access or delete your shared time. A random installation ID persists locally. The relay receives a derived bearer credential and stores its hash. It can observe request metadata, device pseudonyms, ciphertext sizes and update times. From those sizes and times, whoever runs it could work out when each device is in use and roughly when sessions start and end, but not what you were doing. Create a different key for each server, because one that received your credential could use it on another to delete your copies.

**Add up automatically** is off by default. While it is on and the app is open, the app replaces this device’s snapshot and reads the others after a session changes, about every five minutes while you focus or use the app, and about every ten minutes otherwise on Mac. On iPhone this happens only with the app in the foreground. **Sync now** does it once. The snapshot contains encrypted start and end times for the last seven days of eligible computer activity and running focus intervals, your daily goal with the time you chose it, and whether the device is a Mac or an iPhone. With your key, another device can recover your schedule. App names, sites, categories, profile labels and Apple Screen Time reports are excluded. **Read only** downloads the latest shared copies to memory without uploading.

Deleting local history, disconnecting or changing exclusions does not erase previous uploads. Resync, remove this device’s shared copy, which also turns automatic adding up off, or delete everything shared under **Manage shared data**. Snapshots remain on a self-hosted Python relay until one of those actions. The [Cloudflare server](Sync/README.md#cloudflare-server) also deletes each copy about a week after its last upload, when all of it is older than the totals show. Backups and previously downloaded copies are outside this control. See the [server protocol and limitations](Sync/README.md).

The [iPhone prototype](Mobile/README.md) keeps its timer history in local preferences, pruning older sessions on save. Its Screen Time report runs in a separate extension. Blocking selections stay in memory and system settings enforce an active shield. Only Atempo focus intervals can be shared from iPhone.

## What is stored

- App bundle identifier and display name.
- Normalized hostname for supported foreground browsers when enabled.
- Start/end timestamps for foreground activity.
- Pomodoro kind, configured duration, running segments, completion state, and recovery checkpoint.
- User-created local focus profile names, timer presets, and the profile snapshot attached to a session. Deleting a preset preserves its historical session snapshots; history deletion removes those sessions.
- On Mac, if you turn it on, your working hours and each workday: check in, check out, the start and end of lunch and time AFK, and when the Mac was last used that day. They are excluded from shared snapshots, widgets and the Sielio account.
- Locally configured categories, exclusions, and preferences.
- On Mac, the bundle identifier and name of each app you choose to block. They stay in this Mac’s settings and are excluded from history, exports, widgets and shared snapshots. Attempts to open a blocked app are not recorded.

Website blocking saves your chosen domains and browser identifiers locally. Pasted links are reduced to a hostname before saving. During running focus, selected browsers share one active-tab query with tracking when both are enabled. With tracking off, no visit or attempt history is saved. The pause shows the matching rule. Choosing to return in a new tab or pressing Escape asks the browser to create one and leaves your original tab intact.

URLs are read transiently inside the browser adapter. Scheme filtering and hostname extraction happen before the result reaches the tracker; paths, queries, fragments, credentials, page/window titles, and content are not persisted or logged. Atempo does not take screenshots or capture key contents. Core Graphics is used for time since input, not to inspect input events.

## Timer widgets

The desktop timer reads the running app’s state in memory. In builds signed with a shared App Group, Atempo also replaces a single local `timer.json` snapshot when the timer changes. The WidgetKit extension reads the interval type, duration, remaining time, pause status, expected end time and the selected appearance. It receives no profile names, app or site activity, or history. Preview mode and ad hoc builds do not write this file. A visible widget can show the timer to anyone looking at the desktop.

## Permissions

Foreground app tracking uses AppKit workspace events. App blocking uses the same events during a running focus session, then hides the chosen app through AppKit. The list of installed apps is read when you open the picker and stays in memory. Website tracking uses a per-browser macOS Automation grant and can be disabled. Notification permission is optional. Launch at login uses Apple's ServiceManagement API. No Screen Recording, Full Disk Access, or Accessibility permission is requested by v1.

Excluding an entire browser prevents new tab queries. Pausing tracking, disabling website details, becoming idle or leaving the browser clears the tracking cache and invalidates pending tracking results. Website blocking can still check the active tab independently during focus. A site exclusion still needs to inspect the active hostname to identify the site.

Private windows cannot be reliably recognized through all three browser scripting interfaces. For private activity, disable website blocking and pause tracking or turn off website tracking. An app/domain exclusion prevents subsequent collection for that identity and hides matching historic time from reports/exports; deletion removes existing history explicitly.

## Retention and deletion

History remains on your Mac until you delete it in Settings. Date-range deletion trims activity intervals to preserve time outside the range and removes timer sessions and workdays overlapping the range as a whole. Deletion ends the current timer and resets the four-session cycle. Filesystem backups and previously exported CSVs are outside the app's deletion controls. The local database relies on macOS file protections; it is not separately encrypted.

Crash recovery resumes from the last persisted checkpoint, at most approximately 15 seconds old. An interrupted timer restores paused. No activity is inferred while the app is closed. Idle classification is a heuristic based on input inactivity: passive reading/video/calls may become idle after the configured threshold.
