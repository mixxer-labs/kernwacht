import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import QtQuick.Window
import "views"
import "components"
import Kernwacht

Controls.ApplicationWindow {
    id: win
    width: 1200
    height: 790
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
    readonly property bool compactSidebar: width < 960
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

    onUpdateCountChanged: {
        if (!Theme.reduceMotion && updateCount > 0)
            badgePopAnim.restart()
    }

    function applyTextSize() {
        if (!backend) return
        var ts = backend.settings.value("text_size") || "standard"
        Theme.fontScale = ts === "extra" ? 1.25 : (ts === "large" ? 1.12 : 1.0)
    }

    function showToast(msg, isError) {
        if (!msg) return
        toastText = msg
        toastError = !!isError
        toastVisible = true
        toastTimer.restart()
    }

    function refreshCurrentView() {
        if (!backend) return
        if (currentIndex === 0) {
            if (updLoader.item && updLoader.item.doCheck) updLoader.item.doCheck()
            else backend.updates.check_async(true)
        } else if (currentIndex === 1) {
            backend.apps.scan_async()
        } else if (currentIndex === 3) {
            backend.cleaner.sizes_async()
            if (setLoader.item && setLoader.item.refreshAll) setLoader.item.refreshAll()
        }
    }

    Timer {
        id: toastTimer
        interval: Math.min(10000, Math.max(3200, 900 + 42 * win.toastText.length))
        onTriggered: win.toastVisible = false
    }

    Shortcut { sequence: "Ctrl+1"; onActivated: win.currentIndex = 0 }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.currentIndex = 1 }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.currentIndex = 2 }
    Shortcut { sequence: "Ctrl+4"; onActivated: win.currentIndex = 3 }
    Shortcut { sequence: "Ctrl+R"; onActivated: win.refreshCurrentView() }
    Shortcut { sequence: "F5"; onActivated: win.refreshCurrentView() }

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
        target: updLoader.item
        function onActiveTotalCountChanged() {
            if (updLoader.item && updLoader.item.result)
                win.updateCount = updLoader.item.activeTotalCount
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
                if (!(res.failed && res.failed.indexOf("busy") >= 0))
                    backend.updates.check_async(true)
                win.showToast(hasFail ? "Updates mit Teilfehlern abgeschlossen"
                                      : "Alle Updates erfolgreich installiert", hasFail)
            }
        }
    }

    // ---------------------------------------------------------------- Hintergrund
    // Tiefes Obsidian-Canvas mit sanften Ambient-Lichtflächen.
    Item {
        id: windowBg
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Theme.dark ? "#0D111A" : "#F7F8FC" }
                GradientStop { position: 0.55; color: Theme.bg }
                GradientStop { position: 1.0; color: Theme.dark ? "#06080D" : "#ECEFF6" }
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
                    glow(width * 0.80, height * 0.08, width * 0.44, "rgba(42,118,255,0.18)")
                    glow(width * 0.06, height * 0.86, width * 0.36, "rgba(102,88,255,0.15)")
                    glow(width * 0.52, height * 1.00, width * 0.34, "rgba(45,212,255,0.08)")
                } else {
                    glow(width * 0.82, height * 0.04, width * 0.42, "rgba(0,102,214,0.09)")
                    glow(width * 0.06, height * 0.90, width * 0.34, "rgba(94,92,230,0.08)")
                }
            }
            Component.onCompleted: requestPaint()
            property bool watchedDark: Theme.dark
            onWatchedDarkChanged: requestPaint()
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

        // --- Schwebende Liquid-Glass-Sidebar (strikt begrenzte Breite + Clip!) ---
        GlassSurface {
            id: sidebar
            readonly property int targetW: win.compactSidebar ? 72 : Theme.sidebarWidth
            Layout.preferredWidth: targetW
            Layout.minimumWidth: targetW
            Layout.maximumWidth: targetW
            Layout.fillHeight: true
            radius: Theme.radiusSidebar
            backgroundItem: windowBg
            contentMargins: 11

            Behavior on Layout.preferredWidth {
                NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingSmooth }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10
                clip: true

                // Marken-Zeile (Layout.fillWidth erzwingt sauberes Elide statt Überlauf!)
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: win.compactSidebar ? 7 : 5
                    Layout.rightMargin: 2
                    Layout.topMargin: 4
                    Layout.bottomMargin: 6
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        radius: 11
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Theme.accent }
                            GradientStop { position: 1.0; color: Theme.indigo }
                        }
                        border.color: Qt.rgba(1, 1, 1, 0.24)
                        border.width: 1
                        scale: brandMa.pressed ? 0.90 : (brandMa.containsMouse ? 1.06 : 1.0)
                        Behavior on scale {
                            SpringAnimation {
                                spring: Theme.springPop
                                damping: Theme.springPopDamping
                                epsilon: Theme.springEpsilon
                            }
                        }
                        NavIcon {
                            anchors.centerIn: parent
                            name: "activity"
                            width: 19; height: 19
                            color: "#FFFFFF"
                        }
                        MouseArea {
                            id: brandMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.currentIndex = 0
                        }
                    }

                    ColumnLayout {
                        visible: !win.compactSidebar
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: "Kernwacht"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(15.5 * Theme.fontScale)
                            font.weight: Font.Bold
                            color: Theme.textPrimary
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: (backend && backend.distroShortName ? backend.distroShortName : "Linux")
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(11.5 * Theme.fontScale)
                            color: Theme.textSecondary
                            elide: Text.ElideRight
                        }
                    }
                }

                // Navigation: drei Bereiche oben, Einstellungen unten verankert.
                // Die Glas-Linse gleitet elastisch (SpringAnimation).
                Item {
                    id: navContainer
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    Rectangle {
                        id: navLens
                        x: 0
                        width: parent.width
                        height: 42
                        radius: Theme.radiusNavItem
                        color: Theme.navLens
                        border.color: Theme.navLensBorder
                        border.width: 1
                        y: win.currentIndex === 3 ? (parent.height - 42) : win.currentIndex * 46
                        Behavior on y {
                            SpringAnimation {
                                spring: Theme.springLens
                                damping: Theme.springLensDamping
                                epsilon: Theme.springEpsilon
                            }
                        }
                        // Feine Lichtkante auf der aktiven Nav-Linse
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            anchors.topMargin: 1
                            height: 1
                            color: Qt.rgba(1, 1, 1, Theme.dark ? 0.25 : 0.7)
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 4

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

                // Fußzeile mit lebendigem Status-Punkt & Versionshinweis
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.hairline
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: win.compactSidebar ? 18 : 6
                        Layout.rightMargin: 4
                        Layout.bottomMargin: 2
                        spacing: 8
                        Rectangle {
                            id: statusDot
                            width: 8; height: 8
                            radius: 4
                            color: win.updateCount > 0 ? Theme.warn : Theme.ok
                            Behavior on color { ColorAnimation { duration: Theme.animMs; easing.type: Theme.easingSmooth } }
                            SequentialAnimation on opacity {
                                running: win.updateCount > 0 && !Theme.reduceMotion
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.45; duration: 1100; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1.0; duration: 1100; easing.type: Easing.InOutSine }
                            }
                        }
                        Text {
                            visible: !win.compactSidebar
                            text: win.updateCount > 0
                                ? (win.updateCount === 1 ? "1 Update offen" : win.updateCount + " Updates offen")
                                : "Alles aktuell"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(11.5 * Theme.fontScale)
                            color: Theme.textSecondary
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text {
                            visible: !win.compactSidebar && backend !== null
                            text: "v" + (backend ? backend.version() : "")
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(10.5 * Theme.fontScale)
                            color: Theme.textTertiary
                        }
                    }
                }
            }
        }

        // --- Inhalt (4 Ansichten mit Keepalive + sanftem Einfliegen) ---
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: win.currentIndex
            clip: true

            Loader {
                id: updLoader
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: win.loadedUpdates
                enabled: win.currentIndex === 0
                opacity: win.currentIndex === 0 ? 1 : 0
                transform: Translate {
                    y: win.currentIndex === 0 ? 0 : (Theme.reduceMotion ? 0 : 10)
                    Behavior on y { SpringAnimation { spring: Theme.springEnter; damping: Theme.springEnterDamping; epsilon: 0.2 } }
                }
                Behavior on opacity { NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingFade } }
                sourceComponent: UpdatesView { onToastRequested: (m, err) => win.showToast(m, err) }
            }
            Loader {
                id: appsLoader
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: win.loadedApps
                enabled: win.currentIndex === 1
                opacity: win.currentIndex === 1 ? 1 : 0
                transform: Translate {
                    y: win.currentIndex === 1 ? 0 : (Theme.reduceMotion ? 0 : 10)
                    Behavior on y { SpringAnimation { spring: Theme.springEnter; damping: Theme.springEnterDamping; epsilon: 0.2 } }
                }
                Behavior on opacity { NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingFade } }
                sourceComponent: AppsView { onToastRequested: (m, err) => win.showToast(m, err) }
            }
            Loader {
                id: actLoader
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: win.loadedActivity
                enabled: win.currentIndex === 2
                opacity: win.currentIndex === 2 ? 1 : 0
                transform: Translate {
                    y: win.currentIndex === 2 ? 0 : (Theme.reduceMotion ? 0 : 10)
                    Behavior on y { SpringAnimation { spring: Theme.springEnter; damping: Theme.springEnterDamping; epsilon: 0.2 } }
                }
                Behavior on opacity { NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingFade } }
                sourceComponent: ActivityView { onToastRequested: (m, err) => win.showToast(m, err) }
            }
            Loader {
                id: setLoader
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: win.loadedSettings
                enabled: win.currentIndex === 3
                opacity: win.currentIndex === 3 ? 1 : 0
                transform: Translate {
                    y: win.currentIndex === 3 ? 0 : (Theme.reduceMotion ? 0 : 10)
                    Behavior on y { SpringAnimation { spring: Theme.springEnter; damping: Theme.springEnterDamping; epsilon: 0.2 } }
                }
                Behavior on opacity { NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingFade } }
                sourceComponent: SettingsView { onToastRequested: (m, err) => win.showToast(m, err) }
            }
        }
    }

    // Badge-Pop-Animation bei neuen Updates
    SequentialAnimation {
        id: badgePopAnim
        PropertyAction { target: win; property: "_badgeScale"; value: 1.28 }
        SpringAnimation {
            target: win
            property: "_badgeScale"
            to: 1.0
            spring: Theme.springPop
            damping: Theme.springPopDamping
            epsilon: Theme.springEpsilon
        }
    }
    property real _badgeScale: 1.0

    // Nav-Zeile (oben: Updates, Apps, Task-Manager)
    Component {
        id: navItemDelegate
        Item {
            id: navItem
            required property var modelData
            required property int index
            readonly property bool isCurrent: win.currentIndex === index
            property bool showFocusRing: false
            property bool _fromMouse: false
            Layout.fillWidth: true
            implicitHeight: 42
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: modelData.label + ", Steuerung+" + (index + 1)
            onActiveFocusChanged: {
                showFocusRing = activeFocus && !_fromMouse
                if (!activeFocus) _fromMouse = false
            }
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    win.currentIndex = index
                    event.accepted = true
                }
            }
            scale: navMa.pressed ? 0.96 : 1.0
            Behavior on scale {
                SpringAnimation {
                    spring: Theme.springPress
                    damping: Theme.springPressDamping
                    epsilon: Theme.springEpsilon
                }
            }

            // Subtiles Hover-Fill (nur bei nicht-aktiver Zeile)
            Rectangle {
                anchors.fill: parent
                radius: Theme.radiusNavItem
                color: navMa.containsMouse && !navItem.isCurrent ? Theme.surfaceHover : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
            }

            // Fokus-Ring ausschließlich bei Tastatur-Navigation
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: Theme.radiusNavItem
                color: "transparent"
                border.color: Theme.accent
                border.width: 2
                visible: navItem.activeFocus && navItem.showFocusRing
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: win.compactSidebar ? 16 : 12
                anchors.rightMargin: win.compactSidebar ? 8 : 10
                spacing: 10

                NavIcon {
                    name: modelData.icon
                    width: 18; height: 18
                    color: navItem.isCurrent ? Theme.accent
                         : (navMa.containsMouse ? Theme.textPrimary : Theme.subtext)
                    opacity: navItem.isCurrent || navMa.containsMouse ? 1.0 : 0.82
                    scale: navItem.isCurrent && !Theme.reduceMotion ? 1.08 : 1.0
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
                    Behavior on scale {
                        SpringAnimation {
                            spring: Theme.springPop
                            damping: Theme.springPopDamping
                            epsilon: Theme.springEpsilon
                        }
                    }
                }
                Text {
                    visible: !win.compactSidebar
                    text: modelData.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13.5 * Theme.fontScale)
                    font.weight: navItem.isCurrent ? Font.DemiBold : Font.Medium
                    color: navItem.isCurrent || navMa.containsMouse ? Theme.textPrimary : Theme.subtext
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
                }
                Rectangle {
                    visible: index === 0 && win.updateCount > 0 && !win.compactSidebar
                    implicitWidth: Math.max(22, badgeCountText.implicitWidth + 12)
                    implicitHeight: 20
                    radius: Theme.radiusPill
                    color: Theme.accent
                    scale: win._badgeScale
                    Text {
                        id: badgeCountText
                        anchors.centerIn: parent
                        text: win.updateCount > 99 ? "99+" : String(win.updateCount)
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(11 * Theme.fontScale)
                        font.weight: Font.Bold
                        color: "#FFFFFF"
                    }
                }
            }

            // Kompakter Eck-Punkt im eingeklappten Zustand
            Rectangle {
                visible: index === 0 && win.updateCount > 0 && win.compactSidebar
                width: 9; height: 9; radius: 4.5
                color: Theme.accent
                border.color: Theme.bg
                border.width: 1.5
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: 7
                anchors.rightMargin: 9
                scale: win._badgeScale
            }

            MouseArea {
                id: navMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    navItem.showFocusRing = false
                    win.currentIndex = index
                }
            }
        }
    }

    // Nav-Zeile (unten: Einstellungen)
    Component {
        id: navItemDelegate2
        Item {
            id: navItem2
            readonly property bool isCurrent: win.currentIndex === 3
            property bool showFocusRing: false
            property bool _fromMouse: false
            Layout.fillWidth: true
            implicitHeight: 42
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: "Einstellungen, Steuerung+4"
            onActiveFocusChanged: {
                showFocusRing = activeFocus && !_fromMouse
                if (!activeFocus) _fromMouse = false
            }
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    win.currentIndex = 3
                    event.accepted = true
                }
            }
            scale: navMa2.pressed ? 0.96 : 1.0
            Behavior on scale {
                SpringAnimation {
                    spring: Theme.springPress
                    damping: Theme.springPressDamping
                    epsilon: Theme.springEpsilon
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: Theme.radiusNavItem
                color: navMa2.containsMouse && !navItem2.isCurrent ? Theme.surfaceHover : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: Theme.radiusNavItem
                color: "transparent"
                border.color: Theme.accent
                border.width: 2
                visible: navItem2.activeFocus && navItem2.showFocusRing
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: win.compactSidebar ? 16 : 12
                anchors.rightMargin: win.compactSidebar ? 8 : 10
                spacing: 10

                NavIcon {
                    name: "settings"
                    width: 18; height: 18
                    color: navItem2.isCurrent ? Theme.accent
                         : (navMa2.containsMouse ? Theme.textPrimary : Theme.subtext)
                    opacity: navItem2.isCurrent || navMa2.containsMouse ? 1.0 : 0.82
                    rotation: navItem2.isCurrent && !Theme.reduceMotion ? 30 : 0
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
                    Behavior on rotation {
                        SpringAnimation {
                            spring: Theme.springPop
                            damping: Theme.springPopDamping
                            epsilon: 0.2
                        }
                    }
                }
                Text {
                    visible: !win.compactSidebar
                    text: "Einstellungen"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13.5 * Theme.fontScale)
                    font.weight: navItem2.isCurrent ? Font.DemiBold : Font.Medium
                    color: navItem2.isCurrent || navMa2.containsMouse ? Theme.textPrimary : Theme.subtext
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
                }
            }

            MouseArea {
                id: navMa2
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    navItem2.showFocusRing = false
                    win.currentIndex = 3
                }
            }
        }
    }

    // --- Schwebender Glass-Toast (oben mittig, bouncy + klickbar zum Schließen) ---
    GlassSurface {
        id: toastPill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: win.toastVisible ? 18 : -48
        opacity: win.toastVisible ? 1 : 0
        scale: win.toastVisible ? 1.0 : 0.90
        visible: opacity > 0.01
        radius: Theme.radiusPill
        backgroundItem: windowBg
        elevated: true
        contentMargins: 11
        z: 99
        Accessible.role: Accessible.AlertMessage
        Accessible.name: win.toastText

        Behavior on opacity { NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
        Behavior on anchors.topMargin {
            SpringAnimation {
                spring: Theme.springEnter
                damping: Theme.springEnterDamping
                epsilon: 0.2
            }
        }
        Behavior on scale {
            SpringAnimation {
                spring: Theme.springPop
                damping: Theme.springPopDamping
                epsilon: Theme.springEpsilon
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8
            Rectangle {
                width: 20; height: 20; radius: 10
                color: Qt.alpha(win.toastError ? Theme.danger : Theme.ok, 0.20)
                Text {
                    anchors.centerIn: parent
                    text: win.toastError ? "!" : "✓"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(12 * Theme.fontScale)
                    font.weight: Font.Bold
                    color: win.toastError ? Theme.danger : Theme.ok
                }
            }
            Text {
                text: win.toastText
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(13 * Theme.fontScale)
                font.weight: Font.Medium
                color: Theme.textPrimary
                wrapMode: Text.WordWrap
                Layout.maximumWidth: win ? Math.max(200, win.width - 180) : 420
            }
            Text {
                text: "×"
                font.pixelSize: Math.round(15 * Theme.fontScale)
                color: Theme.textSecondary
                Layout.leftMargin: 4
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.toastVisible = false
                }
            }
        }
    }
}
