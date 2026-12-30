import QtQuick
import Kernwacht

// Apple-Style Pill-Switch mit gleitendem Knopf.
// Zugänglich: per Tastatur fokussierbar (Tab + Leertaste/Enter), Fokus-Ring,
// Screenreader-Name/-Rolle. Der Zustand wird NIE selbst gesetzt (sonst brechen
// Eltern-Bindungen) — nur toggled(!checked) emittieren; die Eltern setzen checked.
Item {
    id: root
    property bool checked: false
    property string accessibleName: "Schalter"
    signal toggled(bool checked)

    implicitWidth: 40
    implicitHeight: 22
    focus: true
    activeFocusOnTab: enabled
    Accessible.role: Accessible.Switch
    Accessible.name: root.accessibleName
    Accessible.checked: root.checked
    Accessible.description: root.checked ? "Ein" : "Aus"

    // Sichtbarer Fokus-Ring für Tastatur-Nutzer
    Rectangle {
        anchors.fill: parent
        anchors.margins: -4
        radius: (height) / 2
        color: "transparent"
        border.color: Theme.accent
        border.width: 2
        visible: root.activeFocus
    }

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? Theme.ok : (ma.containsMouse ? Theme.surfaceHover : Theme.surfaceGrouped)
        border.color: root.checked ? Theme.ok : Theme.hairlineEffective
        border.width: 1

        Behavior on color { ColorAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: 170; easing.type: Easing.OutCubic } }

        Rectangle {
            id: thumb
            width: 18
            height: 18
            radius: 9
            y: 2
            x: root.checked ? (track.width - width - 2) : 2
            color: "#FFFFFF"
            scale: ma.pressed ? 0.92 : 1.0

            Behavior on x { SpringAnimation { spring: Theme.springLens; damping: Theme.springLensDamping; epsilon: Theme.springEpsilon } }
            Behavior on scale { SpringAnimation { spring: Theme.springPress; damping: Theme.springPressDamping; epsilon: Theme.springEpsilon } }
        }
    }

    MouseArea {
        id: ma
        // Großzügige Trefffläche (44x44) trotz kompakter Anzeige
        width: Math.max(44, parent.width)
        height: Math.max(44, parent.height)
        anchors.centerIn: parent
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
