import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Kernwacht

// Ruhiges macOS-Suchfeld mit Lupe, Fokus-Ring und Clear-Button.
Rectangle {
    id: root
    property alias text: input.text
    property alias placeholderText: input.placeholderText
    property string label: ""
    signal textEdited(string text)
    signal accepted()

    function forceInputFocus() { input.forceActiveFocus() }

    implicitWidth: 260
    implicitHeight: 32
    radius: Theme.radiusSmall
    color: Theme.dark ? Qt.rgba(1.0, 1.0, 1.0, 0.06) : Qt.rgba(0.0, 0.0, 0.0, 0.05)
    border.color: input.activeFocus ? Theme.accent : Theme.hairlineEffective
    border.width: input.activeFocus ? 1.5 : 1
    Behavior on border.color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 9
        anchors.rightMargin: 7
        spacing: 7

        Canvas {
            id: searchIcon
            width: 14; height: 14
            property color iconColor: Theme.subtext
            onIconColorChanged: requestPaint()
            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                ctx.strokeStyle = iconColor
                ctx.lineWidth = 1.5
                ctx.lineCap = "round"
                ctx.beginPath()
                ctx.arc(5.8, 5.8, 4.1, 0, Math.PI * 2)
                ctx.moveTo(9.0, 9.0)
                ctx.lineTo(12.4, 12.4)
                ctx.stroke()
            }
            Component.onCompleted: requestPaint()
        }

        Controls.TextField {
            id: input
            Layout.fillWidth: true
            Layout.fillHeight: true
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(13 * Theme.fontScale)
            color: Theme.text
            placeholderTextColor: Theme.textTertiary
            verticalAlignment: TextInput.AlignVCenter
            background: null
            padding: 0
            Accessible.name: root.label.length > 0 ? root.label : root.placeholderText
            onTextChanged: root.textEdited(text)
            onAccepted: root.accepted()
            Keys.onEscapePressed: (event) => {
                if (text.length > 0) {
                    text = ""
                    event.accepted = true
                }
            }
        }

        Rectangle {
            visible: input.text.length > 0
            width: 16; height: 16; radius: 8
            color: clearMa.containsMouse ? Theme.surfaceTrack : Theme.surfaceControl
            Text {
                anchors.centerIn: parent
                text: "×"
                font.pixelSize: Math.round(11 * Theme.fontScale)
                color: Theme.textSecondary
            }
            MouseArea {
                id: clearMa
                width: Math.max(28, parent.width)
                height: Math.max(28, parent.height)
                anchors.centerIn: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: input.text = ""
            }
        }
    }
}
