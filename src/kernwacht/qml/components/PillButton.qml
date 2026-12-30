import QtQuick
import QtQuick.Layouts
import Kernwacht

// Sekundärer macOS-Button / Filter-Chip mit optionalem Punkt und Zähler.
Item {
    id: root
    property string text: ""
    property bool selected: false
    property color dotColor: "transparent"
    property int count: -1
    property bool showFocusRing: false
    property bool _fromMouse: false
    readonly property bool hasDot: dotColor.a > 0.01
    signal clicked()

    implicitWidth: contentRow.implicitWidth + 24
    implicitHeight: 30
    scale: !root.enabled ? 1.0 : (ma.pressed ? 0.96 : 1.0)
    Behavior on scale {
        SpringAnimation {
            spring: Theme.springPress
            damping: Theme.springPressDamping
            epsilon: Theme.springEpsilon
        }
    }
    activeFocusOnTab: root.enabled
    Accessible.role: Accessible.Button
    Accessible.name: root.count >= 0 ? (root.text + " (" + root.count + ")") : root.text
    Accessible.checked: root.selected
    onActiveFocusChanged: {
        showFocusRing = activeFocus && !_fromMouse
        if (!activeFocus) _fromMouse = false
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: Theme.radiusSmall + 3
        color: "transparent"
        border.color: Theme.accent
        border.width: 2
        visible: root.activeFocus && root.showFocusRing
    }

    Rectangle {
        id: bgRect
        anchors.fill: parent
        radius: Theme.radiusSmall
        color: root.selected ? Theme.accent
             : ma.pressed && root.enabled ? Theme.surfaceTrack
             : ma.containsMouse && root.enabled ? Theme.surfaceHover
             : Theme.surfaceControl
        border.color: root.selected ? Qt.lighter(Theme.accent, 1.12)
                    : (ma.containsMouse && root.enabled ? Theme.hairlineStrong : Theme.hairlineEffective)
        border.width: 1
        Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
        Behavior on border.color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        Rectangle {
            visible: root.hasDot
            width: 7; height: 7; radius: 3.5
            color: root.selected ? Theme.accentText : root.dotColor
            Layout.alignment: Qt.AlignVCenter
        }

        Text {
            id: label
            text: root.text
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(12.5 * Theme.fontScale)
            font.weight: root.selected ? Font.DemiBold : Font.Medium
            color: root.selected ? Theme.accentText
                 : root.enabled ? Theme.textPrimary : Theme.textTertiary
        }

        Rectangle {
            visible: root.count >= 0
            implicitWidth: Math.max(18, cntLbl.implicitWidth + 8)
            implicitHeight: 17
            radius: 8.5
            color: root.selected ? Qt.rgba(1, 1, 1, 0.24)
                 : (Theme.dark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.07))
            Text {
                id: cntLbl
                anchors.centerIn: parent
                text: String(root.count)
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(10.5 * Theme.fontScale)
                font.weight: Font.DemiBold
                color: root.selected ? "#FFFFFF" : Theme.textSecondary
            }
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onPressed: { root._fromMouse = true; root.showFocusRing = false }
        onClicked: {
            root.showFocusRing = false
            root.clicked()
        }
    }

    Keys.onPressed: (event) => {
        if (root.enabled && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
            root.clicked()
            event.accepted = true
        }
    }
}
