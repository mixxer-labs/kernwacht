import QtQuick
import QtQuick.Controls as Controls
import Kernwacht

// Abgerundetes Kontextmenü im macOS-Stil.
Controls.Menu {
    id: root
    padding: 5

    background: Rectangle {
        implicitWidth: 220
        radius: 10
        color: Theme.glassSheetTop
        border.color: Theme.hairlineStrong
        border.width: 1
    }

    delegate: Controls.MenuItem {
        id: itemDelegate
        implicitWidth: 210
        implicitHeight: 30

        contentItem: Text {
            text: itemDelegate.text
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(13 * Theme.fontScale)
            color: itemDelegate.highlighted ? "#FFFFFF"
                 : (itemDelegate.enabled ? Theme.textPrimary : Theme.textTertiary)
            verticalAlignment: Text.AlignVCenter
            leftPadding: 10
            rightPadding: 10
        }

        background: Rectangle {
            radius: 6
            color: itemDelegate.highlighted ? Theme.accent : "transparent"
            Behavior on color { ColorAnimation { duration: 90; easing.type: Easing.OutCubic } }
        }
    }
}
