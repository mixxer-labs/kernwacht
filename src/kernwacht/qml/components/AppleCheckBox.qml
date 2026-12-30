import QtQuick
import QtQuick.Layouts
import Kernwacht

// Ruhige macOS-Checkbox mit sauberem Häkchen und Tastatur-Fokus.
Item {
    id: root
    property bool checked: false
    property string text: ""
    property string accessibleName: ""
    property bool showFocusRing: false
    property bool _fromMouse: false
    signal toggled(bool checked)

    implicitWidth: row.implicitWidth
    implicitHeight: Math.max(20, row.implicitHeight)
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
        radius: 8
        color: "transparent"
        border.color: Theme.accent
        border.width: 2
        visible: root.activeFocus && root.showFocusRing
    }

    RowLayout {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.text.length > 0 ? 9 : 0

        Rectangle {
            id: box
            width: 18
            height: 18
            radius: 5
            color: root.checked ? Theme.accent
                 : ma.containsMouse ? Theme.surfaceHover : Theme.surfaceControl
            border.color: root.checked ? Qt.lighter(Theme.accent, 1.1)
                        : (ma.containsMouse ? Theme.hairlineStrong : Theme.hairlineEffective)
            border.width: 1
            scale: ma.pressed ? 0.90 : 1.0

            Behavior on color { ColorAnimation { duration: 130; easing.type: Theme.easingSmooth } }
            Behavior on border.color { ColorAnimation { duration: 130; easing.type: Theme.easingSmooth } }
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
                scale: root.checked ? 1.0 : 0.5
                Behavior on opacity { NumberAnimation { duration: 120; easing.type: Theme.easingSmooth } }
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
                    ctx.lineWidth = 2.0
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"
                    ctx.beginPath()
                    ctx.moveTo(4.6, 9.2)
                    ctx.lineTo(7.6, 12.1)
                    ctx.lineTo(13.4, 6.0)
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
        height: Math.max(36, parent.height)
        anchors.verticalCenter: parent.verticalCenter
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        enabled: root.enabled
        onPressed: { root._fromMouse = true; root.showFocusRing = false }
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
