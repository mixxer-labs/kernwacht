import QtQuick
import QtQuick.Layouts
import Kernwacht

// Ruhige macOS-Gruppenkarte (Inset Grouped) mit feiner 1-px-Kontur.
Rectangle {
    id: root
    implicitWidth: col.implicitWidth + col.anchors.margins * 2
    implicitHeight: col.implicitHeight + col.anchors.margins * 2
    radius: Theme.radius
    property bool glass: false
    property bool interactive: false
    property bool hovered: false
    property bool pressed: false

    color: root.hovered ? Theme.surfaceHover
         : (root.glass ? Theme.surfaceElevated : Theme.surfaceGrouped)
    border.color: root.hovered ? Theme.hairlineStrong : Theme.hairlineEffective
    border.width: 1
    scale: root.interactive && root.pressed ? 0.99 : 1.0

    Behavior on border.color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
    Behavior on scale {
        SpringAnimation {
            spring: Theme.springPress
            damping: Theme.springPressDamping
            epsilon: Theme.springEpsilon
        }
    }

    // Feines, kaum sichtbares Top-Highlight im macOS-Stil
    Rectangle {
        visible: Theme.dark && root.radius > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: Math.min(parent.radius, 12)
        anchors.rightMargin: Math.min(parent.radius, 12)
        anchors.topMargin: 1
        height: 1
        color: Qt.rgba(1.0, 1.0, 1.0, root.glass ? 0.07 : 0.04)
    }

    default property alias content: col.data
    property alias contentSpacing: col.spacing
    property alias contentMargins: col.anchors.margins

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10
    }
}
