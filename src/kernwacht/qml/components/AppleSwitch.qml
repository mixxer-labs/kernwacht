import QtQuick
import Kernwacht

// Authentischer macOS-Toggle-Switch (System Green Track, weißer Knopf).
Item {
    id: root
    property bool checked: false
    property string accessibleName: "Schalter"
    property bool showFocusRing: false
    property bool _fromMouse: false
    signal toggled(bool checked)

    implicitWidth: 40
    implicitHeight: 22
    activeFocusOnTab: enabled
    Accessible.role: Accessible.Switch
    Accessible.name: root.accessibleName
    Accessible.checked: root.checked
    Accessible.description: root.checked ? "Ein" : "Aus"
    onActiveFocusChanged: {
        showFocusRing = activeFocus && !_fromMouse
        if (!activeFocus) _fromMouse = false
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: height / 2
        color: "transparent"
        border.color: Theme.accent
        border.width: 2
        visible: root.activeFocus && root.showFocusRing
    }

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? Theme.ok
             : (ma.containsMouse ? (Theme.dark ? "#4A4A4E" : "#C5C5CB")
                : Theme.surfaceTrack)
        border.color: root.checked ? Qt.darker(Theme.ok, 1.06)
                    : (Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08))
        border.width: 1

        Behavior on color { ColorAnimation { duration: 150; easing.type: Theme.easingSmooth } }
        Behavior on border.color { ColorAnimation { duration: 150; easing.type: Theme.easingSmooth } }

        Rectangle {
            id: thumb
            height: 16
            width: ma.pressed ? 20 : 16
            radius: 8
            y: 2
            x: root.checked ? (track.width - width - 3) : 3
            color: "#FFFFFF"

            Behavior on width {
                SpringAnimation {
                    spring: Theme.springPress
                    damping: Theme.springPressDamping
                    epsilon: 0.2
                }
            }
            Behavior on x {
                SpringAnimation {
                    spring: Theme.springLens
                    damping: Theme.springLensDamping
                    epsilon: 0.2
                }
            }
        }
    }

    MouseArea {
        id: ma
        width: Math.max(44, parent.width)
        height: Math.max(36, parent.height)
        anchors.centerIn: parent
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
