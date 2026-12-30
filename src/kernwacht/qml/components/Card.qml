import QtQuick
import QtQuick.Layouts
import Kernwacht

// Schlanke abgerundete Glas-Karte mit dezentem Hover-Glanz,
// 1-px-Specular-Rim oben und optionalem bouncy Druck-Feedback.
Rectangle {
    id: root
    implicitWidth: col.implicitWidth + col.anchors.margins * 2
    implicitHeight: col.implicitHeight + col.anchors.margins * 2
    radius: Theme.radius
    property bool glass: false
    property bool interactive: false
    property bool hovered: false
    property bool pressed: false

    gradient: Gradient {
        GradientStop {
            position: 0.0
            color: root.glass ? Theme.glassFillTop
                 : (root.hovered ? Theme.surfaceHover : Theme.surfaceGrouped)
        }
        GradientStop {
            position: 1.0
            color: root.glass ? Theme.glassFillBottom
                 : (root.hovered ? Theme.surfaceHover : Theme.surfaceGrouped)
        }
    }
    border.color: root.glass
        ? (root.hovered ? Theme.hairlineStrong : Theme.glassBorder)
        : (root.hovered ? Theme.hairlineStrong : Theme.hairlineEffective)
    border.width: 1
    scale: root.interactive && root.pressed ? 0.985 : 1.0

    Behavior on border.color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
    Behavior on scale {
        SpringAnimation {
            spring: Theme.springPress
            damping: Theme.springPressDamping
            epsilon: Theme.springEpsilon
        }
    }

    // Oberer Glanzverlauf (subtil, verstärkt bei Glass-Karten)
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.glassRim }
            GradientStop { position: 0.28; color: "transparent" }
        }
        opacity: root.glass ? (Theme.dark ? 0.16 : 0.45) : (Theme.dark ? 0.05 : 0.22)
    }

    // Feine Lichtkante oben (Specular Rim)
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: Math.min(parent.radius, 22)
        anchors.rightMargin: Math.min(parent.radius, 22)
        anchors.topMargin: 1
        height: 1
        color: Theme.glassSpecular
        opacity: root.glass ? (Theme.dark ? 0.55 : 0.85) : (Theme.dark ? 0.22 : 0.5)
    }

    default property alias content: col.data
    property alias contentSpacing: col.spacing
    property alias contentMargins: col.anchors.margins

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 16
        spacing: 8
    }
}
