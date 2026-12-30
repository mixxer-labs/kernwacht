import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kernwacht

// Haupt-Aktionsbutton (Pill, Akzentfarbe).
// Zugänglich: Tastatur (Tab + Leertaste/Enter), Fokus-Ring, Screenreader-Name.
Item {
    id: root
    property string text: ""
    property bool busy: false
    signal clicked()

    implicitWidth: label.implicitWidth + 36 + (root.busy ? 22 : 0)
    implicitHeight: 40
    scale: ma.pressed && root.enabled && !root.busy ? 0.96 : 1.0
    Behavior on scale { SpringAnimation { spring: Theme.springPress; damping: Theme.springPressDamping; epsilon: Theme.springEpsilon } }
    Behavior on implicitWidth { NumberAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
    focus: true
    activeFocusOnTab: root.enabled && !root.busy
    Accessible.role: Accessible.Button
    Accessible.name: root.busy ? "Bitte warten" : root.text
    Accessible.description: root.busy ? "Aktion läuft" : ""

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: height / 2
        color: "transparent"
        border.color: Theme.accent
        border.width: 2
        visible: root.activeFocus
    }

    Rectangle {
        id: bgRect
        anchors.fill: parent
        radius: height / 2
        color: !root.enabled ? Qt.alpha(Theme.accent, 0.4)
             : ma.pressed ? Qt.darker(Theme.accent, 1.12)
             : ma.containsMouse ? Theme.accentHover : Theme.accent
        Behavior on color { ColorAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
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
            font.weight: Font.Medium
            color: Theme.accentText
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: root.enabled && !root.busy
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.forceActiveFocus()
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
