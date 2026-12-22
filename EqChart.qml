import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

Item {
  id: root

  property var bands: []
  property int selectedBand: 0
  property bool eqActive: true
  property color accentColor: Commons.Color.accent
  property color textColor: Commons.Color.popups.text

  signal bandSelected(int index)
  signal bandEdited(int index, real freq, real gain)

  readonly property real minFreq: 20.0
  readonly property real maxFreq: 20000.0
  readonly property real minDb: -12.0
  readonly property real maxDb: 12.0

  readonly property real padLeft: Style.space(28)
  readonly property real padRight: Style.space(10)
  readonly property real padTop: Style.space(10)
  readonly property real padBottom: Style.space(18)

  function plotWidth() {
    return Math.max(1, width - padLeft - padRight)
  }

  function plotHeight() {
    return Math.max(1, height - padTop - padBottom)
  }

  function freqToX(f) {
    var clamped = Math.max(minFreq, Math.min(maxFreq, f))
    var t = (Math.log(clamped) - Math.log(minFreq)) / (Math.log(maxFreq) - Math.log(minFreq))
    return padLeft + t * plotWidth()
  }

  function xToFreq(x) {
    var t = Math.max(0.0, Math.min(1.0, (x - padLeft) / plotWidth()))
    return minFreq * Math.pow(maxFreq / minFreq, t)
  }

  function dbToY(db) {
    var clamped = Math.max(minDb, Math.min(maxDb, db))
    var t = (maxDb - clamped) / (maxDb - minDb)
    return padTop + t * plotHeight()
  }

  function yToDb(y) {
    var t = Math.max(0.0, Math.min(1.0, (y - padTop) / plotHeight()))
    return maxDb - t * (maxDb - minDb)
  }

  function redraw() {
    canvas.requestPaint()
  }

  onBandsChanged: redraw()
  onSelectedBandChanged: redraw()
  onEqActiveChanged: redraw()
  onWidthChanged: redraw()
  onHeightChanged: redraw()

  Canvas {
    id: canvas
    anchors.fill: parent
    antialiasing: true

    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)

      var pw = root.plotWidth()
      var ph = root.plotHeight()
      var x0 = root.padLeft
      var y0 = root.padTop
      var x1 = x0 + pw
      var y1 = y0 + ph

      var cText = root.textColor
      var cAccent = root.accentColor

      // Grid frequencies & dB lines
      var gridFreqs = [20, 50, 100, 200, 500, 1000, 2000, 5000, 10000, 20000]
      var labelFreqs = { 20: "20", 100: "100", 500: "500", 1000: "1k", 5000: "5k", 20000: "20k" }
      var gridDbs = [-12, -6, 0, 6, 12]

      ctx.font = Math.max(9, Math.round(Style.font.caption * 0.85)) + "px " + Style.font.family

      for (var i = 0; i < gridFreqs.length; i++) {
        var gf = gridFreqs[i]
        var gx = root.freqToX(gf)
        ctx.strokeStyle = Qt.rgba(cText.r, cText.g, cText.b, 0.10)
        ctx.lineWidth = 1
        ctx.beginPath()
        ctx.moveTo(gx, y0)
        ctx.lineTo(gx, y1)
        ctx.stroke()

        if (labelFreqs[gf]) {
          ctx.fillStyle = Qt.rgba(cText.r, cText.g, cText.b, 0.55)
          ctx.textAlign = gf === 20 ? "left" : (gf === 20000 ? "right" : "center")
          ctx.fillText(labelFreqs[gf], gx, y1 + Style.space(12))
        }
      }

      for (var j = 0; j < gridDbs.length; j++) {
        var db = gridDbs[j]
        var gy = root.dbToY(db)
        ctx.strokeStyle = db === 0
          ? Qt.rgba(cText.r, cText.g, cText.b, 0.28)
          : Qt.rgba(cText.r, cText.g, cText.b, 0.10)
        ctx.lineWidth = 1
        ctx.beginPath()
        ctx.moveTo(x0, gy)
        ctx.lineTo(x1, gy)
        ctx.stroke()

        if (db === 12 || db === 0 || db === -12) {
          ctx.fillStyle = Qt.rgba(cText.r, cText.g, cText.b, 0.55)
          ctx.textAlign = "right"
          ctx.fillText((db > 0 ? "+" : "") + db, x0 - Style.space(4), gy + 3)
        }
      }

      if (!root.bands || root.bands.length === 0) return

      // Selected band individual curve (subtle)
      if (root.selectedBand >= 0 && root.selectedBand < root.bands.length) {
        var selBand = root.bands[root.selectedBand]
        ctx.strokeStyle = Qt.rgba(cAccent.r, cAccent.g, cAccent.b, root.eqActive ? 0.35 : 0.18)
        ctx.lineWidth = 1.25
        ctx.beginPath()
        var stepsSel = 120
        for (var s = 0; s <= stepsSel; s++) {
          var px = x0 + (s / stepsSel) * pw
          var pf = root.xToFreq(px)
          var py = root.dbToY(Model.biquadDb(selBand, pf, 48000.0))
          if (s === 0) ctx.moveTo(px, py)
          else ctx.lineTo(px, py)
        }
        ctx.stroke()
      }

      // Total summed EQ response curve + fill
      var steps = 160
      var yZero = root.dbToY(0)
      var pts = []
      for (var k = 0; k <= steps; k++) {
        var cx = x0 + (k / steps) * pw
        var cf = root.xToFreq(cx)
        var cdb = Model.totalResponseDb(root.bands, cf)
        var cy = root.dbToY(cdb)
        pts.push({ x: cx, y: cy })
      }

      ctx.beginPath()
      ctx.moveTo(pts[0].x, yZero)
      for (var m = 0; m < pts.length; m++) {
        ctx.lineTo(pts[m].x, pts[m].y)
      }
      ctx.lineTo(pts[pts.length - 1].x, yZero)
      ctx.closePath()
      ctx.fillStyle = Qt.rgba(cAccent.r, cAccent.g, cAccent.b, root.eqActive ? 0.18 : 0.07)
      ctx.fill()

      ctx.beginPath()
      for (var n = 0; n < pts.length; n++) {
        if (n === 0) ctx.moveTo(pts[n].x, pts[n].y)
        else ctx.lineTo(pts[n].x, pts[n].y)
      }
      ctx.strokeStyle = root.eqActive
        ? cAccent
        : Qt.rgba(cText.r, cText.g, cText.b, 0.45)
      ctx.lineWidth = 2.2
      ctx.stroke()

      // Interactive band nodes
      for (var bIdx = 0; bIdx < root.bands.length; bIdx++) {
        var b = root.bands[bIdx]
        var bx = root.freqToX(b.freq)
        var by = root.dbToY(b.gain)
        var isSel = bIdx === root.selectedBand

        ctx.beginPath()
        ctx.arc(bx, by, isSel ? 6 : 4.5, 0, Math.PI * 2)
        ctx.fillStyle = isSel
          ? cAccent
          : Qt.rgba(cText.r, cText.g, cText.b, root.eqActive ? 0.85 : 0.45)
        ctx.fill()

        if (isSel) {
          ctx.beginPath()
          ctx.arc(bx, by, 9, 0, Math.PI * 2)
          ctx.strokeStyle = Qt.rgba(cAccent.r, cAccent.g, cAccent.b, 0.55)
          ctx.lineWidth = 1.5
          ctx.stroke()
        }
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    preventStealing: true

    property int dragIndex: -1

    function pickNearestBand(mx, my) {
      if (!root.bands || root.bands.length === 0) return -1
      var best = -1
      var bestDist = 1e9
      for (var i = 0; i < root.bands.length; i++) {
        var bx = root.freqToX(root.bands[i].freq)
        var by = root.dbToY(root.bands[i].gain)
        var dx = mx - bx
        var dy = my - by
        var d = dx * dx + dy * dy
        if (d < bestDist) {
          bestDist = d
          best = i
        }
      }
      return best
    }

    onPressed: function(mouse) {
      var idx = pickNearestBand(mouse.x, mouse.y)
      if (idx >= 0) {
        dragIndex = idx
        root.bandSelected(idx)
        var f = Math.round(root.xToFreq(mouse.x))
        var g = Math.round(root.yToDb(mouse.y) * 10.0) / 10.0
        root.bandEdited(idx, f, g)
      }
    }

    onPositionChanged: function(mouse) {
      if (pressed && dragIndex >= 0) {
        var f = Math.round(root.xToFreq(mouse.x))
        var g = Math.round(root.yToDb(mouse.y) * 10.0) / 10.0
        root.bandEdited(dragIndex, f, g)
      }
    }

    onReleased: dragIndex = -1
  }
}
