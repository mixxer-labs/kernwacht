import QtQuick
import QtQuick.Layouts
import Kernwacht

// Abgerundete Checkbox mit federndem Häkchen-Pop und sauberem Tastatur-Fokus.
Item {
    id: root
    property bool checked: false
    property string text: ""
    property string accessibleName: ""
    property bool showFocusRing: false
    property bool _fromMouse: false
    signal toggled(bool checked)

    implicitWidth: row.implicitWidth
    implicitHeight: Math.max(22, row.implicitHeight)
    activeFocusOnTab: enabled
    Accessible.role: Accessible.CheckBox
    Accessible.name: root.accessibleName.length > 0 ? root.accessibleName : (root.text.length > 0 ? root.text : "Auswahl")
    Accessible.checked: root.checked
    onActiveFocusChanged: {
        showFocusRing = activeFocus && !_fromMouse
        if (!activeFocus) _fromMouse = false
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: 10
        color: "transparent"
        border.color: Theme.accent
        border.width: 2
        visible: root.activeFocus && root.showFocusRing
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
            border.color: root.checked ? Qt.lighter(Theme.accent, 1.15)
                        : (ma.containsMouse ? Theme.hairlineStrong : Theme.hairlineEffective)
            border.width: 1
            scale: ma.pressed ? 0.85 : (ma.containsMouse ? 1.07 : 1.0)

            Behavior on color { ColorAnimation { duration: 150; easing.type: Theme.easingSmooth } }
            Behavior on border.color { ColorAnimation { duration: 150; easing.type: Theme.easingSmooth } }
            Behavior on scale {
                SpringAnimation {
                    spring: Theme.springPop
                    damping: Theme.springPopDamping
                    epsilon: Theme.springEpsilon
                }
            }

            Canvas {
                anchors.fill: parent
                opacity: root.checked ? 1.0 : 0.0
                scale: root.checked ? 1.0 : 0.35
                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Theme.easingSmooth } }
                Behavior on scale {
                    SpringAnimation {
                        spring: Theme.springPop
                        damping: Theme.springPopDamping
                        epsilon: Theme.springEpsilon
                    }
                }
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.reset()
                    ctx.strokeStyle = "#FFFFFF"
                    ctx.lineWidth = 2.2
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"
                    ctx.beginPath()
                    ctx.moveTo(5.4, 10.2)
                    ctx.lineTo(8.5, 13.3)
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
            color: Theme.textPrimary
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        height: Math.max(40, parent.height)
        anchors.verticalCenter: parent.verticalCenter
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        enabled: root.enabled
        onClicked: {
            root.showFocusRing = false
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
