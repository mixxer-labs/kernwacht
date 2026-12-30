import QtQuick
import Kernwacht

// Klassisches macOS Segmented Control mit geschmeidiger Auswahlkachel.
Item {
    id: root
    property var model: []
    property int currentIndex: 0
    signal selected(int index)

    implicitWidth: segRow.implicitWidth + 6
    implicitHeight: 32

    readonly property int _count: root.model ? root.model.length : 0

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusSmall
        color: Theme.dark ? Qt.rgba(1.0, 1.0, 1.0, 0.06) : Qt.rgba(0.0, 0.0, 0.0, 0.06)
        border.color: Theme.hairlineEffective
        border.width: 1
    }

    Rectangle {
        id: lens
        height: 26
        radius: Theme.radiusSmall - 2
        y: 3
        readonly property Item activeItem: segRepeater.itemAt(root.currentIndex)
        width: activeItem ? Math.max(24, activeItem.width) : 0
        x: activeItem ? (segRow.x + activeItem.x) : 3
        color: Theme.segLens
        border.color: Theme.segLensBorder
        border.width: 1
        Behavior on x {
            NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth }
        }
        Behavior on width {
            NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth }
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
                implicitWidth: segLabel.implicitWidth + 26
                implicitHeight: 26
                width: implicitWidth
                height: implicitHeight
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
                    radius: Theme.radiusSmall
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
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
                }
                MouseArea {
                    id: segMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    enabled: root.enabled
                    onPressed: { segItem._fromMouse = true; segItem.showFocusRing = false }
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
