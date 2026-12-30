import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Kernwacht

// Echte Liquid-Glass-Fläche (Qt 6): Hintergrund-Unschärfe über
// ShaderEffectSource + MultiEffect (blurMax konstant 32, niemals animiert).
Item {
    id: root
    property Item backgroundItem: null
    property int radius: Theme.radiusLarge
    property int contentMargins: 16
    property bool elevated: false

    implicitWidth: contentCol.implicitWidth + contentMargins * 2
    implicitHeight: contentCol.implicitHeight + contentMargins * 2
    clip: true

    // Quelle abkoppeln, bevor Qt Objekte löscht.
    Component.onDestruction: capture.sourceItem = null

    Rectangle {
        id: maskRect
        anchors.fill: parent
        radius: root.radius
        color: "white"
        visible: false
    }

    ShaderEffectSource {
        id: capture
        anchors.fill: parent
        visible: false
        live: root.backgroundItem !== null && !Theme.reduceTransparency
        sourceItem: root.backgroundItem
        sourceRect: {
            if (!root.backgroundItem || width <= 0 || height <= 0)
                return Qt.rect(0, 0, 0, 0)
            var p = root.mapToItem(root.backgroundItem, 0, 0)
            return Qt.rect(p.x, p.y, root.width, root.height)
        }
    }

    MultiEffect {
        anchors.fill: parent
        visible: root.backgroundItem !== null && !Theme.reduceTransparency
        source: capture
        autoPaddingEnabled: false
        blurEnabled: !Theme.reduceTransparency
        blurMax: 32
        maskEnabled: true
        maskSource: maskRect
    }

    // Tönung + Border + Lichtkante oben (Specular Rim)
    Rectangle {
        id: tint
        anchors.fill: parent
        radius: root.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.elevated ? Theme.glassSheetTop : Theme.glassFillTop }
            GradientStop { position: 1.0; color: root.elevated ? Theme.glassSheetBottom : Theme.glassFillBottom }
        }
        border.color: Theme.glassBorder
        border.width: 1
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: Math.min(root.radius, 22)
        anchors.rightMargin: Math.min(root.radius, 22)
        anchors.topMargin: 1
        height: 1
        color: Theme.glassSpecular
        opacity: Theme.dark ? 0.65 : 0.9
    }

    default property alias content: contentCol.data

    ColumnLayout {
        id: contentCol
        anchors.fill: parent
        anchors.margins: root.contentMargins
        spacing: 8
    }
}
