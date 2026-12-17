import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The local Qwen4 model (Strata, strata-qwen4.service) in the bar: one click
// starts it, a card shows its progress and use, and stops or swaps it.
BarWidget {
  id: root
  moduleName: "noir.qwen"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string pluginDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")).replace(/\/$/, "")
  readonly property string home: Quickshell.env("HOME")

  // What watch.py last reported. "unknown" until its first line.
  property string qwen: "unknown"
  property string gptoss: "off"
  property real since: 0
  property string step: ""
  property bool broken: false
  // Off only to preview a state with `omarchy agent look plugin --set`.
  property bool follow: true

  property bool popupOpen: false
  function close() { popupOpen = false }

  // The latest `strata status`, read only while the card is open on a ready model.
  property var stats: null
  property real now: Date.now() / 1000

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  function tr(key) { return strings.t(key) }
  function trn(key, count) { return strings.tn(key, count) }
  function fmt(value, decimals) { return Commons.I18n.formatNumber(value, decimals) }

  readonly property int elapsed: since > 0 ? Math.max(0, Math.floor(now - since)) : 0
  function duration(seconds) {
    var s = seconds % 60
    return fmt(Math.floor(seconds / 60), 0) + ":" + (s < 10 ? fmt(0, 0) : "") + fmt(s, 0)
  }

  readonly property bool otherRunning: gptoss === "ready" || gptoss === "loading"
  readonly property bool canStart: qwen === "off" || qwen === "failed"
  readonly property bool hasGptoss: gptoss !== "none"

  // --- Following the services ----------------------------------------------

  function take(line) {
    var data
    try { data = JSON.parse(String(line).slice(0, 4096)) } catch (e) { return }
    var states = ["off", "loading", "ready", "stopping", "failed", "none"]
    if (!data || states.indexOf(data.qwen) < 0 || states.indexOf(data.gptoss) < 0) return
    root.broken = false
    root.qwen = data.qwen
    root.gptoss = data.gptoss
    root.since = typeof data.since === "number" && isFinite(data.since) ? data.since : 0
    root.step = typeof data.step === "string" ? data.step.slice(0, 160) : ""
    root.now = Date.now() / 1000
    if (data.qwen !== "ready") root.stats = null
    if (data.notify === "ready") notify("ready", "\u{F06A9}")
    else if (data.notify === "failed") notify("failed", "\u{F16A2}")
  }

  Process {
    id: watcher
    command: ["python3", "-I", root.pluginDir + "/watch.py"]
    running: root.follow
    stdout: SplitParser { onRead: function(line) { root.take(line) } }
    onExited: function(exitCode) {
      if (!root.follow) return
      root.broken = true
      retry.start()
    }
  }
  Timer { id: retry; interval: 5000; onTriggered: watcher.running = root.follow }

  // The loading clock; runs only while a model loads.
  Timer {
    interval: 1000
    repeat: true
    running: root.qwen === "loading"
    onTriggered: root.now = Date.now() / 1000
  }

  // Use figures for the card, only while it is open on a ready model.
  Process {
    id: statusReader
    command: ["strata", "status", "--url", "http://127.0.0.1:8081", "--json"]
    stdout: StdioCollector { onStreamFinished: root.stats = root.parseStats(String(text)) }
  }
  Timer {
    interval: 2000
    repeat: true
    triggeredOnStart: true
    running: root.popupOpen && root.qwen === "ready"
    onTriggered: if (!statusReader.running) statusReader.running = true
  }

  function num(value) { return typeof value === "number" && isFinite(value) ? value : null }
  function parseStats(raw) {
    var data
    try { data = JSON.parse(raw.slice(0, 200000)) } catch (e) { return null }
    var snap = data && data.ok ? data.snapshot : null
    if (!snap) return null
    var gpu = snap.devices && snap.devices.length ? snap.devices[0] : {}
    var work = snap.work || {}
    return {
      gpuUsed: num(gpu.mem_used),
      gpuTotal: num(gpu.mem_total),
      active: num(work.active) || 0,
      queued: num(work.queued) || 0,
      speed: snap.rates ? num(snap.rates.answer_tok_s) : null,
      requests: snap.totals ? num(snap.totals.requests) : null
    }
  }

  // --- Actions -------------------------------------------------------------

  function systemctl(verb, unit) {
    Quickshell.execDetached(["systemctl", "--user", verb, "--no-block", unit])
  }
  function startQwen() { systemctl("start", "strata-qwen4.service") }   // Conflicts= stops gpt-oss.
  function stopQwen() { systemctl("stop", "strata-qwen4.service") }
  function startGptoss() { systemctl("start", "llama-server.service") }
  function stopGptoss() { systemctl("stop", "llama-server.service") }
  function codeWithQwen() {
    Quickshell.execDetached(["omarchy-launch-terminal", "--dir=" + root.home, "claude-qwen"])
    close()
  }
  function showLog() {
    Quickshell.execDetached(["omarchy-launch-terminal", "journalctl", "--user", "-f", "-n", "60", "-u", "strata-qwen4.service"])
    close()
  }
  function notify(kind, glyph) {
    var args = ["omarchy-notification-send", "--app-name", "Qwen", "-g", glyph,
                "-u", kind === "ready" ? "low" : "normal",
                tr("notify." + kind), tr("notify." + kind + "Body")]
    if (kind === "ready")
      args = args.concat(["--action", tr("action.code"), "omarchy-launch-terminal", "--dir=" + root.home, "claude-qwen"])
    Quickshell.execDetached(args)
  }

  // --- The bar -------------------------------------------------------------

  readonly property string glyph: broken ? "\u{F05D6}"
    : qwen === "ready" ? "\u{F06A9}"
    : qwen === "loading" ? "\u{F051F}"
    : qwen === "stopping" ? "\u{F06AD}"
    : qwen === "failed" ? "\u{F16A2}"
    : otherRunning ? "\u{F167A}"
    : "\u{F167B}"

  readonly property string tooltip: broken ? tr("tooltip.broken")
    : qwen === "loading" ? tr("tooltip.loading").arg(duration(elapsed))
    : qwen === "off" && otherRunning ? tr("tooltip.offGptoss")
    : tr("tooltip." + qwen)

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.qwen === "loading" && !root.vertical && root.since > 0
      ? root.glyph + " " + root.duration(root.elapsed) : root.glyph
    dimmed: !root.broken && (root.qwen === "off" || root.qwen === "stopping" || root.qwen === "unknown" || root.qwen === "none")
    active: root.qwen === "failed" || root.broken
    tooltipText: root.tooltip
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.MiddleButton) {
        if (root.qwen === "ready") root.codeWithQwen()
      } else if (mouseButton === Qt.LeftButton && root.canStart && !root.broken) {
        root.startQwen()
      } else {
        root.popupOpen = !root.popupOpen
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(340))
    contentHeight: popup.fittedContentHeight(card.implicitHeight)

    Card { id: card; w: root; width: parent.width }
  }
}
