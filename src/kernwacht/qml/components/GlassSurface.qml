import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Kernwacht

// Ruhige Frosted-Fläche (Qt 6): für Toast, schwebende Overlays und Panels.
// Bei reduceTransparency oder fehlendem backgroundItem rein deckend.
Item {
    id: root
    property Item backgroundItem: null
    property int radius: Theme.radiusLarge
    property int contentMargins: 16
    property bool elevated: false

    implicitWidth: contentCol.implicitWidth + contentMargins * 2
    implicitHeight: contentCol.implicitHeight + contentMargins * 2
    clip: true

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
        blurMax: 24
        maskEnabled: true
        maskSource: maskRect
    }

    Rectangle {
        id: tint
        anchors.fill: parent
        radius: root.radius
        color: root.elevated ? Theme.glassSheetTop
             : (Theme.dark ? Qt.rgba(0.145, 0.145, 0.153, Theme.reduceTransparency ? 1.0 : 0.94)
                           : Qt.rgba(1.0, 1.0, 1.0, Theme.reduceTransparency ? 1.0 : 0.92))
        border.color: root.elevated ? Theme.hairlineStrong : Theme.glassBorder
        border.width: root.radius > 0 ? 1 : 0
    }

    default property alias content: contentCol.data

    ColumnLayout {
        id: contentCol
        anchors.fill: parent
        anchors.margins: root.contentMargins
        spacing: 8
    }
}
