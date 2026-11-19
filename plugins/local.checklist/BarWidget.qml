import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model
import "Prayer.js" as Prayer

// Checklist with due times and on-screen reminders.
//
// Bar: checklist icon with the number of open tasks; it turns into an alert
// when something is overdue. Left click opens the panel.
// Panel: add a task with an optional due time, mark tasks done, delegate them
// to someone by name (delegated tasks don't remind), take them back, delete.
//
// Tasks live in ~/.local/state/omarchy/local-checklist.json. There is one copy of
// this widget per monitor; all copies share that file, and only the copy on
// the first monitor sends reminders so each one arrives once.
//
// Setting "sound": path to the reminder ringtone (default freedesktop
// alarm-clock-elapsed.oga; "" = silent).
//
// Prayer times (salah), computed locally by Prayer.js, for the location set in
// Omarchy's Weather panel. At each prayer a full-screen pop-up opens (Esc
// closes it) and the Azan plays with mpv. Settings, all optional:
//   prayerEnabled (true), prayerLatitude / prayerLongitude / prayerPlace
//   (override the weather location), prayerMethod ("auto" from the timezone,
//   or mwl isna egypt makkah karachi dubai kuwait qatar singapore turkey
//   tehran jafari), prayerAsr ("standard" | "hanafi"), prayerHighLatitude
//   ("angle" | "middle" | "seventh" | "none"), prayerAdjust ({ "fajr": 2, ... }
//   minutes), prayerReminders (["fajr","dhuhr","asr","maghrib","isha"]),
//   prayerRemindBefore (0 = off; minutes for an early notification),
//   prayerPopup (true), prayerAzan (~/.local/share/omarchy/azan/azan.mp3),
//   prayerAzanFajr (~/.local/share/omarchy/azan/azan-fajr.mp3, falls back to
//   prayerAzan), prayerVolume (0-100, default 100).
Panel {
  id: root
  moduleName: "local.checklist"
  ipcTarget: "local.checklist"
  manageIpc: false

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property string statePath: Quickshell.env("HOME") + "/.local/state/omarchy/local-checklist.json"

  property var tasks: []
  property bool loaded: false
  property real now: Date.now()
  property bool showDone: false
  property string delegatingId: ""
  property string dueError: ""

  readonly property var view: Model.sorted(tasks).filter(function(t) { return root.showDone || t.status !== "done" })
  readonly property int openCount: tasks.filter(function(t) { return t.status === "open" }).length
  readonly property int doneCount: tasks.filter(function(t) { return t.status === "done" }).length
  readonly property int overdueCount: tasks.filter(function(t) { return Model.isOverdue(t, root.now) }).length

  // Only the bar on the first monitor sends reminders.
  readonly property var myScreen: button.QsWindow.window ? button.QsWindow.window.screen : null
  readonly property bool remindsHere: myScreen !== null && Quickshell.screens.length > 0
    && myScreen.name === Quickshell.screens[0].name

  // ---------- Storage ----------

  function save() {
    tasksFile.setText(JSON.stringify(tasks, null, 2) + "\n")
  }

  function commit(list) {
    tasks = Model.sanitizeTasks(list)
    save()
  }

  function update(id, change) {
    commit(tasks.map(function(t) {
      if (t.id !== id) return t
      var copy = {}
      for (var k in t) copy[k] = t[k]
      for (var c in change) copy[c] = change[c]
      return copy
    }))
  }

  FileView {
    id: tasksFile
    path: root.statePath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      var parsed = []
      try { parsed = JSON.parse(text()) } catch (e) { parsed = [] }
      root.tasks = Model.sanitizeTasks(parsed)
      root.loaded = true
      root.checkReminders()
    }
    onLoadFailed: { root.tasks = []; root.loaded = true }
    onFileChanged: reload()
  }

  Process {
    running: true
    command: ["mkdir", "-p", Quickshell.env("HOME") + "/.local/state/omarchy"]
  }

  // ---------- Prayer times ----------

  readonly property string home: Quickshell.env("HOME")
  readonly property bool prayerEnabled: setting("prayerEnabled", true) !== false
  readonly property bool prayerPopupEnabled: setting("prayerPopup", true) !== false

  property var weatherLocation: null
  property string timeZone: ""

  readonly property var prayerLocation: {
    var lat = Prayer.num(setting("prayerLatitude", null), -90, 90)
    var lng = Prayer.num(setting("prayerLongitude", null), -180, 180)
    if (lat !== null && lng !== null)
      return { name: Model.cleanText(setting("prayerPlace", ""), 60), latitude: lat, longitude: lng }
    return weatherLocation
  }
  readonly property var prayerOpts: Prayer.options(function(k, f) { return root.setting(k, f) }, timeZone)

  // Recomputed when the day, the place or the settings change, not every tick.
  readonly property string prayerDay: Prayer.dayKey(new Date(now))
  readonly property var prayerYesterday: prayerTimes(prayerDay, -1)
  readonly property var prayerToday: prayerTimes(prayerDay, 0)
  readonly property var prayerTomorrow: prayerTimes(prayerDay, 1)
  readonly property var nextPrayer: prayerToday ? Prayer.nextPrayer(now, prayerToday, prayerTomorrow) : null

  function prayerTimes(key, offset) {
    if (!prayerEnabled || !prayerLocation) return null
    var p = key.split("-")
    var d = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]) + offset, 12)
    return Prayer.computeFor(d, prayerLocation.latitude, prayerLocation.longitude, prayerOpts)
  }

  function prayerName(name) { return strings.t("prayer." + name) }
  function clock(ms) { return new Date(ms).toLocaleString(Qt.locale(Commons.I18n.formatLocale), "HH:mm") }
  function untilText(ms) {
    var c = Prayer.countdown(now, ms)
    return c.hours > 0
      ? strings.t("prayer.duration.hm").arg(Commons.I18n.formatNumber(c.hours)).arg(Commons.I18n.formatNumber(c.minutes))
      : strings.t("prayer.duration.m").arg(Commons.I18n.formatNumber(c.minutes))
  }

  // The location Omarchy's Weather panel saved (read only; owned by
  // omarchy-weather-location).
  FileView {
    id: weatherFile
    path: root.home + "/.local/state/omarchy/settings/weather.json"
    watchChanges: true
    printErrors: false
    onLoaded: root.weatherLocation = Prayer.parseLocation(text())
    onLoadFailed: root.weatherLocation = null
    onFileChanged: reload()
  }
  // The first read can race shell startup, as the Weather panel notes.
  Timer { interval: 1500; running: true; onTriggered: weatherFile.reload() }

  // System timezone, for prayerMethod "auto".
  Process {
    running: true
    command: ["readlink", "-f", "/etc/localtime"]
    stdout: StdioCollector {
      onStreamFinished: {
        var m = /zoneinfo\/([A-Za-z_]+(?:\/[A-Za-z0-9_+-]+){0,2})\s*$/.exec(text)
        root.timeZone = m ? m[1] : ""
      }
    }
  }

  // Which prayer reminders already fired, shared by every bar so a restart
  // or a second monitor never repeats one. "stopAt" asks whichever bar is
  // playing the Azan to stop.
  property var prayerFired: []
  property bool prayerLoaded: false
  property real azanStopAt: 0

  FileView {
    id: prayerFile
    path: root.home + "/.local/state/omarchy/local-checklist-prayer.json"
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      var data = null
      try { data = JSON.parse(text()) } catch (e) { data = null }
      root.prayerFired = Prayer.sanitizeFired(data)
      var stop = data ? Prayer.num(data.stopAt, 0, 1e15) : null
      root.azanStopAt = stop === null ? 0 : stop
      if (root.azanStopAt > root.azanStartedAt && azanPlayer.running) root.stopAzan(false)
      if (root.azanStopAt > root.popupShownAt && root.popupOpen) root.popupOpen = false
      root.prayerLoaded = true
    }
    onLoadFailed: { root.prayerFired = []; root.prayerLoaded = true }
    onFileChanged: reload()
  }

  function savePrayerState() {
    prayerFile.setText(JSON.stringify({ fired: prayerFired, stopAt: azanStopAt }) + "\n")
  }

  function checkPrayers() {
    if (!prayerLoaded || !remindsHere || !prayerToday) return
    var t = Date.now()
    var yKey = prayerDay.split("-")
    yKey = Prayer.dayKey(new Date(Number(yKey[0]), Number(yKey[1]) - 1, Number(yKey[2]) - 1, 12))
    // Yesterday too: at high latitudes Isha can fall after midnight.
    var events = Prayer.dueEvents(t, prayerYesterday, yKey, prayerOpts, prayerFired)
      .concat(Prayer.dueEvents(t, prayerToday, prayerDay, prayerOpts, prayerFired))
    if (events.length === 0) return
    prayerFired = Prayer.addFired(prayerFired, events.map(function(e) { return e.key }))
    savePrayerState()
    var current = null
    for (var i = 0; i < events.length; i++) {
      if (events[i].kind === "now") current = events[i]
      else notifyPrayerSoon(events[i])
    }
    if (current) announcePrayer(current.name, current.time)
  }

  function announcePrayer(name, time) {
    if (prayerPopupEnabled) showPrayerPopup(name, time)
    else notifyPrayerNow(name, time)
    playAzan(name)
  }

  // Leader only, every 5 s: cheap (a few comparisons) and close to the minute.
  Timer {
    interval: 5000
    repeat: true
    running: root.prayerEnabled && root.remindsHere && root.prayerToday !== null
    triggeredOnStart: true
    onTriggered: root.checkPrayers()
  }

  function notifyPrayerSoon(e) {
    Quickshell.execDetached(["omarchy-notification-send", "--app-name", "Prayer", "-u", "normal", "-g", "\u{f1827}",
      strings.t("notify.prayer.soonHeadline").arg(prayerName(e.name)).arg(untilText(e.time)),
      strings.t("notify.prayer.soonBody").arg(prayerName(e.name)).arg(clock(e.time))])
  }

  function notifyPrayerNow(name, time) {
    Quickshell.execDetached(["omarchy-notification-send", "--app-name", "Prayer", "-u", "critical", "-g", "\u{f1827}",
      strings.t("prayer.popup.title").arg(prayerName(name)),
      strings.t("notify.prayer.nowBody").arg(clock(time)),
      "--action", strings.t("prayer.stop"), "omarchy-shell", "local.checklist", "azanStop"])
  }

  // ---------- Azan ----------

  readonly property int azanVolume: {
    var v = Prayer.num(setting("prayerVolume", 100), 0, 100)
    return v === null ? 100 : Math.round(v)
  }
  readonly property string azanFile: Prayer.audioPath(setting("prayerAzan", "~/.local/share/omarchy/azan/azan.mp3"), home)
  readonly property string azanFajrFile: Prayer.audioPath(setting("prayerAzanFajr", "~/.local/share/omarchy/azan/azan-fajr.mp3"), home)
  readonly property bool azanPlaying: azanPlayer.running
  property var azanQueue: []
  property real azanStartedAt: 0

  // Tries the Fajr recording, then the main one, then a bell; each step only
  // when the previous one couldn't play (missing or unreadable file).
  function playAzan(name) {
    var files = []
    if (name === "fajr" && azanFajrFile !== "") files.push(azanFajrFile)
    if (azanFile !== "" && files.indexOf(azanFile) < 0) files.push(azanFile)
    var queue = files.map(function(f) {
      return ["mpv", "--no-config", "--no-video", "--no-terminal", "--audio-client-name=omarchy-azan",
        "--volume=" + azanVolume, "--", f]
    })
    queue.push(["pw-play", "/usr/share/sounds/freedesktop/stereo/bell.oga"])
    stopAzan(false)
    azanQueue = queue
    azanStartedAt = Date.now()
    playNextAzan()
  }

  function playNextAzan() {
    if (azanQueue.length === 0) return
    azanPlayer.command = azanQueue[0]
    azanQueue = azanQueue.slice(1)
    azanPlayer.running = true
  }

  // broadcast: also tell the other bars (the one playing may not be this one).
  function stopAzan(broadcast) {
    azanQueue = []
    if (azanPlayer.running) azanPlayer.running = false
    if (broadcast) { azanStopAt = Date.now(); savePrayerState() }
  }

  Process {
    id: azanPlayer
    onExited: function(exitCode, exitStatus) {
      if (exitCode !== 0 && root.azanQueue.length > 0) root.playNextAzan()
      else root.azanQueue = []
    }
  }

  // ---------- Prayer pop-up ----------

  property bool popupOpen: false
  property string popupPrayer: ""
  property real popupTime: 0
  property real popupShownAt: 0

  function showPrayerPopup(name, time) {
    popupPrayer = name
    popupTime = time
    popupShownAt = Date.now()
    popupOpen = true
  }

  function dismissPrayerPopup() {
    popupOpen = false
    stopAzan(false)
  }

  // Created only while showing, so idle bars hold no window for it.
  Loader {
    active: root.popupOpen
    sourceComponent: PrayerPopup {
      title: strings.t("prayer.popup.title").arg(root.prayerName(root.popupPrayer))
      arabicName: Prayer.ARABIC[root.popupPrayer] || ""
      timeText: root.popupTime > 0 ? root.clock(root.popupTime) : ""
      detail: [root.prayerLocation ? root.prayerLocation.name : "", strings.t("prayer.method." + root.prayerOpts.method)]
        .filter(function(s) { return s !== "" }).join(" · ")
      hint: strings.t("prayer.popup.hint")
      closeText: strings.t("prayer.popup.close")
      stopText: strings.t("prayer.stop")
      azanPlaying: root.azanPlaying
      onDismissed: root.dismissPrayerPopup()
      onStopRequested: root.stopAzan(false)
      Component.onCompleted: shown = true
    }
  }

  // ---------- Actions ----------

  function addTask(title, dueText) {
    var clean = Model.cleanText(title, Model.MAX_TITLE)
    if (clean === "") return false
    var due = Model.parseDue(dueText, new Date())
    if (due === null) { dueError = strings.t("field.dueInvalid"); return false }
    dueError = ""
    var created = Date.now()
    commit(tasks.concat([{ id: Model.newId(created), title: clean, due: due, status: "open",
      assignee: "", reminded: due > 0 && due <= created, created: created }]))
    return true
  }

  function toggleDone(id) {
    var t = find(id)
    if (!t) return
    update(id, t.status === "done" ? { status: "open", assignee: "" } : { status: "done" })
  }

  function markDone(id) { if (find(id)) update(id, { status: "done" }) }

  function delegate(id, name) {
    var clean = Model.cleanText(name, Model.MAX_NAME)
    if (clean === "") return
    update(id, { status: "delegated", assignee: clean })
    delegatingId = ""
  }

  function reclaim(id) { update(id, { status: "open", assignee: "" }) }

  function snooze(id) {
    if (find(id)) update(id, { status: "open", due: Date.now() + 600000, reminded: false })
  }

  function remove(id) {
    commit(tasks.filter(function(t) { return t.id !== id }))
    if (delegatingId === id) delegatingId = ""
  }

  function clearDone() { commit(tasks.filter(function(t) { return t.status !== "done" })) }

  function find(id) {
    for (var i = 0; i < tasks.length; i++) if (tasks[i].id === id) return tasks[i]
    return null
  }

  // ---------- Reminders ----------

  // Ringtone: setting "sound" (absolute path to an audio file; "" = silent).
  // Played with pw-play straight from argv, so it sounds even under Do Not Disturb.
  readonly property string soundFile: {
    var s = setting("sound", "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga")
    s = typeof s === "string" ? s.trim() : ""
    return /^\/[^\u0000-\u001f]{1,512}$/.test(s) ? s : ""
  }

  function playSound() {
    if (soundFile !== "") Quickshell.execDetached(["pw-play", soundFile])
  }

  function dueLabel(t) {
    if (!(t.due > 0)) return ""
    var d = Model.describeDue(t.due, new Date(root.now))
    var time = d.date.toLocaleString(Qt.locale(Commons.I18n.formatLocale), "HH:mm")
    var text = d.day !== ""
      ? strings.t("day." + d.day).arg(time)
      : d.date.toLocaleString(Qt.locale(Commons.I18n.formatLocale), "ddd d MMM HH:mm")
    return Model.isOverdue(t, root.now) ? strings.t("due.overdue").arg(text) : text
  }

  function checkReminders() {
    if (!loaded || !remindsHere) return
    var due = Model.dueForReminder(tasks, Date.now())
    if (due.length === 0) return
    for (var i = 0; i < due.length; i++) notify(due[i])
    playSound()
    var ids = due.map(function(t) { return t.id })
    commit(tasks.map(function(t) {
      if (ids.indexOf(t.id) < 0) return t
      var copy = {}
      for (var k in t) copy[k] = t[k]
      copy.reminded = true
      return copy
    }))
  }

  // argv only, no shell. The toast renders text as plain text, and the body
  // starts with fixed words so a title can never be read as an option.
  function notify(t) {
    Quickshell.execDetached(["omarchy-notification-send", "--app-name", "Checklist",
      "-u", "critical", "-g", "\u{f0756}",
      strings.t("notify.headline"),
      strings.t("notify.body").arg(t.title).arg(dueLabel(t).replace(/^.*· /, "")),
      "--action", strings.t("notify.open"), "omarchy-shell", "local.checklist", "show",
      "--action", strings.t("notify.done"), "omarchy-shell", "local.checklist", "done", t.id,
      "--action", strings.t("notify.snooze"), "omarchy-shell", "local.checklist", "snooze", t.id])
  }

  Timer {
    interval: 15000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: { root.now = Date.now(); root.checkReminders() }
  }

  onOpenedChanged: if (opened) { now = Date.now(); delegatingId = ""; dueError = "" }

  ShellIpc {
    target: "local.checklist"

    function open(): void { root.open() }
    function show(): void { root.open() }
    function close(): void { root.close() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function add(title: string, due: string): void { root.addTask(title, due) }
    function done(id: string): void { root.markDone(id) }
    function snooze(id: string): void { root.snooze(id) }
    // Preview the pop-up and Azan for the next prayer.
    function azanTest(): void {
      var n = root.nextPrayer
      root.showPrayerPopup(n ? n.name : "dhuhr", n ? n.time : 0)
      root.playAzan(n ? n.name : "dhuhr")
    }
    function azanStop(): void { root.popupOpen = false; root.stopAzan(true) }
    function prayerTimes(): string {
      if (!root.prayerToday) return "no location"
      return Prayer.NAMES.map(function(p) {
        return p + " " + (root.prayerToday[p] ? root.clock(root.prayerToday[p]) : "--:--")
      }).join("\n")
    }
  }

  // ---------- Bar ----------

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property bool showCount: openCount > 0 && !button.vertical
  readonly property real openPanelIndicatorWidth: showCount ? button.glyphPaintedWidth : 0

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.overdueCount > 0 ? "\u{f0026}" : "\u{f0756}"
    labelText: root.showCount ? Commons.I18n.formatNumber(root.openCount) : ""
    slotSize: Style.bar.iconSlot * (root.showCount ? 2 : 1)
    tooltipText: root.nextPrayer
      ? strings.t("tooltip.prayer").arg(root.prayerName(root.nextPrayer.name)).arg(root.clock(root.nextPrayer.time))
      : strings.t("tooltip")
    onPressed: function(b) { root.toggle() }
  }

  // ---------- Panel ----------

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent ? panel.loadedContent.titleField : null
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: FocusScope {
      id: content
      property alias titleField: titleField
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      Keys.onEscapePressed: root.close()

      function submit() {
        if (root.addTask(titleField.text, dueField.text)) {
          titleField.text = ""
          dueField.text = ""
          titleField.forceActiveFocus()
        }
      }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(10)

        // ---------- Header ----------
        Column {
          width: parent.width
          spacing: Style.space(2)

          PlainText {
            text: strings.t("title")
            font.pixelSize: Style.font.title
            font.bold: true
          }

          PlainText {
            text: (root.openCount === 0 ? strings.t("summary.empty")
              : strings.tn("summary.open", root.openCount).arg(Commons.I18n.formatNumber(root.openCount))
                + (root.overdueCount > 0
                  ? " · " + strings.tn("summary.overdue", root.overdueCount).arg(Commons.I18n.formatNumber(root.overdueCount))
                  : "")).toUpperCase()
            color: root.overdueCount > 0 ? root.bar.urgent : Qt.darker(root.bar.foreground, 1.4)
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: 1.2
          }
        }

        // ---------- Prayer times ----------
        Column {
          width: parent.width
          spacing: Style.space(6)
          visible: root.prayerEnabled

          PlainText {
            visible: !root.prayerToday
            width: parent.width
            wrapMode: Text.Wrap
            text: strings.t("prayer.noLocation")
            opacity: 0.6
            font.pixelSize: Style.font.caption
          }

          Row {
            visible: !!root.prayerToday
            width: parent.width

            Repeater {
              model: Prayer.NAMES

              Column {
                required property string modelData
                readonly property real at: root.prayerToday && root.prayerToday[modelData] ? root.prayerToday[modelData] : 0
                readonly property bool isNext: !!root.nextPrayer && root.nextPrayer.name === modelData && root.nextPrayer.time === at
                width: parent.width / Prayer.NAMES.length
                spacing: Style.space(1)
                opacity: isNext ? 1 : modelData === "sunrise" ? 0.45 : at > 0 && at <= root.now ? 0.5 : 0.85

                PlainText {
                  width: parent.width
                  horizontalAlignment: Text.AlignHCenter
                  text: root.prayerName(modelData)
                  color: parent.isNext ? Commons.Color.accent : root.bar.foreground
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                }
                PlainText {
                  width: parent.width
                  horizontalAlignment: Text.AlignHCenter
                  text: parent.at > 0 ? root.clock(parent.at) : "--:--"
                  color: parent.isNext ? Commons.Color.accent : root.bar.foreground
                  font.pixelSize: Style.font.bodySmall
                  font.bold: parent.isNext
                }
              }
            }
          }

          Item {
            visible: !!root.prayerToday
            width: parent.width
            implicitHeight: Math.max(nextLine.implicitHeight, azanButton.height)

            PlainText {
              id: nextLine
              anchors.left: parent.left
              anchors.right: azanButton.left
              anchors.rightMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
              text: {
                if (!root.nextPrayer) return ""
                var s = strings.t("prayer.next").arg(root.prayerName(root.nextPrayer.name)).arg(root.untilText(root.nextPrayer.time))
                return root.prayerLocation && root.prayerLocation.name !== "" ? s + " · " + root.prayerLocation.name : s
              }
              opacity: 0.7
              font.pixelSize: Style.font.caption
            }

            PanelActionButton {
              id: azanButton
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              iconText: root.azanPlaying ? "\u{f04db}" : "\u{f040a}"
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              tooltipText: root.azanPlaying ? strings.t("prayer.stop") : strings.t("prayer.play")
              onClicked: root.azanPlaying ? root.stopAzan(true) : root.playAzan(root.nextPrayer ? root.nextPrayer.name : "dhuhr")
            }
          }
        }

        PanelSeparator { foreground: root.bar.foreground; visible: root.prayerEnabled }

        // ---------- Add form ----------
        Column {
          width: parent.width
          spacing: Style.space(6)

          TextField {
            id: titleField
            width: parent.width
            placeholderText: strings.t("field.task")
            maximumLength: Model.MAX_TITLE
            foreground: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.body
            Keys.onReturnPressed: content.submit()
            Keys.onEnterPressed: content.submit()
            Keys.onEscapePressed: root.close()
            Keys.onTabPressed: dueField.forceActiveFocus()
          }

          Row {
            width: parent.width
            spacing: Style.space(6)

            TextField {
              id: dueField
              width: parent.width - addButton.width - parent.spacing
              placeholderText: strings.t("field.due")
              maximumLength: 40
              foreground: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
              onTextChanged: root.dueError = ""
              Keys.onReturnPressed: content.submit()
              Keys.onEnterPressed: content.submit()
              Keys.onEscapePressed: root.close()
              Keys.onBacktabPressed: titleField.forceActiveFocus()
            }

            Button {
              id: addButton
              anchors.verticalCenter: dueField.verticalCenter
              iconText: "\u{f0415}"
              text: strings.t("action.add")
              fontSize: Style.font.bodySmall
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              bordered: true
              enabled: titleField.text.trim() !== ""
              onClicked: content.submit()
            }
          }

          Row {
            spacing: Style.space(4)
            Repeater {
              model: ["15m", "1h", "tonight", "tomorrow"]
              Button {
                required property string modelData
                text: strings.t("chip." + modelData)
                fontSize: Style.font.caption
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                verticalPadding: Style.space(2)
                bordered: true
                onClicked: {
                  dueField.text = modelData === "15m" ? "+15m" : modelData === "1h" ? "+1h"
                    : modelData === "tonight" ? "18:00" : "tomorrow 9:00"
                  titleField.forceActiveFocus()
                }
              }
            }
          }

          PlainText {
            visible: root.dueError !== ""
            width: parent.width
            text: root.dueError
            color: root.bar.urgent
            wrapMode: Text.Wrap
            font.pixelSize: Style.font.caption
          }
        }

        PanelSeparator { foreground: root.bar.foreground; visible: root.view.length > 0 }

        // ---------- Tasks ----------
        Flickable {
          id: list
          width: parent.width
          height: Math.min(rows.implicitHeight, Style.space(340))
          contentHeight: rows.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          visible: root.view.length > 0

          Column {
            id: rows
            width: list.width
            spacing: Style.space(4)

            Repeater {
              model: root.view

              Item {
                id: row
                required property var modelData
                readonly property var task: modelData
                readonly property bool isDone: task.status === "done"
                readonly property bool isDelegated: task.status === "delegated"
                readonly property bool overdue: Model.isOverdue(task, root.now)
                readonly property bool delegating: root.delegatingId === task.id
                width: rows.width
                implicitHeight: rowColumn.implicitHeight + Style.space(8)

                Rectangle {
                  anchors.fill: parent
                  radius: Style.space(4)
                  color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, rowHover.hovered ? 0.06 : 0)
                }
                HoverHandler { id: rowHover }

                Column {
                  id: rowColumn
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.leftMargin: Style.space(2)
                  anchors.rightMargin: Style.space(2)
                  spacing: Style.space(4)

                  Item {
                    width: parent.width
                    implicitHeight: Math.max(check.height, texts.implicitHeight)

                    PanelActionButton {
                      id: check
                      anchors.left: parent.left
                      anchors.verticalCenter: parent.verticalCenter
                      iconText: row.isDone ? "\u{f0135}" : "\u{f0130}"
                      foreground: root.bar.foreground
                      fontFamily: root.bar.fontFamily
                      tooltipText: row.isDone ? strings.t("action.reopen") : strings.t("action.done")
                      onClicked: root.toggleDone(row.task.id)
                    }

                    Column {
                      id: texts
                      anchors.left: check.right
                      anchors.leftMargin: Style.space(8)
                      anchors.right: actions.left
                      anchors.rightMargin: Style.space(6)
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: Style.space(1)

                      PlainText {
                        width: parent.width
                        text: row.task.title
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        font.pixelSize: Style.font.body
                        font.strikeout: row.isDone
                        opacity: row.isDone ? 0.5 : 1
                      }

                      PlainText {
                        width: parent.width
                        visible: text !== ""
                        text: {
                          var parts = []
                          if (row.isDelegated) parts.push(strings.t("delegated.to").arg(row.task.assignee))
                          var due = root.dueLabel(row.task)
                          if (due !== "") parts.push(due)
                          return parts.join(" · ")
                        }
                        elide: Text.ElideRight
                        font.pixelSize: Style.font.caption
                        color: row.overdue ? root.bar.urgent : root.bar.foreground
                        opacity: row.overdue ? 1 : 0.6
                      }
                    }

                    Row {
                      id: actions
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: Style.space(2)

                      PanelActionButton {
                        visible: !row.isDone
                        iconText: row.isDelegated ? "\u{f0b4c}" : "\u{f0b50}"
                        foreground: root.bar.foreground
                        fontFamily: root.bar.fontFamily
                        tooltipText: row.isDelegated ? strings.t("action.reclaim") : strings.t("action.delegate")
                        onClicked: {
                          if (row.isDelegated) root.reclaim(row.task.id)
                          else root.delegatingId = row.delegating ? "" : row.task.id
                        }
                      }

                      PanelActionButton {
                        iconText: "\u{f0a7a}"
                        foreground: root.bar.foreground
                        hoverColor: root.bar.urgent
                        fontFamily: root.bar.fontFamily
                        tooltipText: strings.t("action.delete")
                        onClicked: root.remove(row.task.id)
                      }
                    }
                  }

                  // Inline "delegate to" input.
                  Row {
                    visible: row.delegating
                    width: parent.width
                    spacing: Style.space(6)
                    leftPadding: check.width + Style.space(8)

                    TextField {
                      id: delegateField
                      width: parent.width - parent.leftPadding - confirmButton.width - parent.spacing
                      placeholderText: strings.t("field.delegate")
                      maximumLength: Model.MAX_NAME
                      foreground: root.bar.foreground
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      Keys.onReturnPressed: root.delegate(row.task.id, text)
                      Keys.onEnterPressed: root.delegate(row.task.id, text)
                      Keys.onEscapePressed: root.delegatingId = ""
                    }

                    Button {
                      id: confirmButton
                      anchors.verticalCenter: delegateField.verticalCenter
                      text: strings.t("action.confirm")
                      fontSize: Style.font.bodySmall
                      foreground: root.bar.foreground
                      fontFamily: root.bar.fontFamily
                      bordered: true
                      enabled: delegateField.text.trim() !== ""
                      onClicked: root.delegate(row.task.id, delegateField.text)
                    }

                    onVisibleChanged: if (visible) { delegateField.text = ""; delegateField.forceActiveFocus() }
                  }
                }
              }
            }
          }
        }

        // ---------- Footer ----------
        Row {
          visible: root.doneCount > 0
          spacing: Style.space(6)

          Button {
            text: root.showDone ? strings.t("action.hideDone")
              : strings.tn("action.showDone", root.doneCount).arg(Commons.I18n.formatNumber(root.doneCount))
            fontSize: Style.font.caption
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            bordered: true
            onClicked: root.showDone = !root.showDone
          }

          Button {
            text: strings.t("action.clearDone")
            fontSize: Style.font.caption
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            bordered: true
            onClicked: root.clearDone()
          }
        }
      }
    }
  }

  component PlainText: Text {
    textFormat: Text.PlainText
    color: root.bar.foreground
    font.family: root.bar.fontFamily
  }
}
