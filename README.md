# Sielio Focus

Sielio Focus is an open-source app for managing your digital time. See where your day went with automatic foreground app tracking, optional website breakdowns and focus sessions. App and site details stay on your Mac. No account is required. There is no telemetry.

[dev by Jay Jay](https://juanjoselozano.com) · [Sielio Inbox](https://github.com/lozavajuandev/acoro)

**Development preview.** Build from source to try it. The focus guide supports English and Spanish. The rest of the Mac interface is primarily in English. There is no notarized download yet.

[Privacy](PRIVACY.md) · [Contributing](CONTRIBUTING.md) · [Roadmap](ROADMAP.md) · [Español](#en-español)

**Requires macOS 14+ and Xcode 15+ to build. Licensed under GPL-3.0.**

## New in development

Create an optional Sielio account from the foot of the sidebar on Mac, for now with Google. It is the same one as in Calendar and Inbox, and carries only your name and email. Separately, **Settings → Data → Add up my devices** combines [encrypted activity and focus intervals](Sync/README.md) across devices with a private key. The apps suggest a Sielio server on Cloudflare, and you can host your own. The [free iPhone prototype](Mobile/README.md) adds a breathing pause and voluntary Screen Time blocking. These experiments are outside the published Mac download.

## Local development

Run `./scripts/dev.sh` from the repository root to rebuild and launch both disposable apps. Use `./scripts/dev.sh mac` or `./scripts/dev.sh iphone` to relaunch just one. Set `ATEMPO_DEV_LANG=en` for English or `ATEMPO_DEV_BUILD_ONLY=1` to check builds without restarting a running copy. The default guide language is Spanish. Development bundles live in `build/dev/` and have separate identities from the personal app.

The **Dev** menu in the guide jumps to any step. From the main window, **Dev → Restart onboarding** clears the trial session and choices. **Review my rhythm** keeps them. Mac can also load sample reports. On Mac, **See the pause for an app** shows the blocking screen without a session, **End focus in 15 s** runs the warning and a one-minute break, and choosing apps to block hides them for real while a trial session runs. Website pauses in Mac Dev also use real browser Automation when explicitly enabled. Development runs do not track real activity, request Screen Time access, sync personal data or overwrite the personal app. The [iPhone guide](Mobile/README.md) covers Catalyst and Simulator.

## Build and run

```sh
./scripts/test.sh
./scripts/build-app.sh
./scripts/install-local.sh  # optional: replace the copy in ~/Applications, keeping history and settings
open "dist/Sielio Focus.app"
```

The script uses `/Applications/Xcode.app/Contents/Developer` by default, without changing `xcode-select`. Override `DEVELOPER_DIR` if Xcode is elsewhere. Builds and module caches stay under `build/`. The resulting app uses an ad hoc signature for local development.

Open `Atempo.xcodeproj` and select the shared **Atempo** scheme for Xcode debugging. The Xcode app links AtempoCore as a native static library using the same sources as the Swift package. Tests run through `scripts/test.sh` or the Swift package's test schemes. Run `python3 scripts/generate-xcode-project.py` after adding Swift files to refresh target membership.

To explore with clearly labeled sample data and no activity collection:

```sh
open "dist/Sielio Focus.app" --args --preview
```

Quit the existing app before switching between preview and normal mode. Launch the bundled app, rather than its raw executable, for notifications and macOS permission identity.

## Features

- Configurable focus, short break, and long break intervals; pause/resume; completion notifications.
- Breaks start when focus ends and cover every display until they are over, with a warning first. Postpone, skip or hide one with Escape. Under **Settings → Focus → Breaks** choose to rest without covering the screen or to start breaks yourself, how long before to be warned, and whether the next focus starts by itself. Nothing detects calls or shared screens, so postpone the break when you need to.
- Cycles of 1 to 12 focus sessions with a long break at the end, or short breaks only. Use **Adjust** beside the timer, the custom timer or a profile.
- Session lengths beside the timer: 25, 30 or 45 minutes, any other from 5 minutes to 3 hours, or an open session that counts up until you finish.
- Local focus profiles: create/edit/duplicate/delete in Settings and select beside the timer. Each session keeps the profile name and durations used at its start.
- Menu bar timer and full Today/Reports/Settings window. In the panel, the trail is the progress and the flag shows when you arrive. Pull the flag to add minutes, point at the trail to see the time at any point, or click the walker to pause. **Going to lunch** holds the session and tracking until you are back. After lunch, the same button is **Go AFK** until the next day.
- Working hours for each weekday, with check in and check out, under **Settings → Workday**. It is off until you turn it on. The app asks when your hours start and end, leaves lunch and time AFK out of the total, and lists every workday in Reports, where you can correct it.
- Sielio Focus sunrise in the menu bar, one-click profile selection, and direct menu-panel navigation. During focus sessions, a hiker climbs in step with elapsed focus time and stops when paused. In **Settings → Appearance** you can hide the Dock icon and reopen the window from the menu bar.
- In **Settings → Appearance → Theme** choose **System** (default), **Light** or **Dark**. This changes the dashboard, menu panel and timer widgets without changing macOS or interrupting a session. The choice is local to the app. Preview mode keeps changes in memory.
- Choose **Small** or **Medium** under **Desktop widget** to keep the timer on your desktop while Sielio Focus runs. Drag it to move it. Choose **Off** to remove it. In preview mode these changes last only until you quit.
- Block distracting apps during focus. Choose them in the guide or under **Settings → Focus**. Opening one hides it, without quitting it, and shows the mountain with room for one breath. Go back to your task, or pause the session and open the app. No extra macOS permission is needed.
- **Settings → Focus → Block websites** lets you add domains or paste web links. Choose Safari, Chrome or Dia and grant Automation when prompted during a session. The active tab is checked about once a second during focus. The pause covers the site and its subdomains after detection, so content may briefly appear and audio can keep playing. Open a new tab to get back to work or breathe and pause focus to view the original. No tabs are closed. Excluding a browser in Apps & sites also disables checks for it.
- Foreground app time with idle, sleep, and inactive-session exclusion.
- Optional Safari, Chrome, and Dia hostname tracking through Automation permission.
- App/site categories and exclusions, daily/weekly/monthly reports, hourly distribution, period comparisons, active focus minutes, and profile totals.
- Real local app icons, colored category charts, and searchable inline app rules. Use Add app to choose an installed application without entering its bundle ID.
- Local SwiftData history, 15-second recovery checkpoints, CSV export, date-range/all-history deletion.
- Optional launch at login.

On first use choose a focus rhythm or skip setup. Reopen it in **Settings → Focus → Review my rhythm**. A daily focus reference is optional and counts focus sessions on this device. Reaching it suggests a break without stopping the clock. You can use the timer alone or enable app tracking. Enable website tracking in Settings, bring that browser to the foreground, and grant Automation access. Denied/unavailable browsers retain app-level tracking. On permission changes, use Retry; check System Settings → Privacy & Security → Automation if needed.

**Active focus time** means tracked active time overlapping a running focus timer. Timer elapsed duration includes periods before the idle threshold is recognized and activity you have excluded; the two measurements can differ. Website totals are a breakdown of browser time. Categories reflect current rules, including when viewing history.

Reports compare completed calendar periods in full. For the current period, comparisons use the same elapsed duration in each period, capped by the shorter period; the date ranges are displayed. Missing capture is not evidence of inactivity. Profile totals distinguish timer time from measured active focus, and sessions created before profiles appear as **No profile**. Session CSV keeps its existing columns and appends `profile_id` and `profile_name`.

## Privacy and storage

See [PRIVACY.md](PRIVACY.md). Only app identities, website hostnames, time intervals, timer sessions, and the workdays you check in to are persisted. The optional account and adding up devices connect only when you request it. Private browsing is not automatically excluded across browsers; disable website blocking and pause tracking for private activity.

History is stored in `~/Library/Application Support/Atempo/history.store` and its SQLite companion files. Preferences are in the `org.atempo.Atempo` defaults domain. Early development installations reuse `Application Support/FocusApp` and import the previous preferences to preserve history. Do not manually remove storage while the app is running. Export first if you want a backup. A database failure stops collection and exposes a retry action; it does not silently create an empty replacement.

## Release packaging

```sh
./scripts/package-release.sh
```

The app includes a WidgetKit extension for the macOS widget gallery. Live gallery updates require signing both targets with the same team and the `<TeamID>.org.atempo.shared` App Group. Local ad hoc builds omit the group and can only show an “Open timer” prompt in the gallery. The built-in desktop timer works independently. The preview never writes a shared snapshot.

For a public release, provide `ATEMPO_SIGN_IDENTITY` with a Developer ID Application certificate and `ATEMPO_TEAM_ID` with its ten-character team identifier. With `ATEMPO_NOTARY_PROFILE` set to an existing notarytool keychain profile, the packaging script submits the zip and staples the app. Credentials are never stored in this repository. Signing/notarization is unperformed until those credentials exist.

Run `./scripts/build-universal.sh` for an Apple silicon + Intel app at `dist/universal/Sielio Focus.app`. Set `ATEMPO_UNIVERSAL=1` when running `scripts/package-release.sh` to package that build. Default Swift package builds target the current machine's architecture. CI artifacts are development builds, not notarized releases.

## Source distribution

Run `./scripts/package-source.sh` from a Git checkout to create `dist/Sielio-Focus-source.zip` from HEAD. The archive includes the native app, tests, build scripts and license. It can build the Mac app without Git. The bilingual Astro landing page lives in a separate repository, `atempo-landing`, and links directly to the public app repository.

## En español

Sielio Focus es una app de código abierto para gestionar tu tiempo digital. Registra el tiempo por aplicación, permite activar los dominios por navegador y guarda el historial en tu equipo. La guía de inicio está en español e inglés. Puedes volver a **Settings → Focus → Revisar mi ritmo** para ajustar la duración, las pausas, el registro de apps y el tiempo diario de concentración. La mayor parte de la interfaz de Mac sigue en inglés. La versión de desarrollo incorpora la cuenta opcional de Sielio, la misma de Calendar e Inbox, una forma de [sumar tus dispositivos](Sync/README.md) con una clave privada y un [prototipo gratuito para iPhone](Mobile/README.md).

En **Settings → Focus → Bloquear sitios web**, añade dominios, elige Safari, Chrome o Dia y permite Automatización al navegar durante una sesión. La pausa cubre los sitios elegidos y sus subdominios cuando detecta la pestaña activa. La página puede llegar a verse y el audio puede continuar. El registro de actividad es independiente.

Para probarlo, abre Terminal en la carpeta del proyecto con macOS 14 o posterior y Xcode 15 o posterior. Ejecuta `./scripts/test.sh`, luego `./scripts/build-app.sh` y por último `open "dist/Sielio Focus.app" --args --preview`. La vista previa usa datos ficticios. Cierra Sielio Focus y vuelve a abrir la app sin argumentos para elegir entre usar solo el temporizador o activar el registro. Desactiva el bloqueo de sitios y pausa el registro para navegar en privado, ya que la app no siempre reconoce las ventanas privadas.

## Repository workflow

- [AGENTS.md](AGENTS.md): implementation rules.
- [agent-harness](agent-harness/README.md): development workflow and acceptance checklist.
- [PRODUCT.md](PRODUCT.md), [DESIGN.md](DESIGN.md): agreed behavior and native interface.
- [RESEARCH.md](RESEARCH.md), [ROADMAP.md](ROADMAP.md): Spanish competitive research and proposed improvement plan; future features are not implemented yet.
- [BACKLOG.md](BACKLOG.md), [CHANGELOG.md](CHANGELOG.md): work status and release notes.

Manual release checks are intentionally tracked separately from automated evidence. Mac tracking remains local by default. There is no hosted sync service, AI classification or imported Apple Screen Time history.
