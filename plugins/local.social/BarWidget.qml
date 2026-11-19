import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Social sites launcher.
//   left  = open every site, each as its own web-app window
//   right = popup listing the sites, to open just one (or all)
//
// Each launch goes through omarchy-launch-or-focus-webapp, so a site that is
// already open is focused instead of opened twice.
//
// The site list is fixed here on purpose: the URLs go straight into argv, with
// no shell and nothing read from config or the network.
Panel {
  id: root
  moduleName: "local.social"
  ipcTarget: "local.social"
  manageIpc: false

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // pattern: matched against window class/title to find an open window.
  readonly property var sites: [
    { name: "Facebook",     icon: "\u{f020c}", pattern: "facebook.com",     url: "https://www.facebook.com/" },
    { name: "Telegram Web", icon: "",    pattern: "web.telegram.org", url: "https://web.telegram.org/" },
    { name: "WhatsApp Web", icon: "\u{f05a3}", pattern: "web.whatsapp.com", url: "https://web.whatsapp.com/" },
    { name: "X",            icon: "\u{f0544}", pattern: "x.com",            url: "https://x.com/" },
    { name: "Reddit",       icon: "\u{f044d}", pattern: "reddit.com",       url: "https://www.reddit.com/" },
    { name: "YouTube",      icon: "\u{f05c3}", pattern: "youtube.com",      url: "https://www.youtube.com/" }
  ]

  // Keyboard cursor over the rows: 0..sites.length-1 are sites, the last is "Open all".
  property int cursor: 0
  property bool cursorActive: false
  readonly property int rowCount: sites.length + 1

  function launch(site) {
    Quickshell.execDetached(["omarchy-launch-or-focus-webapp", site.pattern, site.url])
  }

  function openOne(index) {
    if (index < 0 || index >= sites.length) return
    close()
    launch(sites[index])
  }

  property int nextSite: 0

  function openAll() {
    close()
    if (launcher.running) return
    nextSite = 0
    launchNext()
    launcher.start()
  }

  function launchNext() {
    if (nextSite >= sites.length) { launcher.stop(); return }
    launch(sites[nextSite++])
  }

  function activate(index) {
    if (index === sites.length) openAll()
    else openOne(index)
  }

  // Launches are staggered so the first browser process is up before the
  // rest arrive and hand their windows to it, instead of racing to start.
  Timer {
    id: launcher
    interval: 400
    repeat: true
    onTriggered: root.launchNext()
  }

  onOpenedChanged: if (opened) { cursor = 0; cursorActive = false }

  ShellIpc {
    target: "local.social"

    function open(): void { root.openAll() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: ""
    tooltipText: strings.t("tooltip")
    onPressed: function(b) {
      if (b === Qt.RightButton) root.toggle()
      else if (b === Qt.LeftButton) root.openAll()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(240))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        var step = dy !== 0 ? dy : dx
        root.cursor = (root.cursor + step + root.rowCount) % root.rowCount
      }
      onActivateRequested: root.activate(root.cursor)
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(10)

        Column {
          width: parent.width
          spacing: Style.space(2)

          PlainText {
            text: strings.t("panel.title")
            font.pixelSize: Style.font.title
            font.bold: true
          }

          PlainText {
            text: strings.t("panel.subtitle").toUpperCase()
            color: Qt.darker(root.bar.foreground, 1.4)
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: 1.2
          }
        }

        Column {
          width: parent.width
          spacing: Style.space(4)

          Repeater {
            model: root.sites

            Button {
              required property var modelData
              required property int index
              width: parent.width
              leftAlign: true
              iconText: modelData.icon
              text: modelData.name
              fontSize: Style.font.body
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              hasCursor: root.cursorActive && root.cursor === index
              onClicked: root.openOne(index)
              onHovered: function(h) { if (h) { root.cursorActive = true; root.cursor = index } }
            }
          }
        }

        PanelSeparator { foreground: root.bar.foreground }

        Button {
          width: parent.width
          iconText: "\u{f0f90}"
          text: strings.t("action.openAll")
          fontSize: Style.font.bodySmall
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
          bordered: true
          hasCursor: root.cursorActive && root.cursor === root.sites.length
          onClicked: root.openAll()
          onHovered: function(h) { if (h) { root.cursorActive = true; root.cursor = root.sites.length } }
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
