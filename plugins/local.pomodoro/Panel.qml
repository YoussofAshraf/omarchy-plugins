import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Pomodoro focus timer.
//
// Bar: tomato-timer icon, plus mm:ss while a session is running or paused.
//   left = panel · right = start/pause · middle = reset
// Panel: phase, countdown, progress, session dots, and Start/Pause · Reset · Skip.
//
// Settings (shell.json bar entry): focusMinutes (25), shortBreakMinutes (5),
// longBreakMinutes (15), sessionsBeforeLongBreak (4), autoStartNext (false),
// sound (path to a ringtone, default freedesktop complete.oga; "" = silent).
//
// Timing is anchored to a wall-clock end time, so the countdown never drifts
// with timer jitter. State lives in memory: a shell restart resets it.
Panel {
  id: root
  moduleName: "local.pomodoro"
  ipcTarget: "local.pomodoro"
  manageIpc: false

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property var durations: ({
    focusMinutes: Model.clampMinutes(setting("focusMinutes", 25), 25),
    shortBreakMinutes: Model.clampMinutes(setting("shortBreakMinutes", 5), 5),
    longBreakMinutes: Model.clampMinutes(setting("longBreakMinutes", 15), 15)
  })
  readonly property int sessionsBeforeLong: Model.clampCount(setting("sessionsBeforeLongBreak", 4), 4)
  readonly property bool autoStartNext: setting("autoStartNext", false) === true

  property string phase: "focus"          // "focus" | "short" | "long"
  property bool running: false
  property real endTime: 0                // epoch ms, valid while running
  property real pausedRemaining: -1       // ms left while paused; -1 = fresh phase
  property real now: Date.now()
  property int completedFocus: 0

  readonly property real phaseDuration: Model.phaseDurationMs(phase, durations)
  readonly property real remaining: running
    ? Math.max(0, endTime - now)
    : (pausedRemaining >= 0 ? pausedRemaining : phaseDuration)
  readonly property bool active: running || pausedRemaining >= 0
  readonly property real fraction: Model.progress(remaining, phaseDuration)
  readonly property string remainingText: localDigits(Model.formatRemaining(remaining))
  // Position within the current cycle of focus sessions (1-based).
  readonly property int cycleIndex: phase === "focus"
    ? (completedFocus % sessionsBeforeLong) + 1
    : (((completedFocus - 1) % sessionsBeforeLong) + sessionsBeforeLong) % sessionsBeforeLong + 1

  readonly property string phaseIcon: phase === "focus" ? "󱎫" : "󰾩"

  function localDigits(s) {
    return s.split("").map(function(c) { return c >= "0" && c <= "9" ? Commons.I18n.formatNumber(Number(c)) : c }).join("")
  }


  // Ringtone: setting "sound" (absolute path to an audio file; "" = silent).
  // Played with pw-play straight from argv, so it sounds even under Do Not Disturb.
  readonly property string soundFile: {
    var s = setting("sound", "/usr/share/sounds/freedesktop/stereo/complete.oga")
    s = typeof s === "string" ? s.trim() : ""
    return /^\/[^\u0000-\u001f]{1,512}$/.test(s) ? s : ""
  }

  function playSound() {
    if (soundFile !== "") Quickshell.execDetached(["pw-play", soundFile])
  }

  function phaseLabel(p) { return strings.t("phase." + p) }

  function start() {
    if (running) return
    var left = pausedRemaining >= 0 ? pausedRemaining : phaseDuration
    now = Date.now()
    endTime = now + left
    pausedRemaining = -1
    running = true
  }

  function pause() {
    if (!running) return
    now = Date.now()
    pausedRemaining = Math.max(0, endTime - now)
    running = false
  }

  function toggleRunning() { running ? pause() : start() }

  function reset() {
    running = false
    pausedRemaining = -1
    phase = "focus"
    completedFocus = 0
  }

  function advance(notify) {
    var finished = phase
    if (finished === "focus") completedFocus += 1
    phase = Model.nextPhase(finished, completedFocus, sessionsBeforeLong)
    running = false
    pausedRemaining = -1
    if (notify) {
      playSound()
      // Fixed argv, no shell: nothing user-controlled reaches a command line.
      Quickshell.execDetached(["notify-send", "-a", "Pomodoro", "-u", "normal",
        strings.t("notify.title"),
        finished === "focus" ? strings.t("notify.focusDone") : strings.t("notify.breakDone")])
    }
    if (autoStartNext) start()
  }

  function skip() { advance(false) }

  Timer {
    interval: 250
    repeat: true
    running: root.running
    onTriggered: {
      root.now = Date.now()
      if (root.endTime - root.now <= 0) root.advance(true)
    }
  }

  ShellIpc {
    target: "local.pomodoro"

    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function start(): void { root.start() }
    function pause(): void { root.pause() }
    function toggleRunning(): void { root.toggleRunning() }
    function reset(): void { root.reset() }
    function skip(): void { root.skip() }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property bool showLabel: root.active && !button.vertical
  readonly property real openPanelIndicatorWidth: showLabel ? button.glyphPaintedWidth : 0

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.phaseIcon
    labelText: root.showLabel ? root.remainingText : ""
    slotSize: Style.bar.iconSlot * (root.showLabel ? 3 : 1)
    opacity: root.active && !root.running ? 0.6 : 1
    tooltipText: strings.t("tooltip")
    onPressed: function(b) {
      if (b === Qt.RightButton) root.toggleRunning()
      else if (b === Qt.MiddleButton) root.reset()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(320))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onActivateRequested: root.toggleRunning()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(14)

        // ---------- Hero: icon · phase/status · countdown ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroTime.implicitHeight)

          PlainText {
            id: heroIcon
            text: root.phaseIcon
            font.pixelSize: Style.font.display
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          Column {
            id: heroLabels
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: heroTime.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            PlainText {
              text: root.phaseLabel(root.phase)
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
              width: parent.width
            }

            PlainText {
              text: (root.running ? strings.t("status.running")
                : root.active ? strings.t("status.paused")
                : strings.t("status.idle")).toUpperCase()
              color: Qt.darker(root.bar.foreground, 1.4)
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1.2
              elide: Text.ElideRight
              width: parent.width
            }
          }

          PlainText {
            id: heroTime
            text: root.remainingText
            font.pixelSize: Style.font.displayLarge
            font.bold: true
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        // ---------- Progress ----------
        Item {
          width: parent.width
          implicitHeight: Style.space(8)

          Rectangle {
            id: track
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.12)
          }

          Rectangle {
            anchors.left: track.left
            anchors.verticalCenter: track.verticalCenter
            height: track.height
            radius: track.radius
            color: root.bar.foreground
            width: Math.max(track.height, track.width * root.fraction)
            Behavior on width { NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic } }
          }
        }

        // ---------- Sessions ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(dots.implicitHeight, sessionText.implicitHeight)

          Row {
            id: dots
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            Repeater {
              model: root.sessionsBeforeLong
              Rectangle {
                required property int index
                readonly property bool done: index < root.cycleIndex - 1 || (index === root.cycleIndex - 1 && root.phase !== "focus")
                readonly property bool current: index === root.cycleIndex - 1 && root.phase === "focus"
                width: Style.space(8)
                height: width
                radius: width / 2
                color: done ? root.bar.foreground : "transparent"
                border.width: Math.max(1, Style.space(1))
                border.color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, current ? 1 : 0.4)
              }
            }
          }

          PlainText {
            id: sessionText
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: strings.tn("completed", root.completedFocus).arg(Commons.I18n.formatNumber(root.completedFocus))
            opacity: 0.6
            font.pixelSize: Style.font.bodySmall
          }
        }

        PanelSeparator { foreground: root.bar.foreground }

        // ---------- Controls ----------
        Row {
          id: controls
          width: parent.width
          spacing: Style.space(6)
          readonly property real cellWidth: (width - spacing * 2) / 3

          Button {
            width: controls.cellWidth
            iconText: root.running ? "󰏤" : "󰐊"
            text: root.running ? strings.t("action.pause")
              : root.active ? strings.t("action.resume") : strings.t("action.start")
            fontSize: Style.font.bodySmall
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            bordered: true
            active: root.running
            onClicked: root.toggleRunning()
          }

          Button {
            width: controls.cellWidth
            iconText: "󰑐"
            text: strings.t("action.reset")
            fontSize: Style.font.bodySmall
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            bordered: true
            onClicked: root.reset()
          }

          Button {
            width: controls.cellWidth
            iconText: "󰒭"
            text: strings.t("action.skip")
            fontSize: Style.font.bodySmall
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            bordered: true
            onClicked: root.skip()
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
