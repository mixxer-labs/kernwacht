import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import QtQuick.Window
import "views"
import "components"
import Kernwacht

Controls.ApplicationWindow {
    id: win
    width: 1180
    height: 780
    minimumWidth: 760
    minimumHeight: 560
    visible: true
    title: "Kernwacht"
    color: Theme.bg

    // ---------------------------------------------------------------- Zustand
    // 0 Updates · 1 Apps · 2 Task-Manager · 3 Einstellungen (unten verankert)
    property int currentIndex: 0
    property int updateCount: 0
    property string themeMode: backend ? backend.settings.value("theme") || "dark" : "dark"
    property bool reduceMotion: backend ? backend.settings.value("reduce_motion") === true : false
    property string toastText: ""
    property bool toastError: false
    property bool toastVisible: false
    // Kompakte Sidebar bei schmalem Fenster (nur Icons, Badge bleibt sichtbar)
    readonly property bool compactSidebar: width < 1000
    // Loader-Keepalive: Ansichten einmal laden und behalten (Auswahl/Scroll/Suche bleiben)
    property bool loadedUpdates: true
    property bool loadedApps: false
    property bool loadedActivity: false
    property bool loadedSettings: false

    onCurrentIndexChanged: {
        if (currentIndex === 0) loadedUpdates = true
        else if (currentIndex === 1) loadedApps = true
        else if (currentIndex === 2) loadedActivity = true
        else if (currentIndex === 3) loadedSettings = true
    }

    function applyTextSize() {
        if (!backend) return
        var ts = backend.settings.value("text_size") || "standard"
        Theme.fontScale = ts === "extra" ? 1.3 : (ts === "large" ? 1.15 : 1.0)
    }

    function showToast(msg, isError) {
        if (!msg) return
        toastText = msg
        toastError = !!isError
        toastVisible = true
        toastTimer.restart()
    }

    Timer {
        id: toastTimer
        // Längere Texte brauchen mehr Lesezeit (mind. 3,4s, max. 10s)
        interval: Math.min(10000, Math.max(3400, 900 + 45 * win.toastText.length))
        onTriggered: win.toastVisible = false
    }

    Shortcut { sequence: "Ctrl+1"; onActivated: win.currentIndex = 0 }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.currentIndex = 1 }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.currentIndex = 2 }
    Shortcut { sequence: "Ctrl+4"; onActivated: win.currentIndex = 3 }

    // Der Monitor läuft NUR im Task-Manager bei sichtbarem, aktivem Fenster.
    // Sonst: 0 % Hintergrund-CPU.
    readonly property bool monitorShouldRun: win.active
        && win.visibility !== Window.Hidden
        && win.visibility !== Window.Minimized
        && win.currentIndex === 2
        && actLoader.status === Loader.Ready && actLoader.item !== null && actLoader.item.needsTicks

    onMonitorShouldRunChanged: {
        if (!backend) return
        if (monitorShouldRun) backend.monitor.start()
        else backend.monitor.stop()
    }

    Component.onCompleted: {
        if (!backend) return
        Theme.mode = themeMode
        Theme.reduceTransparency = backend.settings.value("reduce_transparency") === true
        Theme.reduceMotion = reduceMotion
        applyTextSize()
        // Die Erstprüfung startet in main.py (einstellbar, Standard: ein).
    }

    Connections {
        target: backend ? backend.updates : null
        function onCheckDone(res) {
            win.updateCount = res && res.total ? res.total : 0
        }
        function onCheckFailed(_msg) {
            win.updateCount = 0
        }
    }

    Connections {
        target: backend ? backend.settings : null
        function onChanged() {
            win.themeMode = backend.settings.value("theme") || "dark"
            Theme.mode = win.themeMode
            Theme.reduceTransparency = backend.settings.value("reduce_transparency") === true
            win.reduceMotion = backend.settings.value("reduce_motion") === true
            Theme.reduceMotion = win.reduceMotion
            win.applyTextSize()
        }
    }

    Connections {
        target: backend ? backend : null
        function onNavigateRequested(index) {
            if (index >= 0 && index <= 3)
                win.currentIndex = index
        }
    }

    Connections {
        target: backend ? backend.installer : null
        function onAllDone(res) {
            if (res && res.kind === "updates") {
                var hasFail = res.failed && res.failed.length > 0
                // Nach der Installation den Stand frisch prüfen (außer bei Abbruch)
                if (!(res.failed && res.failed.indexOf("busy") >= 0))
                    backend.updates.check_async(true)
                win.showToast(hasFail ? "Updates mit Teilfehlern abgeschlossen"
                                      : "Alle Updates erfolgreich installiert", hasFail)
            }
        }
    }

    // ---------------------------------------------------------------- Hintergrund
    // Tiefes dunkles Canvas mit 2–3 dezenten Ambient-Lichtflächen (Canvas-Verläufe).
    Item {
        id: windowBg
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Theme.dark ? "#0D1017" : "#F7F8FB" }
                GradientStop { position: 0.5; color: Theme.bg }
                GradientStop { position: 1.0; color: Theme.dark ? "#07090E" : "#EDF0F5" }
            }
        }

        Canvas {
            id: ambientCanvas
            anchors.fill: parent
            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                function glow(x, y, r, color) {
                    var g = ctx.createRadialGradient(x, y, 0, x, y, r)
                    g.addColorStop(0, color)
                    g.addColorStop(1, "transparent")
                    ctx.fillStyle = g
                    ctx.beginPath()
                    ctx.arc(x, y, r, 0, Math.PI * 2)
                    ctx.fill()
                }
                if (Theme.dark) {
                    glow(width * 0.78, height * 0.06, width * 0.42, "rgba(56,120,255,0.16)")
                    glow(width * 0.08, height * 0.88, width * 0.36, "rgba(99,82,255,0.13)")
                    glow(width * 0.55, height * 1.02, width * 0.34, "rgba(45,212,255,0.07)")
                } else {
                    glow(width * 0.80, height * 0.04, width * 0.40, "rgba(10,132,255,0.10)")
                    glow(width * 0.06, height * 0.92, width * 0.34, "rgba(125,122,255,0.09)")
                }
            }
            Component.onCompleted: requestPaint()
            property bool watchedDark: Theme.dark
            onWatchedDarkChanged: requestPaint()
            // Beim Größenändern nicht jeden Pixel neu malen — kurz entprellen
            onWidthChanged: paintTimer.restart()
            onHeightChanged: paintTimer.restart()
        }

        Timer {
            id: paintTimer
            interval: 120
            onTriggered: ambientCanvas.requestPaint()
        }
    }

    // ---------------------------------------------------------------- Layout
    RowLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 16

        // --- Schwebende Liquid-Glass-Sidebar ---
        GlassSurface {
            Layout.preferredWidth: win.compactSidebar ? 76 : Theme.sidebarWidth
            Layout.fillHeight: true
            Layout.minimumWidth: win.compactSidebar ? 76 : 210
            radius: Theme.radiusSidebar
            backgroundItem: windowBg
            contentMargins: 12

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                // Marken-Zeile
                RowLayout {
                    Layout.leftMargin: 6
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    spacing: 11

                    Rectangle {
                        width: 36; height: 36
                        radius: 11
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Theme.accent }
                            GradientStop { position: 1.0; color: Theme.indigo }
                        }
                        border.color: Theme.glassBorder
                        border.width: 1
                        NavIcon {
                            anchors.centerIn: parent
                            name: "activity"
                            width: 19; height: 19
                            color: "#FFFFFF"
                        }
                    }
                    ColumnLayout {
                        visible: !win.compactSidebar
                        spacing: 1
                        Text {
                            text: "Kernwacht"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(16 * Theme.fontScale)
                            font.weight: Font.Bold
                            color: Theme.textPrimary
                            elide: Text.ElideRight
                        }
                        Text {
                            text: (backend && backend.distroName ? backend.distroName : "Linux") + " · alles im Blick"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            color: Theme.textSecondary
                            elide: Text.ElideRight
                        }
                    }
                }

                // Navigation: drei Bereiche oben, Einstellungen unten verankert.
                // Die Linse gleitet federnd (Spring 4.2 / Dämpfung 0.34).
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Rectangle {
                        id: navLens
                        x: 0
                        width: parent.width
                        height: 42
                        radius: Theme.radiusNavItem
                        color: Theme.navLens
                        border.color: Theme.navLensBorder
                        border.width: 1
                        y: win.currentIndex === 3 ? (parent.height - 42) : win.currentIndex * 43
                        Behavior on y {
                            SpringAnimation {
                                spring: Theme.springLens
                                damping: Theme.springLensDamping
                                epsilon: Theme.springEpsilon
                            }
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        Repeater {
                            model: [
                                { label: "Updates", icon: "updates" },
                                { label: "Apps", icon: "apps" },
                                { label: "Task-Manager", icon: "activity" }
                            ]
                            delegate: navItemDelegate
                        }

                        Item { Layout.fillHeight: true }

                        Loader {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 42
                            sourceComponent: navItemDelegate2
                        }
                    }
                }

                // Fußzeile mit Status-Punkt
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.hairline
                    }
                    RowLayout {
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
                        spacing: 8
                        Rectangle {
                            width: 7; height: 7
                            radius: 3.5
                            color: win.updateCount > 0 ? Theme.warn : Theme.ok
                            Behavior on color { ColorAnimation { duration: Theme.animMs; easing.type: Theme.easingSpring } }
                        }
                        Text {
                            visible: !win.compactSidebar
                            text: win.updateCount > 0
                                ? (win.updateCount === 1 ? "1 Update verfügbar" : win.updateCount + " Updates verfügbar")
                                : "Dein System ist aktuell"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            color: Theme.textSecondary
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }
            }
        }

        // --- Inhalt (genau 4 Bereiche, Lazy Loading) ---
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: win.currentIndex
            clip: true

            Loader {
                active: win.loadedUpdates
                enabled: win.currentIndex === 0
                opacity: win.currentIndex === 0 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingFade } }
                sourceComponent: UpdatesView { onToastRequested: (m, err) => win.showToast(m, err) }
            }
            Loader {
                active: win.loadedApps
                enabled: win.currentIndex === 1
                opacity: win.currentIndex === 1 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingFade } }
                sourceComponent: AppsView { onToastRequested: (m, err) => win.showToast(m, err) }
            }
            Loader {
                id: actLoader
                active: win.loadedActivity
                enabled: win.currentIndex === 2
                opacity: win.currentIndex === 2 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingFade } }
                sourceComponent: ActivityView { onToastRequested: (m, err) => win.showToast(m, err) }
            }
            Loader {
                active: win.loadedSettings
                enabled: win.currentIndex === 3
                opacity: win.currentIndex === 3 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingFade } }
                sourceComponent: SettingsView { onToastRequested: (m, err) => win.showToast(m, err) }
            }
        }
    }

    // Nav-Zeilen (Komponenten für die drei oberen + Einstellungen unten)
    Component {
        id: navItemDelegate
        Rectangle {
            required property var modelData
            required property int index
            readonly property bool isCurrent: win.currentIndex === index
            Layout.fillWidth: true
            implicitHeight: 42
            radius: Theme.radiusNavItem
            color: "transparent"
            focus: true
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: modelData.label + ", Steuerung+" + (index + 1)
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    win.currentIndex = index
                    event.accepted = true
                }
            }
            scale: navMa.pressed ? 0.975 : 1.0
            Behavior on scale {
                SpringAnimation {
                    spring: Theme.springPress
                    damping: Theme.springPressDamping
                    epsilon: Theme.springEpsilon
                }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: Theme.radiusNavItem
                color: "transparent"
                border.color: Theme.accent
                border.width: 2
                visible: parent.activeFocus
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 11
                anchors.rightMargin: 10
                spacing: 10

                NavIcon {
                    name: modelData.icon
                    width: 18; height: 18
                    color: isCurrent || navMa.containsMouse ? Theme.textPrimary : Theme.subtext
                    opacity: isCurrent || navMa.containsMouse ? 1.0 : 0.8
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSpring } }
                }
                Text {
                    visible: !win.compactSidebar
                    text: modelData.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(14 * Theme.fontScale)
                    font.weight: isCurrent ? Font.DemiBold : Font.Medium
                    color: isCurrent || navMa.containsMouse ? Theme.textPrimary : Theme.subtext
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSpring } }
                }
                Rectangle {
                    visible: index === 0 && win.updateCount > 0
                    implicitWidth: Math.max(22, badgeCountText.implicitWidth + 12)
                    implicitHeight: 22
                    radius: Theme.radiusPill
                    color: Theme.accent
                    Text {
                        id: badgeCountText
                        anchors.centerIn: parent
                        text: win.updateCount > 99 ? "99+" : String(win.updateCount)
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(11 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: "#FFFFFF"
                    }
                }
            }

            MouseArea {
                id: navMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    parent.forceActiveFocus()
                    win.currentIndex = index
                }
            }
        }
    }

    Component {
        id: navItemDelegate2
        Rectangle {
            readonly property bool isCurrent: win.currentIndex === 3
            Layout.fillWidth: true
            implicitHeight: 42
            radius: Theme.radiusNavItem
            color: "transparent"
            focus: true
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: "Einstellungen, Steuerung+4"
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    win.currentIndex = 3
                    event.accepted = true
                }
            }
            scale: navMa2.pressed ? 0.975 : 1.0
            Behavior on scale {
                SpringAnimation {
                    spring: Theme.springPress
                    damping: Theme.springPressDamping
                    epsilon: Theme.springEpsilon
                }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: Theme.radiusNavItem
                color: "transparent"
                border.color: Theme.accent
                border.width: 2
                visible: parent.activeFocus
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 11
                anchors.rightMargin: 10
                spacing: 10

                NavIcon {
                    name: "settings"
                    width: 18; height: 18
                    color: isCurrent || navMa2.containsMouse ? Theme.textPrimary : Theme.subtext
                    opacity: isCurrent || navMa2.containsMouse ? 1.0 : 0.8
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSpring } }
                }
                Text {
                    visible: !win.compactSidebar
                    text: "Einstellungen"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(14 * Theme.fontScale)
                    font.weight: isCurrent ? Font.DemiBold : Font.Medium
                    color: isCurrent || navMa2.containsMouse ? Theme.textPrimary : Theme.subtext
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSpring } }
                }
            }

            MouseArea {
                id: navMa2
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    parent.forceActiveFocus()
                    win.currentIndex = 3
                }
            }
        }
    }

    // --- Glass-Toast (oben mittig, gleitend) ---
    GlassSurface {
        id: toastPill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: win.toastVisible ? 18 : -16
        opacity: win.toastVisible ? 1 : 0
        scale: win.toastVisible ? 1.0 : 0.96
        visible: opacity > 0.01
        radius: Theme.radiusPill
        backgroundItem: windowBg
        elevated: true
        contentMargins: 10
        z: 99
        Accessible.role: Accessible.AlertMessage
        Accessible.name: win.toastText

        Behavior on opacity { NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingSpring } }
        Behavior on anchors.topMargin {
            SpringAnimation {
                spring: Theme.springLens
                damping: Theme.springLensDamping
                epsilon: Theme.springEpsilon
            }
        }
        Behavior on scale {
            SpringAnimation {
                spring: Theme.springPress
                damping: Theme.springPressDamping
                epsilon: Theme.springEpsilon
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8
            Text {
                text: win.toastError ? "!" : "✓"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(13 * Theme.fontScale)
                font.weight: Font.Bold
                color: win.toastError ? Theme.danger : Theme.ok
            }
            Text {
                text: win.toastText
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(13 * Theme.fontScale)
                font.weight: Font.Medium
                color: Theme.textPrimary
                wrapMode: Text.WordWrap
                Layout.maximumWidth: win ? Math.max(200, win.width - 160) : 400
            }
        }
    }
}
