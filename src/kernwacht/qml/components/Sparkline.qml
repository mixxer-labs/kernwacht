import QtQuick
import Kernwacht

// Seidenweicher Verlaufsgraph (Canvas) mit geglätteter Bezier-Kurve,
// sanftem Vertikal-Gradienten und leuchtendem Live-Punkt.
Canvas {
    id: root
    property var values: []
    property color lineColor: Theme.accent
    property real maxValue: 100
    property bool showTip: true

    onValuesChanged: requestPaint()
    onLineColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var d = root.values
        if (!d || d.length < 2)
            return
        var w = width, h = height
        if (w <= 2 || h <= 2)
            return
        var padY = 4
        var padX = showTip ? 5 : 1
        var drawW = w - padX
        var n = d.length
        var step = drawW / (n - 1)
        var max = Math.max(root.maxValue, 1)

        var pts = []
        for (var i = 0; i < n; ++i) {
            var v = Number(d[i] || 0)
            var x = i * step
            var y = h - padY - Math.min(1, Math.max(0, v / max)) * (h - padY * 2)
            pts.push({ x: x, y: y })
        }

        function traceSmooth() {
            ctx.moveTo(pts[0].x, pts[0].y)
            for (var k = 1; k < pts.length; ++k) {
                var xc = (pts[k - 1].x + pts[k].x) * 0.5
                var yc = (pts[k - 1].y + pts[k].y) * 0.5
                ctx.quadraticCurveTo(pts[k - 1].x, pts[k - 1].y, xc, yc)
            }
            var last = pts[pts.length - 1]
            ctx.lineTo(last.x, last.y)
        }

        // Weicher Flächen-Gradient
        var grad = ctx.createLinearGradient(0, 0, 0, h)
        grad.addColorStop(0.0, Qt.alpha(root.lineColor, 0.30))
        grad.addColorStop(1.0, Qt.alpha(root.lineColor, 0.01))
        ctx.beginPath()
        ctx.moveTo(pts[0].x, h)
        traceSmooth()
        ctx.lineTo(pts[pts.length - 1].x, h)
        ctx.closePath()
        ctx.fillStyle = grad
        ctx.fill()

        // Klare Kurve
        ctx.beginPath()
        traceSmooth()
        ctx.strokeStyle = root.lineColor
        ctx.lineWidth = 2.0
        ctx.lineCap = "round"
        ctx.lineJoin = "round"
        ctx.stroke()

        // Leuchtender Live-Punkt am rechten Ende
        if (root.showTip) {
            var tip = pts[pts.length - 1]
            ctx.beginPath()
            ctx.arc(tip.x, tip.y, 4.5, 0, Math.PI * 2)
            ctx.fillStyle = Qt.alpha(root.lineColor, 0.25)
            ctx.fill()
            ctx.beginPath()
            ctx.arc(tip.x, tip.y, 2.4, 0, Math.PI * 2)
            ctx.fillStyle = root.lineColor
            ctx.fill()
        }
    }
}
