import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Kernwacht

// Übersichtliche Tastaturkürzel-Hilfe (Strg+/).
GlassDialog {
    id: root
    title: "Tastaturkürzel"
    width: Math.min(460, parent ? parent.width - 48 : 460)

    readonly property var items: [
        { keys: "Strg + K", desc: "Schnellbefehle öffnen" },
        { keys: "Strg + 1", desc: "Zu Updates wechseln" },
        { keys: "Strg + 2", desc: "Zu Apps wechseln" },
        { keys: "Strg + 3", desc: "Zum Task-Manager wechseln" },
        { keys: "Strg + 4", desc: "Zu Versionen wechseln" },
        { keys: "Strg + 5 / Strg + ,", desc: "Zu Einstellungen wechseln" },
        { keys: "Strg + F", desc: "Suchfeld fokussieren" },
        { keys: "Strg + R / F5", desc: "Aktuelle Ansicht aktualisieren" },
        { keys: "Strg + /", desc: "Diese Übersicht anzeigen" },
        { keys: "Tab / Leertaste", desc: "Schalter & Buttons bedienen" },
        { keys: "Esc", desc: "Dialog schließen oder Suche leeren" }
    ]

    ColumnLayout {
        anchors.fill: parent
        spacing: 4

        Repeater {
            model: root.items
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: 30
                spacing: 12

                Text {
                    text: modelData.desc
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13 * Theme.fontScale)
                    color: Theme.textPrimary
                    Layout.fillWidth: true
                }

                Rectangle {
                    implicitWidth: kTxt.implicitWidth + 14
                    implicitHeight: 22
                    radius: 5
                    color: Theme.surfaceControl
                    border.color: Theme.hairline
                    border.width: 1
                    Text {
                        id: kTxt
                        anchors.centerIn: parent
                        text: modelData.keys
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(11 * Theme.fontScale)
                        font.weight: Font.Medium
                        color: Theme.textSecondary
                    }
                }
            }
        }
    }

    footer: RowLayout {
        spacing: 8
        Item { Layout.fillWidth: true }
        PillButton { text: "Schließen"; onClicked: root.accept() }
    }
}
