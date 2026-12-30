import QtQuick
import Kernwacht

// Einheitliche, ruhige Vektor-Icons im Apple-SF-Stil (1.6 px Linien).
Canvas {
    id: root
    property string name: "updates"
    property color color: Theme.text

    implicitWidth: 18
    implicitHeight: 18
    width: 18
    height: 18

    onNameChanged: requestPaint()
    onColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var s = Math.min(width, height) / 18.0
        ctx.save()
        ctx.scale(s, s)
        ctx.strokeStyle = root.color
        ctx.fillStyle = root.color
        ctx.lineWidth = 1.6
        ctx.lineCap = "round"
        ctx.lineJoin = "round"

        if (root.name === "updates") {
            ctx.beginPath()
            ctx.arc(9, 9, 6.2, -Math.PI * 0.72, Math.PI * 0.85, false)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(9, 5.4)
            ctx.lineTo(9, 11.4)
            ctx.moveTo(6.6, 9.2)
            ctx.lineTo(9, 11.6)
            ctx.lineTo(11.4, 9.2)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(4.2, 4.1)
            ctx.lineTo(4.3, 6.8)
            ctx.lineTo(6.9, 6.2)
            ctx.stroke()
        } else if (root.name === "apps") {
            var coords = [[2.5, 2.5], [10.3, 2.5], [2.5, 10.3], [10.3, 10.3]]
            for (var i = 0; i < coords.length; i++) {
                ctx.beginPath()
                ctx.roundedRect(coords[i][0], coords[i][1], 5.2, 5.2, 1.5, 1.5)
                ctx.stroke()
            }
        } else if (root.name === "resources") {
            ctx.beginPath()
            ctx.roundedRect(2.2, 3.0, 13.6, 12.0, 3.0, 3.0)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(4.0, 9.2)
            ctx.lineTo(6.3, 9.2)
            ctx.lineTo(7.8, 5.6)
            ctx.lineTo(10.0, 12.4)
            ctx.lineTo(11.6, 8.2)
            ctx.lineTo(12.4, 9.2)
            ctx.lineTo(14.0, 9.2)
            ctx.stroke()
        } else if (root.name === "care") {
            ctx.beginPath()
            ctx.moveTo(9.0, 2.2)
            ctx.quadraticCurveTo(9.5, 8.5, 15.8, 9.0)
            ctx.quadraticCurveTo(9.5, 9.5, 9.0, 15.8)
            ctx.quadraticCurveTo(8.5, 9.5, 2.2, 9.0)
            ctx.quadraticCurveTo(8.5, 8.5, 9.0, 2.2)
            ctx.closePath()
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(14.2, 4.0, 1.0, 0, Math.PI * 2)
            ctx.fill()
        } else if (root.name === "settings") {
            ctx.beginPath()
            ctx.moveTo(2.5, 5.5); ctx.lineTo(5.5, 5.5)
            ctx.moveTo(9.5, 5.5); ctx.lineTo(15.5, 5.5)
            ctx.moveTo(2.5, 12.5); ctx.lineTo(10.0, 12.5)
            ctx.moveTo(14.0, 12.5); ctx.lineTo(15.5, 12.5)
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(7.5, 5.5, 2.0, 0, Math.PI * 2)
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(12.0, 12.5, 2.0, 0, Math.PI * 2)
            ctx.stroke()
        } else if (root.name === "today") {
            ctx.beginPath()
            ctx.arc(9, 9, 3.4, 0, Math.PI * 2)
            ctx.stroke()
            var rays = 8
            for (var r = 0; r < rays; r++) {
                var a = (Math.PI * 2 * r) / rays
                ctx.beginPath()
                ctx.moveTo(9 + Math.cos(a) * 5.4, 9 + Math.sin(a) * 5.4)
                ctx.lineTo(9 + Math.cos(a) * 7.2, 9 + Math.sin(a) * 7.2)
                ctx.stroke()
            }
        } else if (root.name === "activity" || root.name === "task") {
            ctx.beginPath()
            ctx.moveTo(1.8, 9.0)
            ctx.lineTo(5.2, 9.0)
            ctx.lineTo(7.0, 4.8)
            ctx.lineTo(9.8, 13.2)
            ctx.lineTo(11.6, 7.6)
            ctx.lineTo(12.8, 9.0)
            ctx.lineTo(16.2, 9.0)
            ctx.stroke()
        } else if (root.name === "checkcircle") {
            ctx.beginPath()
            ctx.arc(9, 9, 6.75, 0, Math.PI * 2)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(6.6, 9.3)
            ctx.lineTo(8.175, 10.875)
            ctx.lineTo(11.475, 7.425)
            ctx.stroke()
        } else if (root.name === "search") {
            ctx.beginPath()
            ctx.arc(8, 8, 5.0, 0, Math.PI * 2)
            ctx.moveTo(11.8, 11.8)
            ctx.lineTo(15.2, 15.2)
            ctx.stroke()
        } else if (root.name === "command") {
            ctx.beginPath()
            ctx.roundedRect(6.2, 6.2, 5.6, 5.6, 0.8, 0.8)
            ctx.stroke()
            var loops = [[4.3, 4.3], [13.7, 4.3], [4.3, 13.7], [13.7, 13.7]]
            for (var c = 0; c < loops.length; c++) {
                ctx.beginPath()
                ctx.arc(loops[c][0], loops[c][1], 1.9, 0, Math.PI * 2)
                ctx.stroke()
            }
        } else if (root.name === "bolt") {
            ctx.beginPath()
            ctx.moveTo(10.2, 2.0)
            ctx.lineTo(4.2, 10.0)
            ctx.lineTo(8.8, 10.0)
            ctx.lineTo(7.8, 16.0)
            ctx.lineTo(13.8, 8.0)
            ctx.lineTo(9.2, 8.0)
            ctx.closePath()
            ctx.stroke()
        } else if (root.name === "shield") {
            ctx.beginPath()
            ctx.moveTo(9.0, 2.2)
            ctx.lineTo(14.5, 4.6)
            ctx.lineTo(14.5, 9.2)
            ctx.quadraticCurveTo(14.5, 13.4, 9.0, 15.8)
            ctx.quadraticCurveTo(3.5, 13.4, 3.5, 9.2)
            ctx.lineTo(3.5, 4.6)
            ctx.closePath()
            ctx.stroke()
        } else if (root.name === "clock") {
            ctx.beginPath()
            ctx.arc(9, 9, 6.4, 0, Math.PI * 2)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(9, 5.2)
            ctx.lineTo(9, 9.2)
            ctx.lineTo(11.8, 10.8)
            ctx.stroke()
        } else if (root.name === "folder") {
            ctx.beginPath()
            ctx.moveTo(2.4, 5.2)
            ctx.lineTo(7.2, 5.2)
            ctx.lineTo(8.8, 7.0)
            ctx.lineTo(15.6, 7.0)
            ctx.lineTo(15.6, 14.0)
            ctx.lineTo(2.4, 14.0)
            ctx.closePath()
            ctx.stroke()
        } else if (root.name === "power") {
            ctx.beginPath()
            ctx.arc(9, 9.6, 5.4, -Math.PI * 0.25, Math.PI * 1.25, false)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(9, 2.8)
            ctx.lineTo(9, 8.2)
            ctx.stroke()
        } else if (root.name === "keyboard") {
            ctx.beginPath()
            ctx.roundedRect(2.0, 4.4, 14.0, 9.2, 2.0, 2.0)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(4.6, 7.6); ctx.lineTo(5.6, 7.6)
            ctx.moveTo(8.5, 7.6); ctx.lineTo(9.5, 7.6)
            ctx.moveTo(12.4, 7.6); ctx.lineTo(13.4, 7.6)
            ctx.moveTo(5.2, 10.8); ctx.lineTo(12.8, 10.8)
            ctx.stroke()
        } else if (root.name === "versions") {
            ctx.beginPath()
            ctx.moveTo(9.0, 2.5)
            ctx.lineTo(15.2, 6.0)
            ctx.lineTo(9.0, 9.5)
            ctx.lineTo(2.8, 6.0)
            ctx.closePath()
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(2.8, 9.5); ctx.lineTo(9.0, 13.0); ctx.lineTo(15.2, 9.5)
            ctx.moveTo(2.8, 12.7); ctx.lineTo(9.0, 16.0); ctx.lineTo(15.2, 12.7)
            ctx.stroke()
        }
        ctx.restore()
    }
}
