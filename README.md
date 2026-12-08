# Omarchy plugins

Bar widgets and panels for the [Omarchy](https://omarchy.org/) shell (Quickshell).

| Plugin | What it does |
|---|---|
| `local.pomodoro` | Pomodoro timer in the bar, with its own ringtone |
| `local.social` | Opens Facebook, Telegram, WhatsApp, X, Reddit and YouTube as web apps; right-click to pick one |
| `local.ai-tech` | Opens top AI benchmark and tech news sites, each in its own window |
| `local.checklist` | Tasks with due times, reminders, delegation and done, plus Islamic prayer times with a full-screen Azan pop-up (Esc closes it) |
| [`omarchy-agent-relay`](https://github.com/YoussofAshraf/omarchy-agent-relay) | Moved to its own repository, so it installs from the marketplace: hands the task to another coding agent when yours nears its usage limit |

## Install

```bash
git clone https://github.com/<github-user>/omarchy-plugins
cp -r omarchy-plugins/plugins/* ~/.config/omarchy/plugins/
omarchy bar put local.pomodoro --section left
omarchy bar put local.social --section left
omarchy bar put local.ai-tech --section left
omarchy bar put local.checklist --section left
```

The plugin ids start with `local.`. Omarchy's convention is your own prefix
(`omarchy plugin clone` uses your username), so you can rename the folders
and every `local.` / `local-` string if you like.

## Configuration

Settings live on each widget's entry in `~/.config/omarchy/shell.json` and
hot-reload. Set them with `omarchy bar set <id> <key> <value>` (add `--json`
for numbers, booleans, arrays and objects) and read them with
`omarchy bar get <id> <key>`.

### `local.pomodoro`

| Setting | Default |
|---|---|
| `focusMinutes` | `25` |
| `shortBreakMinutes` | `5` |
| `longBreakMinutes` | `15` |
| `sessionsBeforeLongBreak` | `4` |
| `autoStartNext` | `false` |
| `sound` | `/usr/share/sounds/freedesktop/stereo/complete.oga` (absolute path; `""` for silent) |

IPC: `omarchy-shell local.pomodoro start | pause | toggleRunning | reset | skip | toggle`.

### `local.social` and `local.ai-tech`

The sites are the `sites` array at the top of each `BarWidget.qml`. To add one,
append an entry:

```qml
{ name: "GitHub", icon: "\u{f02a4}", pattern: "github.com", url: "https://github.com/" }
```

`icon` is a Nerd Font glyph, `pattern` is how `omarchy-launch-or-focus-webapp`
finds an already-open window, and `url` must be a fixed `https://` address.
Left-click opens every site in its own window; on `local.social` right-click
lists them to pick one.

### `local.checklist`: tasks

| Setting | Default |
|---|---|
| `sound` | `/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga` (reminder ringtone; `""` for silent) |

IPC: `omarchy-shell local.checklist toggle | add "<title>" "<due>" | done <id> | snooze <id>`.

### `local.checklist`: prayer times

Times are computed locally (PrayTimes.org formulas, no network) for the
location set in Omarchy's Weather panel; the calculation method follows the
system timezone.

| Setting | Default |
|---|---|
| `prayerEnabled` | `true` |
| `prayerMethod` | `auto` (or `mwl`, `isna`, `egypt`, `makkah`, `karachi`, `dubai`, `kuwait`, `qatar`, `singapore`, `turkey`, `tehran`, `jafari`) |
| `prayerAsr` | `standard` (or `hanafi`) |
| `prayerHighLatitude` | `angle` (or `middle`, `seventh`, `none`) |
| `prayerLatitude`, `prayerLongitude`, `prayerPlace` | from the Weather panel |
| `prayerAdjust` | `{}`, minutes per prayer, e.g. `'{"fajr":2}' --json` |
| `prayerReminders` | `["fajr","dhuhr","asr","maghrib","isha"]` |
| `prayerRemindBefore` | `0` (minutes, for an early notification) |
| `prayerPopup` | `true` (full-screen pop-up; `false` sends a notification instead) |
| `prayerAzan` / `prayerAzanFajr` | `~/.local/share/omarchy/azan/azan.mp3` / `azan-fajr.mp3` (any format mpv plays) |
| `prayerVolume` | `100` |

No Azan recording is included. Put your own in `~/.local/share/omarchy/azan/`
(or point `prayerAzan` at it). Fajr falls back to the main Azan, and with no
file a bell plays. In the pop-up, Esc, Enter or Close dismisses it and Space
stops the Azan. The pop-up shows even with Do Not Disturb on.

IPC: `omarchy-shell local.checklist azanTest | azanStop | prayerTimes`.

## For agents continuing this work

Read this before changing anything.

**Environment**

- Omarchy's shell is one long-running Quickshell process. Each plugin is a
  folder in `~/.config/omarchy/plugins/<id>/` with a `manifest.json`
  (`schemaVersion` 1, `kinds: ["bar-widget"]`, `entryPoints.barWidget`).
  Saving a file there hot-reloads it.
- Never edit `/usr/share/omarchy/`; it is package-owned. Reading it is the best
  reference: `$OMARCHY_PATH/shell/Ui/` (components) and
  `$OMARCHY_PATH/shell/plugins/` (first-party plugins).
- Validate with `omarchy plugin validate plugins/<id>`. Logs:
  `qs log -i $(qs list --all | awk '/^Instance/{gsub(":","",$2);print $2}' | head -1)`.
- Hot reload can leave an old instance running old code. When a change seems
  to have no effect, run `omarchy restart shell`.

**Building blocks** (`import qs.Ui`, `qs.Commons`)

- `Panel` is the root of every widget here (`moduleName`, `ipcTarget`,
  `manageIpc: false` with a local `ShellIpc`, `setting(name, fallback)`).
- `BarIconButton` is the bar icon, `KeyboardPanel` the drop-down (its
  `content` is lazy), and `OverlayWindow` the full-screen pop-up (drive
  `shown`).
- Use `Style.space()`, `Style.font.*`, `Style.duration(ms)` for motion and
  `Commons.Color.*` for theme colours. Never hard-code sizes or colours.
- Strings live in `i18n/en.json`, read with `strings.t()` / `strings.tn()`.
  Format dates with `Qt.locale(Commons.I18n.formatLocale)`.

**Rules these plugins follow**

- Every `Text` uses `textFormat: Text.PlainText` (a local `PlainText` component).
- Run programs only as an argv array (`Quickshell.execDetached([...])` or a
  `Process`), never through a shell, and never put user text in an option
  position.
- Validate and bound all settings and file data (`Model.cleanText`,
  `Prayer.num`, `Prayer.audioPath`). Sound paths must be absolute.
- Persist with `FileView` (`atomicWrites`, `watchChanges`,
  `printErrors: false`) under `~/.local/state/omarchy/`. Never write inside
  the plugin folder.
- Notifications use `omarchy-notification-send`. With Do Not Disturb on, they
  only reach `~/.local/state/omarchy/notifications/history.json`.

**Multiple monitors**

The bar runs once per monitor, so each widget runs once per screen. Only the
instance on `Quickshell.screens[0]` fires reminders and the Azan
(`remindsHere`). The other instances read the same state files.
"another handler is registered" in the log is expected.

**State files** (`~/.local/state/omarchy/`)

- `local-checklist.json` is the task list.
- `local-checklist-prayer.json` holds `{ fired: [...], stopAt }`. `fired`
  records which prayers already alerted (`YYYY-MM-DD:name[:soon]`), so a
  restart or a second monitor never repeats one; `stopAt` tells the playing
  instance to stop.

**Prayer code**

- `Prayer.js` is pure logic with no QML. `compute()` returns UTC epoch ms, so
  results don't depend on the timezone.
- `BarWidget.qml` wires in the location (`~/.local/state/omarchy/settings/weather.json`,
  read-only), the timezone (`readlink -f /etc/localtime`), the 5 s leader
  timer, the mpv player (`--no-config --no-video`, with a fallback chain) and
  the pop-up `Loader`.
- `PrayerPopup.qml` is the `OverlayWindow`; it takes keyboard focus so Esc
  works straight away.

## Tests

```bash
node plugins/local.checklist/tests/model.test.js
node plugins/local.checklist/tests/prayer.test.js
node plugins/local.pomodoro/tests/model.test.js
```

Prayer reference times were cross-checked against an independent NOAA/Meeus
solar model (within one minute).
