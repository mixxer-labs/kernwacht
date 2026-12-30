import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import "../components"
import Kernwacht

// Einstellungen: Passwort & Sicherheit, Automatische Updates, Darstellung,
// Systempflege & Systemstart (Autostart, Aufräumen, Energieprofil).
ColumnLayout {
    id: root
    spacing: 12

    signal toastRequested(string msg, bool isError)
    signal shortcutsRequested()
    signal paletteRequested()

    property string themeMode: backend ? backend.settings.value("theme") || "dark" : "dark"
    property string bgInterval: backend ? backend.settings.value("background_interval") || "daily" : "daily"
    property bool autoCheck: backend ? backend.settings.value("auto_check") !== false : true
    property bool notifications: backend ? backend.settings.value("notifications") !== false : true
    property bool reduceTransparency: backend ? backend.settings.value("reduce_transparency") === true : false
    property bool reduceMotion: backend ? backend.settings.value("reduce_motion") === true : false
    property bool passwordless: backend ? backend.passwordlessEnabled : false
    property bool timerActive: backend ? backend.settings.timer_active() : false
    property string sectionFilter: "all"   // all | updates | look | care | autostart
    property var cleanItems: []
    property var topCaches: []
    property var cleanSel: ({})
    property var autostartEntries: []
    property string autostartSearch: ""
    property string refreshMode: backend ? backend.settings.value("refresh") || "standard" : "standard"
    property var powerList: []
    property string powerCurrent: ""
    property var appInfo: backend && backend.appUpdate ? backend.appUpdate.info : ({})
    property bool appAutoUpdate: backend ? backend.settings.value("app_updates_enabled") !== false : true
    property bool appAutoInstall: backend ? backend.settings.value("app_auto_install") !== false : true
    property bool autoSnapshot: backend ? backend.settings.value("auto_snapshot_before_update") !== false : true
    property string textSize: backend ? backend.settings.value("text_size") || "standard" : "standard"

    readonly property var filteredAutostart: {
        var list = root.toArr(root.autostartEntries)
        var q = root.autostartSearch.trim().toLowerCase()
        if (!q.length) return list
        return list.filter(function (e) {
            return String(e.name || "").toLowerCase().indexOf(q) >= 0
                || String(e.exec || "").toLowerCase().indexOf(q) >= 0
        })
    }

    function toArr(x) {
        if (!x) return []
        if (Array.isArray(x)) return x
        var out = []
        for (var i = 0; i < x.length; i++) out.push(x[i])
        return out
    }

    function refreshAll() {
        autostartEntries = root.toArr(backend.autostartList())
        powerCurrent = backend.powerCurrent()
        passwordless = backend.passwordlessEnabled
    }

    function fmtBytes(b) {
        if (b === null || b === undefined || !b) return "–"
        var n = b, units = ["B", "KB", "MB", "GB", "TB"]
        var i = 0
        while (n >= 1024 && i < units.length - 1) { n /= 1024; i++ }
        return (i === 0 ? n.toFixed(0) : n.toFixed(1).replace(".", ",")) + " " + units[i]
    }

    readonly property int cleanTotal: {
        var t = 0
        root.cleanItems.forEach(function (x) { if (root.cleanSel[x.id] && x.size) t += x.size })
        return t
    }

    function cleanNow() {
        var steps = []
        root.cleanItems.forEach(function (x) {
            if (!root.cleanSel[x.id]) return
            if (x.id === "dnf-cache") steps.push(["dnf_clean", null])
            else if (x.id === "autoremove") steps.push(["autoremove", null])
            else if (x.id === "flatpak-unused") steps.push(["flatpak_unused", null])
            else if (x.id === "journal") steps.push(["journal", null])
            else if (x.id === "trash") steps.push(["trash", null])
        })
        if (steps.length) {
            root.toastRequested("Aufräumen läuft …", false)
            backend.installer.start_job(steps, null, "clean")
        } else {
            root.toastRequested("Bitte wähle zuerst aus, was aufgeräumt werden soll.", true)
        }
    }

    function profLabel(p) {
        return { "power-saver": "Energiesparen", "balanced": "Ausbalanciert",
                 "performance": "Leistung" }[p] || p
    }

    Component.onCompleted: {
        refreshAll()
        backend.cleaner.sizes_async()
    }

    Connections {
        target: backend ? backend.settings : null
        function onTimerStateChanged() { root.timerActive = backend.settings.timer_active() }
        function onChanged() {
            root.reduceTransparency = backend.settings.value("reduce_transparency") === true
            root.reduceMotion = backend.settings.value("reduce_motion") === true
            root.autoCheck = backend.settings.value("auto_check") !== false
            root.notifications = backend.settings.value("notifications") !== false
            root.bgInterval = backend.settings.value("background_interval") || "daily"
            root.themeMode = backend.settings.value("theme") || "dark"
            root.refreshMode = backend.settings.value("refresh") || "standard"
            root.appAutoUpdate = backend.settings.value("app_updates_enabled") !== false
            root.appAutoInstall = backend.settings.value("app_auto_install") !== false
            root.autoSnapshot = backend.settings.value("auto_snapshot_before_update") !== false
            root.textSize = backend.settings.value("text_size") || "standard"
            if (backend.appUpdate) root.appInfo = backend.appUpdate.info
        }
    }

    Connections {
        target: backend ? backend : null
        function onPasswordlessStateChanged() { root.passwordless = backend.passwordlessEnabled }
        function onPasswordlessFinished(ok) {
            root.passwordless = backend.passwordlessEnabled
            root.toastRequested(ok
                ? (root.passwordless ? "Updates ohne Passwortabfrage aktiviert"
                                     : "Updates ohne Passwortabfrage deaktiviert")
                : "Die Einstellung konnte nicht geändert werden. Die Passwort-Abfrage wurde abgebrochen.",
                !ok)
        }
        function onMaintenanceDone(_kind, ok, msg) {
            root.toastRequested(msg, !ok)
        }
    }

    Connections {
        target: backend ? backend.cleaner : null
        function onSizesDone(res) {
            root.cleanItems = root.toArr(res.items)
            root.topCaches = root.toArr(res.top_caches)
            var s = {}
            root.cleanItems.forEach(function (x) { s[x.id] = x.selected_default })
            root.cleanSel = s
        }
    }

    Connections {
        target: backend ? backend.installer : null
        function onAllDone(res) {
            if (res && res.kind === "clean") {
                var hasFail = res.failed && res.failed.length > 0
                root.toastRequested(hasFail ? "Aufräumen mit Teilfehlern beendet" : "Aufräumen abgeschlossen", hasFail)
                backend.cleaner.sizes_async()
            }
            if (res && res.kind === "app_install") {
                backend.apps.scan_async()
                backend.refreshIcons()
            }
        }
    }

    Connections {
        target: backend ? backend.autostart : null
        function onChanged() { root.autostartEntries = root.toArr(backend.autostartList()) }
    }

    Connections {
        target: backend ? backend.power : null
        function onProfileChanged(p) { root.powerCurrent = p }
    }

    // ------------------------------------------------------------ Kopf (einheitlich + schlanke Kategorien)
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: 16
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            ColumnLayout {
                spacing: 1
                Text {
                    text: "Einstellungen"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(22 * Theme.fontScale)
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }
                Text {
                    text: "Kernwacht · " + (backend && backend.distroShortName ? backend.distroShortName : "Linux")
                        + " · v" + (backend ? backend.version() : "")
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(12 * Theme.fontScale)
                    color: Theme.textSecondary
                }
            }
            Item { Layout.fillWidth: true }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 6
            PillButton { text: "Alle"; selected: root.sectionFilter === "all"; onClicked: root.sectionFilter = "all" }
            PillButton { text: "Updates & Sicherheit"; selected: root.sectionFilter === "updates"; onClicked: root.sectionFilter = "updates" }
            PillButton { text: "Darstellung"; selected: root.sectionFilter === "look"; onClicked: root.sectionFilter = "look" }
            PillButton { text: "Systempflege"; selected: root.sectionFilter === "care"; onClicked: root.sectionFilter = "care" }
            PillButton { text: "Autostart & Info"; selected: root.sectionFilter === "autostart"; onClicked: root.sectionFilter = "autostart" }
        }
    }

    Controls.ScrollView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        Controls.ScrollBar.vertical.policy: Controls.ScrollBar.AsNeeded

        ColumnLayout {
            width: parent.width
            spacing: 12

            // ------------------------------------------------------------ App-Aktualisierung (Kernwacht selbst)
            Card {
                glass: true
                visible: root.sectionFilter === "all" || root.sectionFilter === "updates"
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "App-Aktualisierung"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(16 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }
                    Text {
                        text: {
                            var st = root.appInfo ? root.appInfo.state : "idle"
                            if (st === "available") return "Kernwacht " + root.appInfo.latest + " ist verfügbar – du nutzt aktuell Version " + root.appInfo.current + "."
                            if (st === "up_to_date") return "Kernwacht " + root.appInfo.current + " ist aktuell. Keine neue Version verfügbar."
                            if (st === "checking") return "Die Suche nach einer neuen Kernwacht-Version läuft …"
                            if (st === "installing") return "Kernwacht wird aktualisiert – die App startet danach neu …"
                            if (st === "error") return "Die Suche war nicht erfolgreich. Bitte versuche es später erneut."
                            return "Kernwacht hält sich selbst aktuell – geprüft, mit Prüfsumme verifiziert und erst nach deinem Klick installiert."
                        }
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: !!(root.appInfo && root.appInfo.message)
                        text: (root.appInfo && root.appInfo.message) ? String(root.appInfo.message) : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(11 * Theme.fontScale)
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: !!(root.appInfo && root.appInfo.mode && root.appInfo.mode !== "user")
                        text: "Diese Installation läuft als Entwicklungs-/Repo-Version und aktualisiert sich nicht selbst. Aktualisiere sie mit \u201egit pull\u201c und \u201e./install.sh\u201c – oder öffne die Release-Seite."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(11 * Theme.fontScale)
                        color: Theme.warn
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        PillButton {
                            text: "Nach neuer Version suchen"
                            enabled: !(root.appInfo && (root.appInfo.checking || root.appInfo.installing))
                            onClicked: backend.appUpdate.check_async(true)
                        }
                        PrimaryButton {
                            visible: !!(root.appInfo && root.appInfo.state === "available" && root.appInfo.can_update)
                            text: "Kernwacht " + root.appInfo.latest + " installieren & neu starten"
                            busy: !!(root.appInfo && root.appInfo.installing)
                            enabled: !(backend && backend.operationBusy) || !!(root.appInfo && root.appInfo.installing)
                            onClicked: backend.appUpdate.install_async()
                        }
                        PillButton {
                            visible: !!(root.appInfo && root.appInfo.mode && root.appInfo.mode !== "user")
                            text: "Release-Seite öffnen"
                            onClicked: backend.appUpdate.open_release_page()
                        }
                        Item { Layout.fillWidth: true }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Automatisch nach neuer Kernwacht-Version suchen"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(13 * Theme.fontScale)
                                color: Theme.textPrimary
                                wrapMode: Text.WordWrap
                            }
                            Text {
                                text: "Beim Start wird nur geprüft, ob es eine neue Version gibt. Installiert wird ausschließlich nach deinem Klick – mit geprüfter Prüfsumme."
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * Theme.fontScale)
                                color: Theme.textSecondary
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }
                        AppleSwitch {
                            accessibleName: "Automatisch nach neuer Kernwacht-Version suchen"
                            checked: root.appAutoUpdate
                            onToggled: (on) => {
                                root.appAutoUpdate = on
                                backend.settings.set("app_updates_enabled", on)
                                if (on && backend.appUpdate) backend.appUpdate.check_async(false)
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Neue Kernwacht-Versionen automatisch installieren"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(13 * Theme.fontScale)
                                font.weight: Font.Medium
                                color: Theme.textPrimary
                                wrapMode: Text.WordWrap
                            }
                            Text {
                                text: "Prüft GitHub-Releases im Hintergrund, verifiziert SHA-256 doppelt, legt ein Backup an und installiert neue stabile Versionen automatisch."
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * Theme.fontScale)
                                color: Theme.textSecondary
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }
                        AppleSwitch {
                            accessibleName: "Neue Kernwacht-Versionen automatisch installieren"
                            checked: root.appAutoInstall
                            onToggled: (on) => {
                                root.appAutoInstall = on
                                backend.settings.set("app_auto_install", on)
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Vor Updates automatisch System-Snapshot erstellen"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(13 * Theme.fontScale)
                                color: Theme.textPrimary
                                wrapMode: Text.WordWrap
                            }
                            Text {
                                text: "Ermöglicht den genauen Versionsvergleich unter „Versionen → Snapshots“."
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * Theme.fontScale)
                                color: Theme.textSecondary
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }
                        AppleSwitch {
                            accessibleName: "Vor Updates automatisch Snapshot erstellen"
                            checked: root.autoSnapshot
                            onToggled: (on) => {
                                root.autoSnapshot = on
                                backend.settings.set("auto_snapshot_before_update", on)
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Passwort & Sicherheit
            Card {
                glass: true
                visible: root.sectionFilter === "all" || root.sectionFilter === "updates"
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "Passwort & Sicherheit"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(16 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }
                    Text {
                        text: "Normalerweise fragt Kernwacht beim Installieren einmal um dein Passwort und merkt sich die Freigabe für die Dauer dieses Vorgangs. Dein Passwort wird niemals gespeichert."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: "Updates ohne Passwortabfrage installieren"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(13 * Theme.fontScale)
                                font.weight: Font.Medium
                                color: Theme.textPrimary
                                wrapMode: Text.WordWrap
                            }
                            Text {
                                text: "Installiert System- und App-Updates per Klick ohne erneute Passwortabfrage. Dein Passwort wird niemals gespeichert – die Freigabe erfolgt sicher über das Rechtesystem deines Linux-Systems (Polkit)."
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * Theme.fontScale)
                                color: Theme.textSecondary
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                            Text {
                                text: root.passwordless ? "Aktiv ✓ Nur für Updates – alles andere fragt weiter nach dem Passwort."
                                    : "Aus – jede Installation fragt einmal um dein Passwort."
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * Theme.fontScale)
                                font.weight: Font.Medium
                                color: root.passwordless ? Theme.ok : Theme.textSecondary
                            }
                        }
                        AppleSwitch {
                            checked: root.passwordless
                            enabled: !(backend && backend.operationBusy)
                            onToggled: (on) => {
                                if (!backend.setPasswordlessUpdates(on))
                                    root.toastRequested("Die Einstellung konnte gerade nicht geändert werden – ein anderer Vorgang läuft.", true)
                                root.passwordless = backend.passwordlessEnabled
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Automatische Updates
            Card {
                visible: root.sectionFilter === "all" || root.sectionFilter === "updates"
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: "Automatische Updates"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(16 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Beim Start automatisch nach Updates suchen"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(13 * Theme.fontScale)
                                color: Theme.textPrimary
                            }
                            Text {
                                text: "Kernwacht prüft direkt nach dem Öffnen, ob Updates bereitliegen."
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * Theme.fontScale)
                                color: Theme.textSecondary
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }
                        AppleSwitch {
                            checked: root.autoCheck
                            onToggled: (on) => {
                                root.autoCheck = on
                                backend.settings.set("auto_check", on)
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            text: "Im Hintergrund prüfen:"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(13 * Theme.fontScale)
                            color: Theme.textPrimary
                        }
                        Item { Layout.fillWidth: true }
                        SegmentedControl {
                            model: ["Täglich", "Wöchentlich", "Manuell"]
                            currentIndex: root.bgInterval === "weekly" ? 1 : (root.bgInterval === "manual" ? 2 : 0)
                            onSelected: (i) => {
                                var keys = ["daily", "weekly", "manual"]
                                root.bgInterval = keys[i]
                                backend.settings.set("background_interval", keys[i])
                                backend.settings.set("interval", keys[i] === "daily" ? "24h" : keys[i])
                            }
                        }
                    }
                    Text {
                        text: "Im Hintergrund läuft nur eine kurze, sofort beendete Prüfung. Installiert wird nie ohne deinen Klick."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(11 * Theme.fontScale)
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Benachrichtigungen"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(13 * Theme.fontScale)
                                color: Theme.textPrimary
                            }
                            Text {
                                text: "Eine kurze Meldung, wenn neue Updates bereitliegen."
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * Theme.fontScale)
                                color: Theme.textSecondary
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }
                        AppleSwitch {
                            checked: root.notifications
                            onToggled: (on) => {
                                root.notifications = on
                                backend.settings.set("notifications", on)
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Darstellung & Bewegung
            Card {
                visible: root.sectionFilter === "all" || root.sectionFilter === "look"
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: "Darstellung & Bewegung"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(16 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            text: "Design:"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(13 * Theme.fontScale)
                            color: Theme.textPrimary
                        }
                        Item { Layout.fillWidth: true }
                        SegmentedControl {
                            model: ["Dunkel", "Hell", "Automatisch"]
                            currentIndex: root.themeMode === "light" ? 1 : (root.themeMode === "system" ? 2 : 0)
                            onSelected: (i) => {
                                var keys = ["dark", "light", "system"]
                                root.themeMode = keys[i]
                                backend.settings.set("theme", keys[i])
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            text: "Textgröße:"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(13 * Theme.fontScale)
                            color: Theme.textPrimary
                        }
                        Item { Layout.fillWidth: true }
                        SegmentedControl {
                            model: ["Standard", "Groß", "Extra groß"]
                            currentIndex: root.textSize === "extra" ? 2 : (root.textSize === "large" ? 1 : 0)
                            onSelected: (i) => {
                                var keys = ["standard", "large", "extra"]
                                root.textSize = keys[i]
                                backend.settings.set("text_size", keys[i])
                                Theme.fontScale = i === 2 ? 1.25 : (i === 1 ? 1.12 : 1.0)
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Task-Manager Aktualisierung"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(13 * Theme.fontScale)
                                color: Theme.textPrimary
                            }
                            Text {
                                text: "Energiesparend schont den Akku auf Notebooks."
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * Theme.fontScale)
                                color: Theme.textSecondary
                            }
                        }
                        SegmentedControl {
                            model: ["Standard (1,5 s)", "Sparsam (2,5 s)"]
                            currentIndex: root.refreshMode === "eco" ? 1 : 0
                            onSelected: (i) => {
                                var k = i === 1 ? "eco" : "standard"
                                root.refreshMode = k
                                backend.settings.set("refresh", k)
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Reduzierte Bewegung"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(13 * Theme.fontScale)
                                color: Theme.textPrimary
                            }
                            Text {
                                text: "Ersetzt federnde Animationen durch ruhige, kurze Übergänge."
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * Theme.fontScale)
                                color: Theme.textSecondary
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }
                        AppleSwitch {
                            checked: root.reduceMotion
                            onToggled: (on) => {
                                root.reduceMotion = on
                                backend.settings.set("reduce_motion", on)
                                Theme.reduceMotion = on
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Weniger Transparenz"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(13 * Theme.fontScale)
                                color: Theme.textPrimary
                            }
                            Text {
                                text: "Macht alle Glas-Flächen deckend – ruhigeres Bild, weniger Ablenkung."
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * Theme.fontScale)
                                color: Theme.textSecondary
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }
                        AppleSwitch {
                            checked: root.reduceTransparency
                            onToggled: (on) => {
                                root.reduceTransparency = on
                                backend.settings.set("reduce_transparency", on)
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Systempflege: Aufräumen
            Card {
                visible: root.sectionFilter === "all" || root.sectionFilter === "care"
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: "Speicher aufräumen"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(16 * Theme.fontScale)
                                font.weight: Font.DemiBold
                                color: Theme.textPrimary
                            }
                            Text {
                                text: root.cleanTotal > 0
                                    ? "Sicher freigebbar: " + root.fmtBytes(root.cleanTotal) + " – deine persönlichen Dateien bleiben immer geschützt."
                                    : "Entfernt sicher Zwischenspeicher und ungenutzte Reste. Persönliche Dateien bleiben immer geschützt."
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                color: Theme.textSecondary
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }
                        PillButton {
                            text: "Neu messen"
                            onClicked: if (backend) backend.cleaner.sizes_async()
                        }
                        PrimaryButton {
                            text: "Jetzt aufräumen"
                            enabled: !(backend && backend.operationBusy) && root.cleanItems.length > 0
                            busy: !!(backend && backend.installer.busy)
                            onClicked: root.cleanNow()
                        }
                    }

                    RowLayout {
                        visible: root.cleanItems.length === 0
                        spacing: 8
                        Controls.BusyIndicator {
                            width: 16; height: 16
                            running: root.cleanItems.length === 0
                        }
                        Text {
                            text: "Speichergrößen werden ermittelt …"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            color: Theme.textSecondary
                        }
                    }

                    RowLayout {
                        visible: root.cleanItems.length > 0
                        Layout.fillWidth: true
                        spacing: 8
                        PillButton {
                            text: "Alle auswählen"
                            onClicked: {
                                var o = {}
                                root.cleanItems.forEach(function (x) { o[x.id] = true })
                                root.cleanSel = o
                            }
                        }
                        PillButton {
                            text: "Keine auswählen"
                            onClicked: root.cleanSel = ({})
                        }
                        Item { Layout.fillWidth: true }
                    }

                    Repeater {
                        model: root.cleanItems
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 10
                            AppleCheckBox {
                                checked: !!root.cleanSel[modelData.id]
                                onToggled: (on) => {
                                    var o = Object.assign({}, root.cleanSel)
                                    o[modelData.id] = on
                                    root.cleanSel = o
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(13 * Theme.fontScale)
                                    color: Theme.textPrimary
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.desc
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(11 * Theme.fontScale)
                                    color: Theme.textSecondary
                                    wrapMode: Text.WordWrap
                                }
                            }
                            Text {
                                text: root.fmtBytes(modelData.size)
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                font.weight: Font.Medium
                                color: Theme.textSecondary
                                horizontalAlignment: Text.AlignRight
                            }
                        }
                    }

                    // Größte Benutzer-Caches (nur Einsicht + 1-Klick Öffnen)
                    ColumnLayout {
                        visible: root.topCaches.length > 0
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        spacing: 6
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 1
                            color: Theme.hairline
                        }
                        Text {
                            text: "Größte Benutzer-Zwischenspeicher (~/.cache)"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(13 * Theme.fontScale)
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                        }
                        Repeater {
                            model: root.topCaches.slice(0, 5)
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 8
                                Text {
                                    text: modelData.name || ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(12 * Theme.fontScale)
                                    color: Theme.textPrimary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: root.fmtBytes(modelData.size)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(12 * Theme.fontScale)
                                    color: Theme.textSecondary
                                }
                                PillButton {
                                    text: "Öffnen"
                                    onClicked: if (backend) backend.openPath(modelData.path)
                                }
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Wartungswerkzeuge
            Card {
                visible: root.sectionFilter === "all" || root.sectionFilter === "care"
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: "Wartung & Reparatur"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(16 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }
                    Text {
                        text: "Sichere 1-Klick-Werkzeuge ohne Administratorpasswort."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 8
                        PillButton {
                            text: "Flatpak reparieren (Benutzer)"
                            onClicked: if (backend) {
                                root.toastRequested("Flatpak-Reparatur läuft …", false)
                                backend.repairFlatpakUserAsync()
                            }
                        }
                        PillButton {
                            text: "Icon-Cache neu aufbauen"
                            onClicked: if (backend) backend.rebuildIconCacheAsync()
                        }
                        PillButton {
                            text: "Versionen-Zentrum öffnen"
                            onClicked: if (backend) backend.requestView(3)
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Energieprofil (nur wenn verfügbar)
            Card {
                visible: (root.sectionFilter === "all" || root.sectionFilter === "care") && !!(backend && backend.powerAvailable()) && root.toArr(backend ? backend.powerChoices() : []).length > 0
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: "Energieprofil"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(16 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }
                    Text {
                        text: "Passt Rechenleistung und Stromverbrauch an – vom ruhigen Sparmodus bis zur vollen Leistung."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Repeater {
                            model: backend ? root.toArr(backend.powerChoices()) : []
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool isSel: root.powerCurrent === modelData
                                Layout.fillWidth: true
                                implicitHeight: 66
                                radius: Theme.radiusSmall + 2
                                color: isSel ? Qt.alpha(Theme.accent, 0.14)
                                     : profMa.containsMouse ? Theme.surfaceHover : Theme.surfaceGrouped
                                border.color: isSel ? Theme.accent : Theme.hairlineEffective
                                border.width: 1
                                focus: true
                                activeFocusOnTab: true
                                Accessible.role: Accessible.Button
                                Accessible.name: "Energieprofil " + root.profLabel(modelData)
                                Keys.onPressed: (event) => {
                                    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                        if (backend.powerSet(modelData)) {
                                            root.powerCurrent = modelData
                                            root.toastRequested("Energieprofil: " + root.profLabel(modelData), false)
                                        } else {
                                            root.toastRequested("Energieprofil konnte nicht geändert werden", true)
                                        }
                                        event.accepted = true
                                    }
                                }
                                scale: profMa.pressed ? 0.98 : 1.0
                                Behavior on scale {
                                    SpringAnimation {
                                        spring: Theme.springPress
                                        damping: Theme.springPressDamping
                                        epsilon: Theme.springEpsilon
                                    }
                                }
                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 2
                                    Text {
                                        text: root.profLabel(modelData)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.round(13 * Theme.fontScale)
                                        font.weight: isSel ? Font.DemiBold : Font.Medium
                                        color: isSel ? Theme.accent : Theme.textPrimary
                                    }
                                    Text {
                                        text: modelData === "power-saver" ? "Ruhiger, sparsamer Betrieb"
                                            : modelData === "balanced" ? "Optimal für den Alltag"
                                            : "Maximale Leistung"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.round(11 * Theme.fontScale)
                                        color: Theme.textSecondary
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }
                                MouseArea {
                                    id: profMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        parent.forceActiveFocus()
                                        if (backend.powerSet(modelData)) {
                                            root.powerCurrent = modelData
                                            root.toastRequested("Energieprofil: " + root.profLabel(modelData), false)
                                        } else {
                                            root.toastRequested("Energieprofil konnte nicht geändert werden", true)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Autostart
            Card {
                visible: root.sectionFilter === "all" || root.sectionFilter === "autostart"
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            text: "Apps beim Systemstart"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(16 * Theme.fontScale)
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                        }
                        Item { Layout.fillWidth: true }
                        PillButton {
                            text: "Ordner öffnen"
                            onClicked: if (backend) backend.openPath(backend.autostartDir())
                        }
                    }
                    Text {
                        text: "Weniger Autostart-Apps = schnellerer Start in den Tag. Du kannst jede App jederzeit wieder einschalten."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }

                    AppleSearchField {
                        visible: root.autostartEntries.length > 5 || root.autostartSearch.length > 0
                        Layout.fillWidth: true
                        Layout.maximumWidth: 300
                        label: "Autostart-Programme filtern"
                        placeholderText: "Autostart durchsuchen …"
                        onTextEdited: (t) => root.autostartSearch = t
                    }

                    Repeater {
                        model: root.filteredAutostart
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 10

                            AppIcon {
                                iconName: modelData.icon || "application-x-executable"
                                label: modelData.name
                                iconSize: 32
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(13 * Theme.fontScale)
                                    color: Theme.textPrimary
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: modelData.is_user ? "Benutzer" : "System"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(10.5 * Theme.fontScale)
                                    color: Theme.textTertiary
                                }
                            }
                            AppleSwitch {
                                accessibleName: modelData.name + " beim Systemstart"
                                checked: modelData.enabled && !modelData.hidden
                                onToggled: (on) => {
                                    var ok = backend.autostartSet(modelData.source_file, on)
                                    root.toastRequested(
                                        ok ? modelData.name + (on ? " startet jetzt beim Anmelden mit" : " startet nicht mehr automatisch")
                                           : "Autostart-Änderung fehlgeschlagen",
                                        !ok)
                                    if (ok) root.autostartEntries = root.toArr(backend.autostartList())
                                }
                            }
                        }
                    }

                    Text {
                        visible: root.filteredAutostart.length === 0
                        text: root.autostartEntries.length === 0 ? "Keine Autostart-Apps gefunden." : "Kein passender Autostart-Eintrag gefunden."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                }
            }

            // ------------------------------------------------------------ Info
            Card {
                visible: root.sectionFilter === "all" || root.sectionFilter === "autostart"
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: "Info & Diagnose"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(16 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }
                    Text {
                        text: "Kernwacht · Version " + (backend ? backend.version() : "")
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                    Text {
                        text: "Hintergrund-Prüfung: " + (root.bgInterval === "manual" ? "manuell" : (root.timerActive ? "aktiv" : "wird beim nächsten Start eingerichtet"))
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                    Text {
                        visible: !!(backend && backend.helperDrift)
                        text: "Hinweis: Die installierte System-Hilfe weicht von der App-Version ab. Für saubere Updates bitte die System-Hilfe einmalig per sudo aktualisieren."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.warn
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Text {
                        text: !(backend && backend.polkitInstalled)
                            ? "System-Richtlinie (Polkit) nicht installiert: Updates laufen mit Passwortabfrage. Für passwortfreie Updates den sudo-Befehl einmalig im Terminal ausführen."
                            : (backend.helper.helperAvailable()
                                ? "System-Änderungen: bereit – du wirst nur bei Bedarf um dein Passwort gebeten."
                                : "System-Änderungen: Helfer-Datei nicht gefunden – Updates installieren ist dann nicht möglich.")
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: backend && backend.polkitInstalled && backend.helper.helperAvailable() ? Theme.textSecondary : Theme.warn
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "Tastatur: Strg+K Schnellbefehle · Strg+1…4 Bereiche · Strg+, Einstellungen · Strg+/ Übersicht."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        spacing: 8
                        PillButton {
                            text: "Schnellbefehle (Strg+K)"
                            onClicked: root.paletteRequested()
                        }
                        PillButton {
                            text: "Tastaturkürzel"
                            onClicked: root.shortcutsRequested()
                        }
                        PillButton {
                            visible: !(backend && backend.polkitInstalled) || !!(backend && backend.helperDrift)
                            text: "Polkit-Befehl kopieren"
                            onClicked: {
                                if (backend && backend.copyText(backend.polkitInstallCommand()))
                                    root.toastRequested("sudo-Befehl in die Zwischenablage kopiert", false)
                            }
                        }
                        PillButton {
                            text: "Diagnose kopieren"
                            onClicked: {
                                if (backend.copyDiagnostics())
                                    root.toastRequested("Diagnose in die Zwischenablage kopiert", false)
                                else
                                    root.toastRequested("Diagnose konnte nicht kopiert werden", true)
                            }
                        }
                        PillButton {
                            text: "Standardwerte"
                            onClicked: {
                                if (backend && backend.settings) {
                                    backend.settings.reset_defaults()
                                    root.toastRequested("Einstellungen auf Standard zurückgesetzt", false)
                                }
                            }
                        }
                    }
                }
            }

            Item { Layout.preferredHeight: 8 }
        }
    }
}
