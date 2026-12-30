import QtQuick
import QtQuick.Controls as Controls
import Kernwacht

// Zentriertes macOS-Sheet mit ruhigem Dimmer und sauberem Rahmen.
Controls.Dialog {
    id: root
    modal: true
    padding: 20
    closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
    anchors.centerIn: Controls.Overlay.overlay
    width: Math.min(500, parent ? parent.width - 72 : 500)

    Controls.Overlay.modal: Rectangle {
        color: Theme.dark ? Qt.rgba(0, 0, 0, 0.50) : Qt.rgba(0, 0, 0, 0.24)
        Behavior on opacity { NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
    }

    enter: Transition {
        NumberAnimation { property: "scale"; from: Theme.reduceMotion ? 1.0 : 0.96; to: 1.0;
            duration: Theme.animMs; easing.type: Theme.easingSmooth }
        NumberAnimation { property: "opacity"; from: 0.0; to: 1.0;
            duration: Theme.animFastMs; easing.type: Theme.easingFade }
    }
    exit: Transition {
        NumberAnimation { property: "scale"; from: 1.0; to: Theme.reduceMotion ? 1.0 : 0.97;
            duration: Theme.animFastMs; easing.type: Theme.easingFade }
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.0;
            duration: Theme.animFastMs; easing.type: Theme.easingFade }
    }

    header: Item {
        implicitHeight: root.title.length > 0 ? 44 : 0
        visible: root.title.length > 0
        Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.bottomMargin: 6
            text: root.title
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(16 * Theme.fontScale)
            font.weight: Font.DemiBold
            color: Theme.textPrimary
            elide: Text.ElideRight
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Theme.hairline
        }
    }

    background: Rectangle {
        radius: Theme.radiusSheet
        color: Theme.glassSheetTop
        border.color: Theme.hairlineStrong
        border.width: 1
    }
}
