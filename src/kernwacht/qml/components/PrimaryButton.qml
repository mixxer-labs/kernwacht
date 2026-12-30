import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kernwacht

// Haupt-Aktionsbutton (Pill, Akzentfarbe) mit federndem Hover & Press-Feedback.
Item {
    id: root
    property string text: ""
    property bool busy: false
    property bool showFocusRing: false
    property bool _fromMouse: false
    signal clicked()

    implicitWidth: Math.max(40, label.implicitWidth + 36 + (root.busy ? 22 : 0))
    implicitHeight: 38
    scale: !root.enabled || root.busy ? 1.0
         : (ma.pressed ? 0.94 : (ma.containsMouse ? 1.025 : 1.0))
    Behavior on scale {
        SpringAnimation {
            spring: Theme.springPress
            damping: Theme.springPressDamping
            epsilon: Theme.springEpsilon
        }
    }
    Behavior on implicitWidth { NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingSmooth } }
    activeFocusOnTab: root.enabled && !root.busy
    Accessible.role: Accessible.Button
    Accessible.name: root.busy ? "Bitte warten" : root.text
    Accessible.description: root.busy ? "Aktion läuft" : ""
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
        id: bgRect
        anchors.fill: parent
        radius: height / 2
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: !root.enabled ? Qt.alpha(Theme.accent, 0.42)
                     : ma.pressed ? Qt.darker(Theme.accent, 1.12)
                     : ma.containsMouse ? Qt.lighter(Theme.accentHover, 1.06) : Qt.lighter(Theme.accent, 1.06)
            }
            GradientStop {
                position: 1.0
                color: !root.enabled ? Qt.alpha(Theme.accent, 0.36)
                     : ma.pressed ? Qt.darker(Theme.accent, 1.18)
                     : ma.containsMouse ? Theme.accentHover : Theme.accent
            }
        }
        border.color: Qt.rgba(1, 1, 1, root.enabled ? 0.22 : 0.06)
        border.width: 1
    }

    RowLayout {
        anchors.centerIn: parent
        spacing: 8
        BusyIndicator {
            visible: root.busy
            width: 14; height: 14
            running: root.busy
        }
        Text {
            id: label
            text: root.busy ? "Bitte warten …" : root.text
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(13 * Theme.fontScale)
            font.weight: Font.DemiBold
            color: Theme.accentText
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled && !root.busy
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.showFocusRing = false
            root.clicked()
        }
    }

    Keys.onPressed: (event) => {
        if (root.enabled && !root.busy && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
            root.clicked()
            event.accepted = true
        }
    }
}
