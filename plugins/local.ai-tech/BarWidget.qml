import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One click opens every AI-benchmark and tech-news site as its own web-app
// window in the default browser. Each goes through
// omarchy-launch-or-focus-webapp, so a site that is already open is focused
// instead of opened twice.
//
// The site list is fixed here on purpose: the URLs go straight into argv, with
// no shell and nothing read from config or the network.
BarWidget {
  id: root
  moduleName: "local.ai-tech"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // pattern: matched against window class/title to find an open window.
  readonly property var sites: [
    // AI benchmarks and leaderboards
    { pattern: "lmarena.ai",           url: "https://lmarena.ai/leaderboard" },
    { pattern: "artificialanalysis.ai", url: "https://artificialanalysis.ai/" },
    { pattern: "epoch.ai",             url: "https://epoch.ai/benchmarks" },
    { pattern: "huggingface.co",       url: "https://huggingface.co/papers" },
    // Tech news
    { pattern: "news.ycombinator.com", url: "https://news.ycombinator.com/" },
    { pattern: "theverge.com",         url: "https://www.theverge.com/tech" },
    { pattern: "techcrunch.com",       url: "https://techcrunch.com/" },
    { pattern: "arstechnica.com",      url: "https://arstechnica.com/" }
  ]

  property int nextSite: 0

  function openAll() {
    if (launcher.running) return
    nextSite = 0
    launchNext()
    launcher.start()
  }

  function launchNext() {
    if (nextSite >= sites.length) { launcher.stop(); return }
    var site = sites[nextSite++]
    Quickshell.execDetached(["omarchy-launch-or-focus-webapp", site.pattern, site.url])
  }

  // Launches are staggered so the first browser process is up before the
  // rest arrive and hand their windows to it, instead of racing to start.
  Timer {
    id: launcher
    interval: 400
    repeat: true
    onTriggered: root.launchNext()
  }

  ShellIpc {
    target: "local.ai-tech"
    function open(): void { root.openAll() }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{f06a9}"
    tooltipText: strings.t("tooltip")
    onPressed: function(b) { if (b === Qt.LeftButton) root.openAll() }
  }
}
