import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

BarWidget {
  id: root
  moduleName: "uvindu.iem-tuner"

  implicitWidth: root.vertical ? root.barSize : button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool popupOpen: false
  property bool eqActive: false
  property bool busy: false
  property string targetSink: ""
  property string activePreset: "Flat"
  property var sinks: []
  property var eqBands: Model.cloneBands(Model.PRESETS[0].bands)
  property int selectedBand: 0

  readonly property string ctlScript: Qt.resolvedUrl("iem-tuner-ctl.py").toString().replace("file://", "")

  function close() {
    popupOpen = false
  }

  function currentSinkLabel() {
    for (var i = 0; i < sinks.length; i++) {
      if (sinks[i].name === targetSink) {
        return Model.sanitizePlain(sinks[i].description)
      }
    }
    return strings.t("target.none")
  }

  function refreshStatus() {
    if (!statusProc.running) statusProc.running = true
  }

  function applyState(immediate) {
    if (immediate) {
      eqApplyTimer.stop()
      dispatchApply()
    } else {
      eqApplyTimer.restart()
    }
  }

  function dispatchApply() {
    var payload = JSON.stringify({
      enabled: root.eqActive,
      targetSink: root.targetSink,
      preset: root.activePreset,
      bands: root.eqBands
    })
    applyProc.command = ["python3", root.ctlScript, "apply", payload]
    if (!applyProc.running) {
      applyProc.running = true
    }
  }

  function toggleEq() {
    root.eqActive = !root.eqActive
    applyState(true)
  }

  function selectPreset(presetObj) {
    root.activePreset = presetObj.name
    root.eqBands = Model.cloneBands(presetObj.bands)
    if (!root.eqActive) root.eqActive = true
    chart.redraw()
    applyState(true)
  }

  function cycleTargetSink() {
    if (!sinks || sinks.length === 0) return
    var idx = -1
    for (var i = 0; i < sinks.length; i++) {
      if (sinks[i].name === root.targetSink) {
        idx = i
        break
      }
    }
    var next = sinks[(idx + 1) % sinks.length]
    root.targetSink = next.name
    applyState(true)
  }

  function updateBand(index, freq, gain, q) {
    if (index < 0 || index >= root.eqBands.length) return
    var next = Model.cloneBands(root.eqBands)
    if (freq !== undefined) next[index].freq = Math.max(20, Math.min(20000, Math.round(freq)))
    if (gain !== undefined) next[index].gain = Math.max(-12, Math.min(12, Math.round(gain * 10) / 10))
    if (q !== undefined) next[index].q = Math.max(0.3, Math.min(10, Math.round(q * 100) / 100))
    root.eqBands = next
    root.activePreset = "Custom"
    chart.redraw()
    applyState(false)
  }

  function ingestStatusJson(raw) {
    try {
      var data = JSON.parse(String(raw))
      if (typeof data.enabled === "boolean") root.eqActive = data.enabled
      if (typeof data.targetSink === "string") root.targetSink = data.targetSink
      if (typeof data.preset === "string") root.activePreset = data.preset
      if (Array.isArray(data.sinks)) root.sinks = data.sinks
      if (Array.isArray(data.bands) && data.bands.length === 8) {
        root.eqBands = Model.cloneBands(data.bands)
      }
      chart.redraw()
    } catch (e) {
      // Ignore malformed status output
    }
  }

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  WidgetButton {
    id: button
    anchors.top: root.vertical ? (root.fixedEdge === "start" ? parent.top : undefined) : parent.top
    anchors.bottom: root.vertical ? (root.fixedEdge === "end" ? parent.bottom : undefined) : parent.bottom
    anchors.verticalCenter: root.vertical && root.fixedEdge !== "start" && root.fixedEdge !== "end"
      ? parent.verticalCenter : undefined
    anchors.left: !root.vertical && root.fixedEdge === "start" ? parent.left : undefined
    anchors.right: !root.vertical && root.fixedEdge === "end" ? parent.right : undefined
    anchors.horizontalCenter: root.vertical || (root.fixedEdge !== "start" && root.fixedEdge !== "end")
      ? parent.horizontalCenter : undefined
    width: root.vertical ? root.barSize : implicitWidth
    height: root.vertical ? implicitHeight : parent.height
    bar: root.bar
    active: root.eqActive
    text: root.vertical
      ? "󱑽"
      : (root.eqActive ? "󱑽 " + Model.sanitizePlain(root.activePreset) : "󱑽")
    tooltipText: root.eqActive
      ? strings.t("tooltip.active").arg(Model.sanitizePlain(root.activePreset))
      : strings.t("tooltip.bypass").arg(Model.sanitizePlain(root.activePreset))
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.toggleEq()
      } else {
        root.popupOpen = !root.popupOpen
        if (root.popupOpen) root.refreshStatus()
      }
    }
  }

  Process {
    id: statusProc
    running: false
    command: ["python3", root.ctlScript, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.ingestStatusJson(text)
    }
  }

  Process {
    id: applyProc
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (String(text).trim().length > 0) root.ingestStatusJson(text)
      }
    }
  }

  Timer {
    id: eqApplyTimer
    interval: 80
    repeat: false
    onTriggered: root.dispatchApply()
  }

  Component.onCompleted: refreshStatus()

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(390))
    contentHeight: popup.fittedContentHeight(mainCol.implicitHeight)

    Column {
      id: mainCol
      width: parent.width
      spacing: Style.space(10)

      // Header row: Title + Flatten + EQ Toggle
      Row {
        width: parent.width
        spacing: Style.space(8)

        Text {
          textFormat: Text.PlainText
          text: strings.t("title")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width - flattenBtn.width - eqSwitch.width - statusBadge.width - Style.space(24)
          elide: Text.ElideRight
        }

        Text {
          id: statusBadge
          textFormat: Text.PlainText
          text: root.eqActive ? strings.t("status.active") : strings.t("status.bypass")
          color: root.eqActive ? Commons.Color.accent : Commons.Color.popups.text
          opacity: root.eqActive ? 1.0 : 0.55
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
          anchors.verticalCenter: parent.verticalCenter
        }

        Button {
          id: flattenBtn
          text: strings.t("action.reset")
          bordered: true
          anchors.verticalCenter: parent.verticalCenter
          onClicked: root.selectPreset(Model.PRESETS[0])
        }

        ToggleSwitch {
          id: eqSwitch
          checked: root.eqActive
          anchors.verticalCenter: parent.verticalCenter
          onToggled: root.toggleEq()
        }
      }

      // Connected IEM / Output Sink selector
      Button {
        width: parent.width
        bordered: true
        text: strings.t("target.label") + ": " + root.currentSinkLabel()
        onClicked: root.cycleTargetSink()
      }

      // Target curve presets
      Flow {
        width: parent.width
        spacing: Style.space(6)

        Repeater {
          model: Model.PRESETS
          Button {
            required property var modelData
            text: modelData.name
            bordered: true
            selected: root.activePreset === modelData.name
            onClicked: root.selectPreset(modelData)
          }
        }
      }

      // Frequency Response Chart (20 Hz - 20 kHz, -12 to +12 dB)
      Rectangle {
        width: parent.width
        height: Style.space(150)
        radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : 0
        color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.05)
        border.width: 1
        border.color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.14)

        EqChart {
          id: chart
          anchors.fill: parent
          anchors.margins: Style.space(4)
          bands: root.eqBands
          selectedBand: root.selectedBand
          eqActive: root.eqActive
          onBandSelected: function(idx) { root.selectedBand = idx }
          onBandEdited: function(idx, freq, gain) { root.updateBand(idx, freq, gain, undefined) }
        }
      }

      // Band selector pills
      Row {
        width: parent.width
        spacing: Style.space(4)

        Repeater {
          model: root.eqBands.length
          Button {
            required property int index
            readonly property var bandData: root.eqBands[index]
            width: (parent.width - Style.space(4) * (root.eqBands.length - 1)) / root.eqBands.length
            bordered: true
            selected: root.selectedBand === index
            text: Model.formatFreqShort(bandData.freq)
            onClicked: root.selectedBand = index
          }
        }
      }

      // Selected Band Fine-Tuning Sliders
      Column {
        width: parent.width
        spacing: Style.space(4)
        readonly property var sel: root.eqBands[root.selectedBand] || Model.PRESETS[0].bands[0]

        // Gain slider (-12 to +12 dB)
        Row {
          width: parent.width
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: strings.t("band.gain")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            width: Style.space(38)
            anchors.verticalCenter: parent.verticalCenter
          }

          PanelSlider {
            width: parent.width - Style.space(38) - Style.space(58) - Style.space(16)
            bar: root.bar
            minimum: -12.0
            maximum: 12.0
            step: 0.5
            value: root.eqBands[root.selectedBand].gain
            onMoved: function(v) { root.updateBand(root.selectedBand, undefined, v, undefined) }
            onRightClicked: root.updateBand(root.selectedBand, undefined, 0.0, undefined)
          }

          Text {
            textFormat: Text.PlainText
            text: (root.eqBands[root.selectedBand].gain > 0 ? "+" : "") + Commons.I18n.formatNumber(root.eqBands[root.selectedBand].gain, 1) + " dB"
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignRight
            width: Style.space(58)
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        // Frequency slider (log-mapped 20 Hz - 20 kHz)
        Row {
          width: parent.width
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: strings.t("band.freq")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            width: Style.space(38)
            anchors.verticalCenter: parent.verticalCenter
          }

          PanelSlider {
            width: parent.width - Style.space(38) - Style.space(58) - Style.space(16)
            bar: root.bar
            minimum: 0.0
            maximum: 1.0
            step: 0.005
            value: (Math.log(Math.max(20, root.eqBands[root.selectedBand].freq)) - Math.log(20)) / (Math.log(20000) - Math.log(20))
            onMoved: function(t) {
              var f = Math.round(20 * Math.pow(1000, t))
              root.updateBand(root.selectedBand, f, undefined, undefined)
            }
          }

          Text {
            textFormat: Text.PlainText
            text: Commons.I18n.formatNumber(Math.round(root.eqBands[root.selectedBand].freq)) + " Hz"
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignRight
            width: Style.space(58)
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        // Q factor slider (0.3 - 10.0)
        Row {
          width: parent.width
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: strings.t("band.q")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            width: Style.space(38)
            anchors.verticalCenter: parent.verticalCenter
          }

          PanelSlider {
            width: parent.width - Style.space(38) - Style.space(58) - Style.space(16)
            bar: root.bar
            minimum: 0.3
            maximum: 10.0
            step: 0.1
            value: root.eqBands[root.selectedBand].q
            onMoved: function(v) { root.updateBand(root.selectedBand, undefined, undefined, v) }
          }

          Text {
            textFormat: Text.PlainText
            text: Commons.I18n.formatNumber(root.eqBands[root.selectedBand].q, 2)
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignRight
            width: Style.space(58)
            anchors.verticalCenter: parent.verticalCenter
          }
        }
      }
    }
  }
}
