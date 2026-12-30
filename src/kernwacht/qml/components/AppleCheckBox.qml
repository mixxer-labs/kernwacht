import QtQuick
import QtQuick.Layouts
import Kernwacht

// Apple-Style abgerundete Checkbox mit weichem Häkchen und Druck-Animation.
// Zugänglich: Tastatur (Tab + Leertaste/Enter), Fokus-Ring, Screenreader.
// Zustand nie selbst setzen — nur toggled(!checked) emittieren.
Item {
    id: root
    property bool checked: false
    property string text: ""
    property string accessibleName: ""
    signal toggled(bool checked)

    implicitWidth: row.implicitWidth
    implicitHeight: Math.max(22, row.implicitHeight)
    focus: true
    activeFocusOnTab: enabled
    Accessible.role: Accessible.CheckBox
    Accessible.name: root.accessibleName.length > 0 ? root.accessibleName : (root.text.length > 0 ? root.text : "Auswahl")
    Accessible.checked: root.checked

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: 10
        color: "transparent"
        border.color: Theme.accent
        border.width: 2
        visible: root.activeFocus
    }

    RowLayout {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.text.length > 0 ? 10 : 0

        Rectangle {
            id: box
            width: 20
            height: 20
            radius: 6
            color: root.checked ? Theme.accent
                 : ma.containsMouse ? Theme.surfaceHover : Theme.surfaceGrouped
            border.color: root.checked ? Theme.accent : Theme.hairlineEffective
            border.width: 1
            scale: ma.pressed ? 0.90 : 1.0

            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on scale { SpringAnimation { spring: Theme.springPress; damping: Theme.springPressDamping; epsilon: Theme.springEpsilon } }

            Canvas {
                anchors.fill: parent
                opacity: root.checked ? 1.0 : 0.0
                scale: root.checked ? 1.0 : 0.6
                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on scale { SpringAnimation { spring: Theme.springPress; damping: Theme.springPressDamping; epsilon: Theme.springEpsilon } }
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.reset()
                    ctx.strokeStyle = "#FFFFFF"
                    ctx.lineWidth = 2.2
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"
                    ctx.beginPath()
                    ctx.moveTo(5.5, 10.3)
                    ctx.lineTo(8.6, 13.4)
                    ctx.lineTo(14.6, 6.8)
                    ctx.stroke()
                }
                Component.onCompleted: requestPaint()
            }
        }

        Text {
            visible: root.text.length > 0
            text: root.text
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(13 * Theme.fontScale)
            color: Theme.text
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        // Mindestens 44px hohe Trefffläche
        height: Math.max(44, parent.height)
        anchors.verticalCenter: parent.verticalCenter
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        enabled: root.enabled
        onClicked: {
            root.forceActiveFocus()
            root.toggled(!root.checked)
        }
    }

    Keys.onPressed: (event) => {
        if (root.enabled && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
            root.toggled(!root.checked)
            event.accepted = true
        }
    }
}
