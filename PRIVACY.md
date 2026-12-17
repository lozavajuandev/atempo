# Privacy

Atempo runs locally. No account, analytics SDK, remote API, crash uploader, or telemetry is included.

## What is stored

- App bundle identifier and display name.
- Normalized hostname for supported foreground browsers when enabled.
- Start/end timestamps for foreground activity.
- Pomodoro kind, configured duration, running segments, completion state, and recovery checkpoint.
- User-created local focus profile names, timer presets, and the profile snapshot attached to a session. Deleting a preset preserves its historical session snapshots; history deletion removes those sessions.
- Locally configured categories, exclusions, and preferences.

URLs are read transiently inside the browser adapter. Scheme filtering and hostname extraction happen before the result reaches the tracker; paths, queries, fragments, credentials, page/window titles, and content are not persisted or logged. Atempo does not take screenshots or capture key contents. Core Graphics is used for time since input, not to inspect input events.

## Timer widgets

The desktop timer reads the running app’s state in memory. In builds signed with a shared App Group, Atempo also replaces a single local `timer.json` snapshot when the timer changes. The WidgetKit extension reads the interval type, duration, remaining time, pause status, expected end time and the selected appearance. It receives no profile names, app or site activity, or history. Preview mode and ad hoc builds do not write this file. A visible widget can show the timer to anyone looking at the desktop.

## Permissions

Foreground app tracking uses AppKit workspace events. Website tracking uses a per-browser macOS Automation grant and can be disabled. Notification permission is optional. Launch at login uses Apple's ServiceManagement API. No Screen Recording, Full Disk Access, or Accessibility permission is requested by v1.

Excluding an entire browser prevents new tab queries. Pausing tracking, disabling website details, becoming idle or leaving the browser clears the cached hostname and invalidates pending results. A site exclusion still needs to inspect the active hostname to identify the site.

Private windows cannot be reliably recognized through all three browser scripting interfaces. Pause tracking for private activity or disable website tracking. An app/domain exclusion prevents subsequent collection for that identity and hides matching historic time from reports/exports; deletion removes existing history explicitly.

## Retention and deletion

History remains on your Mac until you delete it in Settings. Date-range deletion trims activity intervals to preserve time outside the range and removes timer sessions overlapping the range as a whole. Deletion ends the current timer and resets the four-session cycle. Filesystem backups and previously exported CSVs are outside the app's deletion controls. The local database relies on macOS file protections; it is not separately encrypted.

Crash recovery resumes from the last persisted checkpoint, at most approximately 15 seconds old. An interrupted timer restores paused. No activity is inferred while the app is closed. Idle classification is a heuristic based on input inactivity: passive reading/video/calls may become idle after the configured threshold.
