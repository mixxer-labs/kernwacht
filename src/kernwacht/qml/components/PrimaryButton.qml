import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Kernwacht

// Haupt-Aktionsbutton im macOS-Stil (Apple System Blue, klare Lesbarkeit).
Item {
    id: root
    property string text: ""
    property bool busy: false
    property bool destructive: false
    property bool showFocusRing: false
    property bool _fromMouse: false
    readonly property color _baseColor: root.destructive ? Theme.danger : Theme.accent
    signal clicked()

    implicitWidth: Math.max(40, label.implicitWidth + 32 + (root.busy ? 22 : 0))
    implicitHeight: 34
    scale: !root.enabled || root.busy ? 1.0 : (ma.pressed ? 0.97 : 1.0)
    Behavior on scale {
        SpringAnimation {
            spring: Theme.springPress
            damping: Theme.springPressDamping
            epsilon: Theme.springEpsilon
        }
    }
    Behavior on implicitWidth { NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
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
        radius: Theme.radiusSmall + 3
        color: "transparent"
        border.color: root._baseColor
        border.width: 2
        visible: root.activeFocus && root.showFocusRing
    }

    Rectangle {
        id: bgRect
        anchors.fill: parent
        radius: Theme.radiusSmall
        color: !root.enabled ? Qt.alpha(root._baseColor, 0.40)
             : ma.pressed ? Qt.darker(root._baseColor, 1.14)
             : ma.containsMouse ? Qt.lighter(root._baseColor, 1.08)
             : root._baseColor
        border.color: Qt.rgba(1, 1, 1, root.enabled ? 0.14 : 0.04)
        border.width: 1
        Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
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
        onPressed: { root._fromMouse = true; root.showFocusRing = false }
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
