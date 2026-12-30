import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Kernwacht

// Spotlight-artige Schnellbefehle-Palette (Strg+K):
// Steuert Navigation, Updates, Systempflege, Energieprofil, Design und Hilfe zentral.
Controls.Popup {
    id: root
    modal: true
    padding: 0
    closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
    anchors.centerIn: Controls.Overlay.overlay
    width: Math.min(540, parent ? parent.width - 48 : 540)

    property string query: ""
    property int selectedIndex: 0
    property var actions: []
    signal actionTriggered(string id)

    readonly property var filteredActions: {
        var list = root.actions || []
        var q = root.query.trim().toLowerCase()
        if (!q.length) return list
        return list.filter(function (a) {
            var hay = String(a.title || "") + " " + String(a.group || "") + " " + String(a.keywords || "")
            return hay.toLowerCase().indexOf(q) >= 0
        })
    }

    onOpened: {
        root.query = ""
        searchInput.text = ""
        root.selectedIndex = 0
        searchInput.forceActiveFocus()
    }

    onFilteredActionsChanged: {
        if (root.selectedIndex >= root.filteredActions.length)
            root.selectedIndex = Math.max(0, root.filteredActions.length - 1)
    }

    function runSelected() {
        var list = root.filteredActions
        if (list.length === 0) return
        var idx = Math.max(0, Math.min(root.selectedIndex, list.length - 1))
        var item = list[idx]
        root.close()
        if (item && item.id) root.actionTriggered(String(item.id))
    }

    Controls.Overlay.modal: Rectangle {
        color: Theme.dark ? Qt.rgba(0, 0, 0, 0.50) : Qt.rgba(0, 0, 0, 0.24)
    }

    enter: Transition {
        NumberAnimation { property: "scale"; from: Theme.reduceMotion ? 1.0 : 0.97; to: 1.0;
            duration: Theme.animFastMs; easing.type: Theme.easingSmooth }
        NumberAnimation { property: "opacity"; from: 0.0; to: 1.0;
            duration: Theme.animFastMs; easing.type: Theme.easingFade }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.0;
            duration: Theme.animFastMs; easing.type: Theme.easingFade }
    }

    background: Rectangle {
        radius: Theme.radiusSheet
        color: Theme.glassSheetTop
        border.color: Theme.hairlineStrong
        border.width: 1
    }

    contentItem: ColumnLayout {
        spacing: 0

        // Suchzeile (Spotlight-Kopf)
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            spacing: 10

            NavIcon {
                name: "search"
                width: 17; height: 17
                color: Theme.textSecondary
            }

            Controls.TextField {
                id: searchInput
                Layout.fillWidth: true
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(15 * Theme.fontScale)
                color: Theme.textPrimary
                placeholderTextColor: Theme.textTertiary
                placeholderText: "Befehl oder Bereich suchen …"
                background: null
                padding: 0
                Accessible.name: "Schnellbefehle suchen"
                onTextChanged: {
                    root.query = text
                    root.selectedIndex = 0
                }
                Keys.onDownPressed: {
                    if (root.filteredActions.length > 0)
                        root.selectedIndex = Math.min(root.filteredActions.length - 1, root.selectedIndex + 1)
                    listView.positionViewAtIndex(root.selectedIndex, ListView.Contain)
                }
                Keys.onUpPressed: {
                    if (root.filteredActions.length > 0)
                        root.selectedIndex = Math.max(0, root.selectedIndex - 1)
                    listView.positionViewAtIndex(root.selectedIndex, ListView.Contain)
                }
                Keys.onReturnPressed: root.runSelected()
                Keys.onEnterPressed: root.runSelected()
            }

            Rectangle {
                implicitWidth: escTxt.implicitWidth + 12
                implicitHeight: 22
                radius: 5
                color: Theme.surfaceControl
                border.color: Theme.hairline
                border.width: 1
                Text {
                    id: escTxt
                    anchors.centerIn: parent
                    text: "Esc"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(10.5 * Theme.fontScale)
                    color: Theme.textSecondary
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Theme.hairline
        }

        ListView {
            id: listView
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(8 * 44 + 8, Math.max(52, root.filteredActions.length * 44 + 8))
            clip: true
            topMargin: 6
            bottomMargin: 6
            leftMargin: 6
            rightMargin: 6
            spacing: 2
            model: root.filteredActions
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                required property var modelData
                required property int index
                readonly property bool isCurrent: root.selectedIndex === index
                width: listView.width - 12
                height: 42
                radius: Theme.radiusSmall
                color: isCurrent ? Theme.accent : (itemMa.containsMouse ? Theme.surfaceHover : "transparent")

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    NavIcon {
                        name: modelData.icon || "command"
                        width: 16; height: 16
                        color: isCurrent ? "#FFFFFF" : Theme.textSecondary
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: modelData.title || ""
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(13 * Theme.fontScale)
                            font.weight: isCurrent ? Font.DemiBold : Font.Medium
                            color: isCurrent ? "#FFFFFF" : Theme.textPrimary
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text {
                            visible: !!(modelData.group && modelData.group.length > 0)
                            text: modelData.group || ""
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(10.5 * Theme.fontScale)
                            color: isCurrent ? Qt.rgba(1, 1, 1, 0.80) : Theme.textTertiary
                        }
                    }

                    Rectangle {
                        visible: !!(modelData.shortcut && modelData.shortcut.length > 0)
                        implicitWidth: scTxt.implicitWidth + 10
                        implicitHeight: 20
                        radius: 4
                        color: isCurrent ? Qt.rgba(1, 1, 1, 0.20) : Theme.surfaceControl
                        Text {
                            id: scTxt
                            anchors.centerIn: parent
                            text: modelData.shortcut || ""
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(10 * Theme.fontScale)
                            color: isCurrent ? "#FFFFFF" : Theme.textSecondary
                        }
                    }
                }

                MouseArea {
                    id: itemMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.selectedIndex = index
                    onClicked: {
                        root.selectedIndex = index
                        root.runSelected()
                    }
                }
            }

            Text {
                visible: root.filteredActions.length === 0
                anchors.centerIn: parent
                text: "Kein passender Befehl gefunden."
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(13 * Theme.fontScale)
                color: Theme.textSecondary
            }
        }
    }
}
