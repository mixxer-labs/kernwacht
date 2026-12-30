import QtQuick
import Kernwacht

// Segmented Control mit elastisch gleitender Glas-Linse.
// Exakte Positionierung anhand der realen Segmentbreiten (nie abgeschnitten).
Item {
    id: root
    property var model: []
    property int currentIndex: 0
    signal selected(int index)

    implicitWidth: segRow.implicitWidth + 8
    implicitHeight: 38

    readonly property int _count: root.model ? root.model.length : 0

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Theme.surfaceGrouped
        border.color: Theme.hairlineEffective
        border.width: 1
    }

    Rectangle {
        id: lens
        height: 32
        radius: 16
        y: 3
        readonly property Item activeItem: segRepeater.itemAt(root.currentIndex)
        width: activeItem ? activeItem.width : (segRow.width > 0 && root._count > 0 ? segRow.width / root._count : 0)
        x: 4 + (activeItem ? activeItem.x : (root._count > 0 ? root.currentIndex * width : 0))
        color: Theme.segLens
        border.color: Theme.segLensBorder
        border.width: 1
        property bool _ready: false
        Component.onCompleted: _ready = true
        Behavior on x {
            enabled: lens._ready
            SpringAnimation {
                spring: Theme.springLens
                damping: Theme.springLensDamping
                epsilon: 0.2
            }
        }
        Behavior on width {
            enabled: lens._ready
            SpringAnimation {
                spring: Theme.springLens
                damping: Theme.springLensDamping
                epsilon: 0.2
            }
        }
    }

    Row {
        id: segRow
        anchors.centerIn: parent
        spacing: 0
        Repeater {
            id: segRepeater
            model: root.model
            delegate: Item {
                id: segItem
                required property var modelData
                required property int index
                property bool showFocusRing: false
                property bool _fromMouse: false
                implicitWidth: segLabel.implicitWidth + 28
                implicitHeight: 32
                activeFocusOnTab: root.enabled
                readonly property string segText: typeof modelData === "string" ? modelData : (modelData.label || "")
                Accessible.role: Accessible.Button
                Accessible.name: segText
                Accessible.checked: root.currentIndex === index
                onActiveFocusChanged: {
                    showFocusRing = activeFocus && !_fromMouse
                    if (!activeFocus) _fromMouse = false
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -2
                    radius: 16
                    color: "transparent"
                    border.color: Theme.accent
                    border.width: 2
                    visible: segItem.activeFocus && segItem.showFocusRing
                }

                Text {
                    id: segLabel
                    anchors.centerIn: parent
                    text: segItem.segText
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(12.5 * Theme.fontScale)
                    font.weight: root.currentIndex === index ? Font.DemiBold : Font.Medium
                    color: root.currentIndex === index ? Theme.textPrimary
                         : (segMa.containsMouse ? Theme.textPrimary : Theme.textSecondary)
                    scale: segMa.pressed ? 0.94 : 1.0
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
                    Behavior on scale {
                        SpringAnimation {
                            spring: Theme.springPress
                            damping: Theme.springPressDamping
                            epsilon: Theme.springEpsilon
                        }
                    }
                }
                MouseArea {
                    id: segMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    enabled: root.enabled
                    onClicked: {
                        segItem.showFocusRing = false
                        root.selected(index)
                    }
                }
                Keys.onPressed: (event) => {
                    if (root.enabled && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                        root.selected(index)
                        event.accepted = true
                    }
                }
            }
        }
    }
}
