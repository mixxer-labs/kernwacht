import QtQuick
import QtQuick.Controls as Controls
import Kernwacht

// Drei-Punkte-Menü (•••) im macOS-Stil mit Tastatur-Fokus.
Item {
    id: root
    property string accessibleName: "Weitere Aktionen"
    property bool showFocusRing: false
    property bool _fromMouse: false
    implicitWidth: 28
    implicitHeight: 28
    activeFocusOnTab: enabled
    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleName
    onActiveFocusChanged: {
        showFocusRing = activeFocus && !_fromMouse
        if (!activeFocus) _fromMouse = false
    }

    default property alias content: menu.contentData
    property alias menu: menu

    Rectangle {
        anchors.fill: parent
        anchors.margins: -2
        radius: height / 2
        color: "transparent"
        border.color: Theme.accent
        border.width: 2
        visible: root.activeFocus && root.showFocusRing
    }

    Rectangle {
        id: bgRect
        anchors.fill: parent
        radius: Theme.radiusSmall
        color: ma.containsMouse || menu.visible ? Theme.surfaceControl : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.animFastMs } }
    }

    Text {
        anchors.centerIn: parent
        text: "•••"
        font.pixelSize: Math.round(11 * Theme.fontScale)
        font.letterSpacing: 1
        color: ma.containsMouse || menu.visible ? Theme.textPrimary : Theme.subtext
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: { root._fromMouse = true; root.showFocusRing = false }
        onClicked: menu.popup()
    }

    Keys.onPressed: (event) => {
        if (root.enabled && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
            menu.popup()
            event.accepted = true
        }
    }

    AppleMenu {
        id: menu
    }
}
