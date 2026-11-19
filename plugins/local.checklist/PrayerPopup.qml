import QtQuick
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Full-screen prayer-time pop-up on the focused monitor. It takes the
// keyboard while open so Esc works straight away; Esc, the Close button or a
// click outside the card dismisses it (and stops the Azan).
OverlayWindow {
  id: root

  property string title: ""        // "Time for Asr prayer"
  property string arabicName: ""   // "العصر"
  property string timeText: ""
  property string detail: ""       // place · method
  property string hint: ""
  property string closeText: ""
  property string stopText: ""
  property bool azanPlaying: false
  property string fontFamily: Style.font.family

  signal dismissed()
  signal stopRequested()

  WlrLayershell.namespace: "local-checklist-prayer"

  // The window maps hidden first; take focus once it's really there.
  onShownChanged: if (shown) Qt.callLater(function() { if (root.shown) keys.forceActiveFocus() })

  Rectangle {
    anchors.fill: parent
    color: Util.alpha(Commons.Color.background, 0.72)
    MouseArea { anchors.fill: parent; onClicked: root.dismissed() }
  }

  Item {
    id: keys
    anchors.fill: parent
    focus: true
    Keys.onEscapePressed: root.dismissed()
    Keys.onReturnPressed: root.dismissed()
    Keys.onEnterPressed: root.dismissed()
    Keys.onSpacePressed: if (root.azanPlaying) root.stopRequested()

    BorderSurface {
      id: card
      anchors.centerIn: parent
      width: Math.min(parent.width - Style.space(32), Style.space(440))
      height: card.contentTopInset + card.contentBottomInset + body.implicitHeight
      color: Commons.Color.popups.background
      borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(1, Style.space(2)))
      padding: Style.space(24)
      radius: Style.cornerRadius

      opacity: root.contentRevealed ? 1 : 0
      scale: root.contentRevealed ? 1 : 0.96
      Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
      Behavior on scale {
        NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }

      // Clicks on the card don't dismiss.
      MouseArea { anchors.fill: parent; onClicked: {} }

      Column {
        id: body
        x: card.contentLeftInset
        y: card.contentTopInset
        width: card.width - card.contentLeftInset - card.contentRightInset
        spacing: Style.space(10)

        PlainText {
          anchors.horizontalCenter: parent.horizontalCenter
          text: "\u{f1827}"
          color: Commons.Color.accent
          font.pixelSize: Style.font.displayLarge
        }

        PlainText {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: root.arabicName
          color: Commons.Color.accent
          font.family: ""   // system Arabic font; the mono UI font has no Arabic
          font.pixelSize: Style.font.display
          font.bold: true
        }

        PlainText {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.Wrap
          text: root.title
          font.pixelSize: Style.font.title
          font.bold: true
        }

        PlainText {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: root.timeText
          font.pixelSize: Style.font.display
        }

        PlainText {
          width: parent.width
          visible: text !== ""
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.Wrap
          text: root.detail
          opacity: 0.6
          font.pixelSize: Style.font.caption
        }

        Item { width: 1; height: Style.space(4) }

        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: Style.space(8)

          Button {
            visible: root.azanPlaying
            iconText: "\u{f04db}"
            text: root.stopText
            bordered: true
            foreground: Commons.Color.popups.text
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            onClicked: root.stopRequested()
          }

          Button {
            text: root.closeText
            bordered: true
            active: true
            foreground: Commons.Color.popups.text
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            onClicked: root.dismissed()
          }
        }

        PlainText {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: root.hint
          opacity: 0.45
          font.pixelSize: Style.font.caption
        }
      }
    }
  }

  component PlainText: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: root.fontFamily
  }
}
