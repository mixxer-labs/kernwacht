import QtQuick
import QtQuick.Controls as Controls
import Kernwacht

// Zentriertes Liquid-Glass-Dialog-Sheet: weicher Backdrop-Dimmer + bouncy Scale-In.
Controls.Dialog {
    id: root
    modal: true
    padding: 22
    closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
    anchors.centerIn: Controls.Overlay.overlay
    width: Math.min(500, parent ? parent.width - 72 : 500)

    Controls.Overlay.modal: Rectangle {
        color: Theme.dark ? Qt.rgba(0, 0, 0, 0.56) : Qt.rgba(0, 0, 0, 0.28)
        Behavior on opacity { NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
    }

    enter: Transition {
        NumberAnimation { property: "scale"; from: Theme.reduceMotion ? 1.0 : 0.90; to: 1.0;
            duration: Theme.animMs; easing.type: Theme.easingBouncy }
        NumberAnimation { property: "opacity"; from: 0.0; to: 1.0;
            duration: Theme.animFastMs; easing.type: Theme.easingFade }
    }
    exit: Transition {
        NumberAnimation { property: "scale"; from: 1.0; to: Theme.reduceMotion ? 1.0 : 0.95;
            duration: Theme.animFastMs; easing.type: Theme.easingFade }
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.0;
            duration: Theme.animFastMs; easing.type: Theme.easingFade }
    }

    background: Rectangle {
        radius: Theme.radiusSheet
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.glassSheetTop }
            GradientStop { position: 1.0; color: Theme.glassSheetBottom }
        }
        border.color: Theme.hairlineStrong
        border.width: 1
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            anchors.topMargin: 1
            height: 1
            color: Theme.glassRim
            opacity: Theme.dark ? 0.55 : 0.9
        }
    }
}
