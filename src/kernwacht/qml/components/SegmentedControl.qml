import QtQuick
import Kernwacht

// Segmented Control mit federnd gleitender Linse (macOS-Stil).
// model: Array aus Strings oder {label}. currentIndex ist bindbar von außen —
// hier wird er NIE selbst gesetzt (sonst brechen Eltern-Bindungen), nur
// selected(index) emittiert. Jedes Segment ist per Tastatur erreichbar.
Item {
    id: root
    property var model: []
    property int currentIndex: 0
    signal selected(int index)

    implicitWidth: segRow.implicitWidth + 8
    implicitHeight: 40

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
        height: 34
        radius: 17
        y: 3
        width: segRow.width > 0 && root._count > 0 ? segRow.width / root._count : 0
        x: 4 + (root._count > 0 ? root.currentIndex * width : 0)
        color: Theme.segLens
        border.color: Theme.segLensBorder
        border.width: 1
        Behavior on x {
            SpringAnimation {
                spring: Theme.springLens
                damping: Theme.springLensDamping
                epsilon: Theme.springEpsilon
            }
        }
        Behavior on width {
            SpringAnimation {
                spring: Theme.springLens
                damping: Theme.springLensDamping
                epsilon: Theme.springEpsilon
            }
        }
    }

    Row {
        id: segRow
        anchors.centerIn: parent
        spacing: 0
        Repeater {
            model: root.model
            delegate: Item {
                required property var modelData
                required property int index
                implicitWidth: segLabel.implicitWidth + 28
                implicitHeight: 34
                focus: true
                activeFocusOnTab: root.enabled
                readonly property string segText: typeof modelData === "string" ? modelData : (modelData.label || "")
                Accessible.role: Accessible.Button
                Accessible.name: segText
                Accessible.checked: root.currentIndex === index

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -2
                    radius: 16
                    color: "transparent"
                    border.color: Theme.accent
                    border.width: 2
                    visible: parent.activeFocus
                }

                Text {
                    id: segLabel
                    anchors.centerIn: parent
                    text: parent.segText
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13 * Theme.fontScale)
                    font.weight: root.currentIndex === index ? Font.DemiBold : Font.Medium
                    color: root.currentIndex === index ? Theme.textPrimary : Theme.textSecondary
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSpring } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    enabled: root.enabled
                    onClicked: {
                        parent.forceActiveFocus()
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
