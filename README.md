# Omarchy plugins

Bar widgets and panels for the [Omarchy](https://omarchy.org/) shell (Quickshell).

| Plugin | What it does |
|---|---|
| `local.pomodoro` | Pomodoro timer in the bar, with its own ringtone |
| `local.social` | Opens Facebook, Telegram, WhatsApp, X, Reddit and YouTube as web apps; right-click to pick one |
| `local.ai-tech` | Opens top AI benchmark and tech news sites, each in its own window |
| `local.checklist` | Tasks with due times, reminders, delegation and done, plus Islamic prayer times with a full-screen Azan pop-up (Esc closes it) |
| `local.agent-relay` | When your coding agent nears its usage limit, hands the task to another agent with a written handoff so it carries on where the first one stopped |

## Install

```bash
git clone https://github.com/<github-user>/omarchy-plugins
cp -r omarchy-plugins/plugins/* ~/.config/omarchy/plugins/
omarchy bar put local.pomodoro --section left
omarchy bar put local.social --section left
omarchy bar put local.ai-tech --section left
omarchy bar put local.checklist --section left
omarchy bar put local.agent-relay --section right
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

### `local.agent-relay`

Agent Relay reads the usage records Omarchy's Agents panel keeps in
`~/.local/state/omarchy/agents/usage/`. When the agent you use (Omarchy's
default agent) crosses the threshold, the bar icon turns red and a
notification offers **Hand off**. A handoff:

1. finds the directory the agent was working in (from its newest session) or
   takes `--dir`;
2. writes `.relay/handoff.md` there: the last messages of the agent's session
   in that directory, the files it edited, git branch/status/diff stat, and a
   "continue from here" task. Secrets that look like API keys or tokens are
   redacted, the file is `0600`, and `.relay/` is added to
   `.git/info/exclude`;
3. opens the next agent in that directory on the prompt "Read
   .relay/handoff.md …". The `via` setting picks the first place to try, and
   each one falls back to the next:
   - **T3 Code** (`t3`): starts a T3 thread in the project with `t3 thread
     start`. T3 has to be running and know the directory as a project. It
     reuses the provider and model of the newest thread in that project that
     ran on the same agent (Claude, Codex, OpenCode, pi, Cursor…).
     Providers that are switched off in T3 are skipped.
   - **Desktop app** (`desktop`): Claude's app opens a new Claude Code session
     with the prompt filled in and the folder attached
     (`claude://code/new?q=…&folder=…`). You press send. No other agent
     has a Linux desktop app that takes a prompt yet.
   - **Terminal** (`terminal`): `omarchy-agent --agent <id> --prompt …`, the
     agent's CLI. This one is always the last fallback.

Sessions are read for **Claude Code** (`~/.claude/projects/`), **opencode**
(`~/.local/share/opencode/opencode.db`, opened read-only; opencode 1 and 2
layouts) and **pi** (`~/.pi/agent/sessions/`, following the current branch).
For any other agent, or when no session is found for the directory, the
handoff is written from the git state alone.

It only reads files and never calls a model or an API. Everything runs through
`bin/agent-relay`, which you can also use from a terminal:

```bash
bin/agent-relay status                 # every agent's usage and the next one
bin/agent-relay handoff --no-launch    # write the handoff only
bin/agent-relay handoff --to pi        # hand off to a specific agent
bin/agent-relay --via terminal handoff # skip T3 Code and the desktop app
bin/agent-relay log                    # past handoffs
bin/agent-relay transcript --from opencode --dir .   # what a handoff would take from a session
```

| Setting | Default |
|---|---|
| `mock` | `false`. Use two fake agents, `mock-alpha` and `mock-beta`, that spend no tokens |
| `threshold` | `90` (percent of the agent's highest limit) |
| `order` | `"claude codex opencode pi"` (agents to prefer as the next one) |
| `refreshSec` | `30` |
| `autoHandoff` | `false`. Hand off by itself instead of only notifying |
| `via` | `"t3"`. Where the next agent opens: `"t3"`, `"desktop"` or `"terminal"`, each falling back to the ones after it |

**Try it without spending tokens.** `omarchy bar set local.agent-relay mock
true --json`, then open the panel: **Alpha → 95%** pushes the fake current agent
over the limit, and **Hand off to Mock Beta** writes the handoff for a fake
project in `~/.local/state/agent-relay/mock/repo` and opens the fake agent in a
terminal, where it reads the handoff and takes over. From a terminal:
`bin/agent-relay mock setup`, `bin/agent-relay mock set mock-alpha 95`,
`bin/agent-relay --mock handoff`. `bin/agent-relay mock clean` removes it all.

IPC: `omarchy-shell local.agent-relay toggle | refresh | handoff "<agent or empty for the suggested one>" | status`.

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
node plugins/local.agent-relay/tests/model.test.js
bash plugins/local.agent-relay/tests/cli.test.sh   # mock agents only, in a temp dir
```

Prayer reference times were cross-checked against an independent NOAA/Meeus
solar model (within one minute).
