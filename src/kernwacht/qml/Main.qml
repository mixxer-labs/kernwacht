import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import QtQuick.Window
import "views"
import "components"
import Kernwacht

Controls.ApplicationWindow {
    id: win
    width: 1220
    height: 800
    minimumWidth: 760
    minimumHeight: 560
    visible: true
    title: "Kernwacht"
    color: Theme.bg

    // ---------------------------------------------------------------- Zustand
    // 0 Updates · 1 Apps · 2 Task-Manager · 3 Versionen · 4 Einstellungen (unten verankert)
    property int currentIndex: 0
    property int updateCount: 0
    property string themeMode: backend ? backend.settings.value("theme") || "dark" : "dark"
    property bool reduceMotion: backend ? backend.settings.value("reduce_motion") === true : false
    property string toastText: ""
    property bool toastError: false
    property bool toastVisible: false
    readonly property bool compactSidebar: width < 960
    property bool loadedUpdates: true
    property bool loadedApps: false
    property bool loadedActivity: false
    property bool loadedVersions: false
    property bool loadedSettings: false

    onCurrentIndexChanged: {
        if (currentIndex === 0) loadedUpdates = true
        else if (currentIndex === 1) loadedApps = true
        else if (currentIndex === 2) loadedActivity = true
        else if (currentIndex === 3) loadedVersions = true
        else if (currentIndex === 4) loadedSettings = true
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
            if (verLoader.item && verLoader.item.refreshAll) verLoader.item.refreshAll()
        } else if (currentIndex === 4) {
            backend.cleaner.sizes_async()
            if (setLoader.item && setLoader.item.refreshAll) setLoader.item.refreshAll()
        }
    }

    function openCommandPalette() {
        palette.actions = buildPaletteActions()
        palette.open()
    }

    function buildPaletteActions() {
        var list = [
            { id: "nav-updates", title: "Updates öffnen", group: "Navigation", icon: "updates", shortcut: "Strg+1", keywords: "aktualisieren system" },
            { id: "nav-apps", title: "Apps öffnen", group: "Navigation", icon: "apps", shortcut: "Strg+2", keywords: "programme installiert" },
            { id: "nav-discover", title: "Neue Apps entdecken", group: "Navigation", icon: "search", shortcut: "", keywords: "store flathub installieren" },
            { id: "nav-activity", title: "Task-Manager öffnen", group: "Navigation", icon: "activity", shortcut: "Strg+3", keywords: "cpu ram prozesse" },
            { id: "nav-activity-bg", title: "Hintergrund-Prozesse anzeigen", group: "Navigation", icon: "activity", shortcut: "", keywords: "dienste system" },
            { id: "nav-versions", title: "Versionen-Zentrum öffnen", group: "Navigation", icon: "versions", shortcut: "Strg+4", keywords: "releases snapshots pins verlauf" },
            { id: "nav-versions-snaps", title: "Snapshots & Vergleich öffnen", group: "Versionsverwaltung", icon: "versions", shortcut: "", keywords: "diff backup stand" },
            { id: "nav-versions-pins", title: "Pausierte Updates verwalten", group: "Versionsverwaltung", icon: "shield", shortcut: "", keywords: "pin übersprungen eingefroren" },
            { id: "snap-create", title: "System-Snapshot jetzt erstellen", group: "Versionsverwaltung", icon: "versions", shortcut: "", keywords: "sichern backup zustand" },
            { id: "nav-settings", title: "Einstellungen öffnen", group: "Navigation", icon: "settings", shortcut: "Strg+,", keywords: "optionen polkit" },
            { id: "upd-check", title: "Nach Updates suchen", group: "Updates", icon: "updates", shortcut: "Strg+R", keywords: "prüfen neu" },
            { id: "upd-history", title: "Update-Verlauf öffnen", group: "Updates", icon: "clock", shortcut: "", keywords: "historie log" },
            { id: "apps-export", title: "App-Liste als Markdown kopieren", group: "Apps", icon: "apps", shortcut: "", keywords: "export backup liste" },
            { id: "kw-check", title: "Nach Kernwacht-Update suchen", group: "App-Update", icon: "updates", shortcut: "", keywords: "self update github release" },
            { id: "care-clean", title: "Speicher aufräumen", group: "Systemsteuerung", icon: "care", shortcut: "", keywords: "cache papierkorb bereinigen" },
            { id: "theme-dark", title: "Design: Dunkel", group: "Darstellung", icon: "settings", shortcut: "", keywords: "dark mode" },
            { id: "theme-light", title: "Design: Hell", group: "Darstellung", icon: "today", shortcut: "", keywords: "light mode" },
            { id: "theme-system", title: "Design: System", group: "Darstellung", icon: "settings", shortcut: "", keywords: "automatisch" },
            { id: "motion-toggle", title: reduceMotion ? "Animationen aktivieren" : "Reduzierte Bewegung aktivieren", group: "Barrierefreiheit", icon: "settings", shortcut: "", keywords: "motion" },
            { id: "diag-copy", title: "Diagnosebericht kopieren", group: "Werkzeuge", icon: "shield", shortcut: "", keywords: "support info" },
            { id: "shortcuts", title: "Tastaturkürzel anzeigen", group: "Hilfe", icon: "keyboard", shortcut: "Strg+/", keywords: "hotkeys" },
            { id: "reboot", title: "Computer neu starten …", group: "Systemsteuerung", icon: "power", shortcut: "", keywords: "neustart reboot" }
        ]
        if (backend && backend.powerAvailable()) {
            var profs = backend.powerChoices()
            for (var i = 0; i < profs.length; i++) {
                var p = String(profs[i])
                var lbl = p === "power-saver" ? "Energiesparen"
                        : (p === "balanced" ? "Ausbalanciert" : "Leistung")
                list.push({
                    id: "power-" + p,
                    title: "Energieprofil: " + lbl,
                    group: "Systemsteuerung",
                    icon: "bolt",
                    shortcut: "",
                    keywords: "akku strom energie modus"
                })
            }
        }
        return list
    }

    function executePaletteAction(actionId) {
        if (!backend) return
        if (actionId === "nav-updates") win.currentIndex = 0
        else if (actionId === "nav-apps") {
            win.currentIndex = 1
            if (appsLoader.item) appsLoader.item.mode = "installed"
        } else if (actionId === "nav-discover") {
            win.loadedApps = true
            win.currentIndex = 1
            Qt.callLater(function () { if (appsLoader.item) appsLoader.item.mode = "discover" })
        } else if (actionId === "nav-activity") {
            win.currentIndex = 2
            if (actLoader.item) actLoader.item.tab = "apps"
        } else if (actionId === "nav-activity-bg") {
            win.loadedActivity = true
            win.currentIndex = 2
            Qt.callLater(function () { if (actLoader.item) actLoader.item.tab = "background" })
        } else if (actionId === "nav-versions") {
            win.currentIndex = 3
            if (verLoader.item) verLoader.item.tab = "releases"
        } else if (actionId === "nav-versions-snaps") {
            win.loadedVersions = true
            win.currentIndex = 3
            Qt.callLater(function () { if (verLoader.item) verLoader.item.tab = "snapshots" })
        } else if (actionId === "nav-versions-pins") {
            win.loadedVersions = true
            win.currentIndex = 3
            Qt.callLater(function () { if (verLoader.item) verLoader.item.tab = "pins" })
        } else if (actionId === "snap-create") {
            if (backend.snapshots) {
                backend.snapshots.createAsync("Schnell-Snapshot", "manual")
                win.showToast("Snapshot wird erstellt …", false)
            }
        } else if (actionId === "nav-settings") {
            win.currentIndex = 4
            if (setLoader.item) setLoader.item.sectionFilter = "all"
        } else if (actionId === "apps-export") {
            if (backend.copyAppsMarkdown()) win.showToast("App-Liste als Markdown kopiert", false)
        } else if (actionId === "kw-check") {
            win.currentIndex = 3
            if (backend.appUpdate) {
                backend.appUpdate.check_async(true)
                backend.appUpdate.fetch_releases_async()
            }
        } else if (actionId === "upd-check") {
            win.currentIndex = 0
            Qt.callLater(function () {
                if (updLoader.item && updLoader.item.doCheck) updLoader.item.doCheck()
                else backend.updates.check_async(true)
            })
        } else if (actionId === "upd-history") {
            win.loadedVersions = true
            win.currentIndex = 3
            Qt.callLater(function () { if (verLoader.item) verLoader.item.tab = "history" })
        } else if (actionId === "care-clean") {
            win.loadedSettings = true
            win.currentIndex = 4
            Qt.callLater(function () {
                if (setLoader.item) setLoader.item.sectionFilter = "care"
                backend.cleaner.sizes_async()
            })
        } else if (actionId === "theme-dark") {
            backend.settings.set("theme", "dark")
            win.showToast("Dunkles Design aktiviert", false)
        } else if (actionId === "theme-light") {
            backend.settings.set("theme", "light")
            win.showToast("Helles Design aktiviert", false)
        } else if (actionId === "theme-system") {
            backend.settings.set("theme", "system")
            win.showToast("System-Design aktiviert", false)
        } else if (actionId === "motion-toggle") {
            var next = !win.reduceMotion
            backend.settings.set("reduce_motion", next)
            win.showToast(next ? "Reduzierte Bewegung aktiviert" : "Animationen aktiviert", false)
        } else if (actionId === "diag-copy") {
            if (backend.copyDiagnostics()) win.showToast("Diagnose in die Zwischenablage kopiert", false)
            else win.showToast("Diagnose konnte nicht kopiert werden", true)
        } else if (actionId === "shortcuts") {
            shortcutsDialog.open()
        } else if (actionId === "reboot") {
            globalRestartDialog.open()
        } else if (actionId.indexOf("power-") === 0) {
            var prof = actionId.slice(6)
            var ok = backend.powerSet(prof)
            win.showToast(ok ? "Energieprofil geändert" : "Energieprofil konnte nicht geändert werden", !ok)
        }
    }

    Timer {
        id: toastTimer
        interval: Math.min(10000, Math.max(3000, 900 + 40 * win.toastText.length))
        onTriggered: win.toastVisible = false
    }

    Shortcut { sequence: "Ctrl+1"; onActivated: win.currentIndex = 0 }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.currentIndex = 1 }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.currentIndex = 2 }
    Shortcut { sequence: "Ctrl+4"; onActivated: win.currentIndex = 3 }
    Shortcut { sequence: "Ctrl+5"; onActivated: win.currentIndex = 4 }
    Shortcut { sequence: "Ctrl+,"; onActivated: win.currentIndex = 4 }
    Shortcut { sequence: "Ctrl+K"; onActivated: win.openCommandPalette() }
    Shortcut { sequence: "Ctrl+/"; onActivated: shortcutsDialog.open() }
    Shortcut { sequence: "Ctrl+R"; onActivated: win.refreshCurrentView() }
    Shortcut { sequence: "F5"; onActivated: win.refreshCurrentView() }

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
            if (index >= 0 && index <= 4)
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

    // ---------------------------------------------------------------- macOS Split-View
    RowLayout {
        anchors.fill: parent
        spacing: 0

        // --- Seitenleiste (klassischer macOS-Dark-Mode: ruhig, flach, 1px Trennlinie) ---
        Rectangle {
            id: sidebar
            readonly property int targetW: win.compactSidebar ? 68 : Theme.sidebarWidth
            Layout.preferredWidth: targetW
            Layout.minimumWidth: targetW
            Layout.maximumWidth: targetW
            Layout.fillHeight: true
            color: Theme.sidebarBg
            clip: true

            Behavior on Layout.preferredWidth {
                NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingSmooth }
            }

            // Rechte 1-px-Trennlinie
            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: 1
                color: Theme.sidebarBorder
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                anchors.rightMargin: 13
                spacing: 8

                // Marken-Zeile
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: win.compactSidebar ? 4 : 4
                    Layout.topMargin: 6
                    Layout.bottomMargin: 6
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        radius: 9
                        color: Theme.accent
                        scale: brandMa.pressed ? 0.94 : 1.0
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
                            width: 18; height: 18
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
                        spacing: 0
                        Text {
                            Layout.fillWidth: true
                            text: "Kernwacht"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(14.5 * Theme.fontScale)
                            font.weight: Font.Bold
                            color: Theme.textPrimary
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: (backend && backend.distroShortName ? backend.distroShortName : "Linux")
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(11 * Theme.fontScale)
                            color: Theme.textSecondary
                            elide: Text.ElideRight
                        }
                    }
                }

                // Spotlight-/Schnellbefehl-Trigger (Strg+K)
                Rectangle {
                    id: cmdTrigger
                    Layout.fillWidth: true
                    implicitHeight: 32
                    radius: Theme.radiusSmall
                    color: cmdMa.containsMouse ? Theme.surfaceHover
                         : (Theme.dark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.05))
                    border.color: cmdTrigger.activeFocus && cmdTrigger.showFocusRing
                        ? Theme.accent : Theme.hairline
                    border.width: cmdTrigger.activeFocus && cmdTrigger.showFocusRing ? 2 : 1
                    property bool showFocusRing: false
                    property bool _fromMouse: false
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: "Schnellbefehle öffnen, Steuerung+K"
                    onActiveFocusChanged: {
                        showFocusRing = activeFocus && !_fromMouse
                        if (!activeFocus) _fromMouse = false
                    }
                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            win.openCommandPalette()
                            event.accepted = true
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: win.compactSidebar ? 12 : 9
                        anchors.rightMargin: win.compactSidebar ? 10 : 8
                        spacing: 7
                        NavIcon {
                            name: "search"
                            width: 14; height: 14
                            color: Theme.textSecondary
                        }
                        Text {
                            visible: !win.compactSidebar
                            text: "Schnellbefehle …"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            color: Theme.textTertiary
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            visible: !win.compactSidebar
                            implicitWidth: cmdKeyTxt.implicitWidth + 8
                            implicitHeight: 18
                            radius: 4
                            color: Theme.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.06)
                            Text {
                                id: cmdKeyTxt
                                anchors.centerIn: parent
                                text: "Strg+K"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(9.5 * Theme.fontScale)
                                color: Theme.textSecondary
                            }
                        }
                    }

                    MouseArea {
                        id: cmdMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: { cmdTrigger._fromMouse = true; cmdTrigger.showFocusRing = false }
                        onClicked: win.openCommandPalette()
                    }
                }

                Item { Layout.preferredHeight: 4 }

                // Navigation (oben: 3 Hauptbereiche, unten: Einstellungen)
                Item {
                    id: navContainer
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    Rectangle {
                        id: navLens
                        x: 0
                        width: parent.width
                        height: 36
                        radius: Theme.radiusNavItem
                        color: Theme.navLens
                        border.color: Theme.navLensBorder
                        border.width: 1
                        y: win.currentIndex === 4 ? (parent.height - 36) : win.currentIndex * 40
                        Behavior on y {
                            NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingSmooth }
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 4

                        Repeater {
                            model: [
                                { label: "Updates", icon: "updates" },
                                { label: "Apps", icon: "apps" },
                                { label: "Task-Manager", icon: "activity" },
                                { label: "Versionen", icon: "versions" }
                            ]
                            delegate: navItemDelegate
                        }

                        Item { Layout.fillHeight: true }

                        Loader {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            sourceComponent: navItemDelegate2
                        }
                    }
                }

                // Fußzeile (Status + Version + Shortcuts)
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
                        Layout.leftMargin: win.compactSidebar ? 17 : 6
                        Layout.rightMargin: 4
                        Layout.bottomMargin: 2
                        spacing: 8
                        Rectangle {
                            id: statusDot
                            width: 8; height: 8
                            radius: 4
                            color: win.updateCount > 0 ? Theme.warn : Theme.ok
                            Behavior on color { ColorAnimation { duration: Theme.animMs; easing.type: Theme.easingSmooth } }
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

        // --- Inhalt (4 Ansichten mit Keepalive & ruhigem Übergang) ---
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            StackLayout {
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                anchors.bottomMargin: 12
                currentIndex: win.currentIndex

                Loader {
                    id: updLoader
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    active: win.loadedUpdates
                    enabled: win.currentIndex === 0
                    opacity: win.currentIndex === 0 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingFade } }
                    sourceComponent: UpdatesView {
                        onToastRequested: (m, err) => win.showToast(m, err)
                    }
                }
                Loader {
                    id: appsLoader
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    active: win.loadedApps
                    enabled: win.currentIndex === 1
                    opacity: win.currentIndex === 1 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingFade } }
                    sourceComponent: AppsView {
                        onToastRequested: (m, err) => win.showToast(m, err)
                    }
                }
                Loader {
                    id: actLoader
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    active: win.loadedActivity
                    enabled: win.currentIndex === 2
                    opacity: win.currentIndex === 2 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingFade } }
                    sourceComponent: ActivityView {
                        onToastRequested: (m, err) => win.showToast(m, err)
                    }
                }
                Loader {
                    id: verLoader
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    active: win.loadedVersions
                    enabled: win.currentIndex === 3
                    opacity: win.currentIndex === 3 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingFade } }
                    sourceComponent: VersionsView {
                        onToastRequested: (m, err) => win.showToast(m, err)
                    }
                }
                Loader {
                    id: setLoader
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    active: win.loadedSettings
                    enabled: win.currentIndex === 4
                    opacity: win.currentIndex === 4 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.animFastMs; easing.type: Theme.easingFade } }
                    sourceComponent: SettingsView {
                        onToastRequested: (m, err) => win.showToast(m, err)
                        onShortcutsRequested: shortcutsDialog.open()
                        onPaletteRequested: win.openCommandPalette()
                    }
                }
            }
        }
    }

    // Badge-Pop-Animation bei neuen Updates
    SequentialAnimation {
        id: badgePopAnim
        PropertyAction { target: win; property: "_badgeScale"; value: 1.22 }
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
            implicitHeight: 36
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

            Rectangle {
                anchors.fill: parent
                radius: Theme.radiusNavItem
                color: navMa.containsMouse && !navItem.isCurrent ? Theme.surfaceHover : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
            }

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
                anchors.leftMargin: win.compactSidebar ? 12 : 10
                anchors.rightMargin: win.compactSidebar ? 8 : 10
                spacing: 10

                NavIcon {
                    name: modelData.icon
                    width: 17; height: 17
                    color: navItem.isCurrent ? Theme.accent
                         : (navMa.containsMouse ? Theme.textPrimary : Theme.subtext)
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
                }
                Text {
                    visible: !win.compactSidebar
                    text: modelData.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13 * Theme.fontScale)
                    font.weight: navItem.isCurrent ? Font.DemiBold : Font.Medium
                    color: navItem.isCurrent || navMa.containsMouse ? Theme.textPrimary : Theme.subtext
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
                }
                Rectangle {
                    visible: index === 0 && win.updateCount > 0 && !win.compactSidebar
                    implicitWidth: Math.max(20, badgeCountText.implicitWidth + 10)
                    implicitHeight: 18
                    radius: Theme.radiusPill
                    color: Theme.accent
                    scale: win._badgeScale
                    Text {
                        id: badgeCountText
                        anchors.centerIn: parent
                        text: win.updateCount > 99 ? "99+" : String(win.updateCount)
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(10.5 * Theme.fontScale)
                        font.weight: Font.Bold
                        color: "#FFFFFF"
                    }
                }
            }

            Rectangle {
                visible: index === 0 && win.updateCount > 0 && win.compactSidebar
                width: 8; height: 8; radius: 4
                color: Theme.accent
                border.color: Theme.sidebarBg
                border.width: 1.5
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: 6
                anchors.rightMargin: 8
                scale: win._badgeScale
            }

            MouseArea {
                id: navMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: { navItem._fromMouse = true; navItem.showFocusRing = false }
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
            readonly property bool isCurrent: win.currentIndex === 4
            property bool showFocusRing: false
            property bool _fromMouse: false
            Layout.fillWidth: true
            implicitHeight: 36
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: "Einstellungen, Steuerung+Komma"
            onActiveFocusChanged: {
                showFocusRing = activeFocus && !_fromMouse
                if (!activeFocus) _fromMouse = false
            }
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    win.currentIndex = 4
                    event.accepted = true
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
                anchors.leftMargin: win.compactSidebar ? 12 : 10
                anchors.rightMargin: win.compactSidebar ? 8 : 10
                spacing: 10

                NavIcon {
                    name: "settings"
                    width: 17; height: 17
                    color: navItem2.isCurrent ? Theme.accent
                         : (navMa2.containsMouse ? Theme.textPrimary : Theme.subtext)
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
                }
                Text {
                    visible: !win.compactSidebar
                    text: "Einstellungen"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13 * Theme.fontScale)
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
                onPressed: { navItem2._fromMouse = true; navItem2.showFocusRing = false }
                onClicked: {
                    navItem2.showFocusRing = false
                    win.currentIndex = 4
                }
            }
        }
    }

    // --- Schwebender Toast (ruhig, macOS-Stil) ---
    Rectangle {
        id: toastPill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: win.toastVisible ? 16 : -48
        opacity: win.toastVisible ? 1 : 0
        visible: opacity > 0.01
        implicitWidth: toastRow.implicitWidth + 24
        implicitHeight: toastRow.implicitHeight + 16
        radius: Theme.radiusPill
        color: Theme.glassSheetTop
        border.color: Theme.hairlineStrong
        border.width: 1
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

        RowLayout {
            id: toastRow
            anchors.centerIn: parent
            spacing: 8
            Rectangle {
                width: 18; height: 18; radius: 9
                color: Qt.alpha(win.toastError ? Theme.danger : Theme.ok, 0.18)
                Text {
                    anchors.centerIn: parent
                    text: win.toastError ? "!" : "✓"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(11 * Theme.fontScale)
                    font.weight: Font.Bold
                    color: win.toastError ? Theme.danger : Theme.ok
                }
            }
            Text {
                text: win.toastText
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12.5 * Theme.fontScale)
                font.weight: Font.Medium
                color: Theme.textPrimary
                wrapMode: Text.WordWrap
                Layout.maximumWidth: win ? Math.max(200, win.width - 180) : 420
            }
            Text {
                text: "×"
                font.pixelSize: Math.round(14 * Theme.fontScale)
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

    // --- Globale Overlays: Schnellbefehle, Tastaturkürzel, Neustart-Bestätigung ---
    CommandPalette {
        id: palette
        onActionTriggered: (id) => win.executePaletteAction(id)
    }

    ShortcutsDialog {
        id: shortcutsDialog
    }

    GlassDialog {
        id: globalRestartDialog
        title: "Jetzt neu starten?"
        ColumnLayout {
            anchors.fill: parent
            spacing: 8
            Text {
                text: "Der Computer startet jetzt neu. Alle offenen Programme werden geschlossen – speichere deine Arbeit zuerst."
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(13 * Theme.fontScale)
                color: Theme.textPrimary
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
        footer: RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            PillButton { text: "Abbrechen"; onClicked: globalRestartDialog.reject() }
            PrimaryButton {
                destructive: true
                text: "Neu starten"
                onClicked: {
                    globalRestartDialog.accept()
                    if (backend && backend.helper) backend.helper.start("reboot", [])
                }
            }
        }
    }
}
