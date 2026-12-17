import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The card the bar widget opens. `w` is the widget, for its state, strings and actions.
Column {
  id: card
  property var w
  spacing: Style.space(12)

  readonly property color textColor: Commons.Color.popups.text
  readonly property color stateColor: w.qwen === "ready" ? Commons.Color.accent
    : w.qwen === "failed" || w.broken ? Commons.Color.urgent
    : textColor

  component PlainText: Text {
    textFormat: Text.PlainText
    color: card.textColor
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    width: card.width
    wrapMode: Text.Wrap
  }

  Item {
    width: parent.width
    height: Math.max(heading.implicitHeight, stateLabel.implicitHeight)
    PlainText {
      id: heading
      width: parent.width - stateLabel.implicitWidth - Style.space(8)
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: w.tr("title")
      font.pixelSize: Style.font.subtitle
      font.bold: true
      wrapMode: Text.NoWrap
      elide: Text.ElideRight
    }
    PlainText {
      id: stateLabel
      width: implicitWidth
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: w.broken ? w.tr("state.failed") : w.tr("state." + w.qwen)
      color: card.stateColor
      font.bold: true
      wrapMode: Text.NoWrap
    }
  }

  Column {
    width: parent.width
    spacing: Style.space(4)

    PlainText {
      text: w.broken ? w.tr("detail.broken")
        : w.qwen === "loading" ? w.tr("detail.loading").arg(w.duration(w.elapsed))
        : w.qwen === "unknown" ? ""
        : w.tr("detail." + w.qwen)
      visible: text !== ""
    }
    // Strata's latest loading step, or the last thing it said before failing.
    PlainText {
      text: w.step
      visible: !w.broken && w.step !== "" && (w.qwen === "loading" || w.qwen === "failed")
      opacity: 0.7
      font.pixelSize: Style.font.bodySmall
    }
    PlainText {
      text: w.gptoss === "loading" ? w.tr("detail.gptossLoading") : w.tr("detail.gptoss")
      visible: w.otherRunning && w.qwen !== "ready" && w.qwen !== "loading"
      opacity: 0.7
      font.pixelSize: Style.font.bodySmall
    }
  }

  // Use figures while it serves.
  Column {
    width: parent.width
    spacing: Style.space(4)
    visible: w.qwen === "ready" && !!w.stats

    readonly property var s: w.stats || {}

    PlainText {
      visible: parent.s.gpuUsed !== null && parent.s.gpuTotal !== null && parent.s.gpuTotal > 0
      text: w.tr("stats.gpu").arg(w.fmt(parent.s.gpuUsed / 1073741824, 1)).arg(w.fmt(parent.s.gpuTotal / 1073741824, 0))
      opacity: 0.85
    }
    PlainText {
      text: parent.s.active > 0 || parent.s.queued > 0
        ? w.tr("stats.working").arg(w.fmt(parent.s.active, 0)).arg(w.fmt(parent.s.queued, 0))
        : w.tr("stats.idle")
      opacity: 0.85
    }
    PlainText {
      visible: parent.s.speed !== null && parent.s.speed > 0
      text: w.tr("stats.speed").arg(w.fmt(parent.s.speed || 0, 1))
      opacity: 0.85
    }
    PlainText {
      visible: parent.s.requests !== null
      text: w.trn("stats.requests", parent.s.requests || 0).arg(w.fmt(parent.s.requests || 0, 0))
      opacity: 0.85
    }
  }

  Flow {
    width: parent.width
    spacing: Style.space(8)

    Button {
      visible: w.canStart || w.qwen === "unknown"
      iconText: "\u{F040A}"
      text: w.tr("action.start")
      bordered: true
      foreground: card.textColor
      onClicked: w.startQwen()
    }
    Button {
      visible: w.qwen === "ready" || w.qwen === "loading"
      iconText: "\u{F04DB}"
      text: w.tr("action.stop")
      bordered: true
      foreground: card.textColor
      onClicked: w.stopQwen()
    }
    Button {
      visible: w.qwen === "ready"
      iconText: "\u{F018D}"
      text: w.tr("action.code")
      bordered: true
      foreground: card.textColor
      onClicked: w.codeWithQwen()
    }
    Button {
      iconText: "\u{F09ED}"
      text: w.tr("action.log")
      bordered: true
      foreground: card.textColor
      onClicked: w.showLog()
    }
    Button {
      visible: w.hasGptoss && !w.otherRunning && w.gptoss !== "stopping"
      iconText: "\u{F04E1}"
      text: w.tr("action.gptoss")
      bordered: true
      foreground: card.textColor
      onClicked: w.startGptoss()
    }
    Button {
      visible: w.otherRunning
      iconText: "\u{F04DB}"
      text: w.tr("action.stopGptoss")
      bordered: true
      foreground: card.textColor
      onClicked: w.stopGptoss()
    }
  }
}
