import QtQuick
import QtQuick.Layouts
import Kernwacht

// Dezente Pill (Filter, Toggle, Segment) – selected-Zustand mit Akzent.
// Zugänglich: Tastatur (Tab + Leertaste/Enter), Fokus-Ring, Screenreader-Name.
Item {
    id: root
    property string text: ""
    property bool selected: false
    property color dotColor: "transparent"
    readonly property bool hasDot: dotColor.a > 0.01
    signal clicked()

    implicitWidth: contentRow.implicitWidth + 28
    implicitHeight: 36
    scale: ma.pressed && root.enabled ? 0.96 : 1.0
    Behavior on scale { SpringAnimation { spring: Theme.springPress; damping: Theme.springPressDamping; epsilon: Theme.springEpsilon } }
    focus: true
    activeFocusOnTab: root.enabled
    Accessible.role: Accessible.Button
    Accessible.name: root.text
    Accessible.checked: root.selected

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
        color: root.selected ? Theme.accent
             : ma.containsMouse && root.enabled ? Theme.surfaceHover : Theme.surfaceGrouped
        border.color: root.selected ? Theme.accent : Theme.hairlineEffective
        border.width: 1
        Behavior on color { ColorAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        Rectangle {
            visible: root.hasDot
            width: 7
            height: 7
            radius: 3.5
            color: root.selected ? Theme.accentText : root.dotColor
            Layout.alignment: Qt.AlignVCenter
        }

        Text {
            id: label
            text: root.text
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(13 * Theme.fontScale)
            color: root.selected ? Theme.accentText
                 : root.enabled ? Theme.text : Theme.subtext
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.forceActiveFocus()
            root.clicked()
        }
    }

    Keys.onPressed: (event) => {
        if (root.enabled && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
            root.clicked()
            event.accepted = true
        }
    }
}
