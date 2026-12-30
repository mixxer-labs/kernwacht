import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import "../components"
import Kernwacht

// Versionen-Zentrum:
//   0 Kernwacht-Releases (Auto-Update, Changelog, Backup-Rollback)
//   1 Pausiert & Übersprungen (mit Grund, Quelle, Datum, Export/Import, Bulk)
//   2 Snapshots & Vergleich (Zustand sichern, zwei Snapshots diffen)
//   3 Verlauf (alle System- & Kernwacht-Aktionen durchsuch- & kopierbar)
ColumnLayout {
    id: root
    spacing: 12

    signal toastRequested(string msg, bool isError)

    property string tab: "releases"     // releases | pins | snapshots | history
    property var appInfo: backend && backend.appUpdate ? backend.appUpdate.info : ({})
    property var releases: backend && backend.appUpdate ? root.toArr(backend.appUpdate.releases) : []
    property bool appAutoInstall: backend ? backend.settings.value("app_auto_install") !== false : true
    property var pinsList: backend ? root.toArr(backend.pinnedEntries()) : []
    property string pinSearch: ""
    property var snapshotsList: backend && backend.snapshots ? root.toArr(backend.snapshots.listAll()) : []
    property string snapLabelInput: ""
    property string compareA: ""
    property string compareB: ""
    property var diffResult: null
    property var historyEntries: []
    property string historyFilter: "all"
    property string historySearch: ""
    property string importText: ""
    property string expandedNotesVer: ""

    readonly property var filteredPins: {
        var list = root.toArr(root.pinsList)
        var q = root.pinSearch.trim().toLowerCase()
        if (!q.length) return list
        return list.filter(function (p) {
            return String(p.label || "").toLowerCase().indexOf(q) >= 0
                || String(p.key || "").toLowerCase().indexOf(q) >= 0
                || String(p.note || "").toLowerCase().indexOf(q) >= 0
                || String(p.source || "").toLowerCase().indexOf(q) >= 0
        })
    }

    readonly property var filteredHistory: {
        var list = root.toArr(root.historyEntries)
        var q = root.historySearch.trim().toLowerCase()
        return list.filter(function (e) {
            if (root.historyFilter === "kernwacht" && e.source_type !== "kernwacht") return false
            if (root.historyFilter === "system" && e.source_type !== "system") return false
            if (q.length > 0) {
                var hay = String(e.title || "") + " " + String(e.detail || "") + " " + String(e.kind || "")
                if (hay.toLowerCase().indexOf(q) < 0) return false
            }
            return true
        })
    }

    function toArr(x) {
        if (!x) return []
        if (Array.isArray(x)) return x
        var out = []
        for (var i = 0; i < x.length; i++) out.push(x[i])
        return out
    }

    function fmtBytes(b) {
        var n = Number(b || 0)
        if (!n) return ""
        if (n >= 1024 * 1024) return (n / 1024 / 1024).toFixed(1).replace(".", ",") + " MB"
        if (n >= 1024) return (n / 1024).toFixed(0) + " KB"
        return n + " B"
    }

    function fmtDate(ts) {
        if (!ts) return ""
        var d = new Date(Number(ts) * 1000)
        var dd = ("0" + d.getDate()).slice(-2)
        var mm = ("0" + (d.getMonth() + 1)).slice(-2)
        return dd + "." + mm + "." + d.getFullYear()
    }

    function refreshAll() {
        if (!backend) return
        root.pinsList = root.toArr(backend.pinnedEntries())
        if (backend.snapshots) root.snapshotsList = root.toArr(backend.snapshots.listAll())
        if (backend.appUpdate) {
            root.appInfo = backend.appUpdate.info
            root.releases = root.toArr(backend.appUpdate.releases)
        }
        if (root.tab === "history") backend.historyTimelineAsync()
    }

    function loadReleasesIfNeeded() {
        if (backend && backend.appUpdate && root.releases.length === 0)
            backend.appUpdate.fetch_releases_async()
    }

    Component.onCompleted: {
        refreshAll()
        loadReleasesIfNeeded()
    }

    onTabChanged: {
        if (tab === "history" && root.historyEntries.length === 0 && backend)
            backend.historyTimelineAsync()
        else if (tab === "releases")
            loadReleasesIfNeeded()
        else if (tab === "snapshots" && backend && backend.snapshots)
            root.snapshotsList = root.toArr(backend.snapshots.listAll())
        else if (tab === "pins" && backend)
            root.pinsList = root.toArr(backend.pinnedEntries())
    }

    Connections {
        target: backend && backend.appUpdate ? backend.appUpdate : null
        function onInfoChanged() { root.appInfo = backend.appUpdate.info }
        function onReleasesChanged() { root.releases = root.toArr(backend.appUpdate.releases) }
    }

    Connections {
        target: backend ? backend : null
        function onPinsChanged() { root.pinsList = root.toArr(backend.pinnedEntries()) }
    }

    Connections {
        target: backend ? backend.settings : null
        function onChanged() {
            root.appAutoInstall = backend.settings.value("app_auto_install") !== false
        }
    }

    Connections {
        target: backend && backend.snapshots ? backend.snapshots : null
        function onSnapshotsChanged() {
            root.snapshotsList = root.toArr(backend.snapshots.listAll())
        }
        function onSnapshotCreated(meta) {
            if (meta && meta.error) root.toastRequested(String(meta.error), true)
            else root.toastRequested("Snapshot erstellt: " + (meta && meta.label ? meta.label : ""), false)
        }
        function onDiffReady(res) {
            if (res && res.error) {
                root.toastRequested(String(res.error), true)
                return
            }
            root.diffResult = res
        }
    }

    Connections {
        target: backend ? backend.history : null
        function onTimelineDone(entries) { root.historyEntries = root.toArr(entries) }
    }

    // ------------------------------------------------------------ Kopf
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
                    text: "Versionen"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(22 * Theme.fontScale)
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                }
                Text {
                    text: "Releases, Auto-Update, Pin-Regeln, System-Snapshots & Verlauf"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(12 * Theme.fontScale)
                    color: Theme.textSecondary
                }
            }
            Item { Layout.fillWidth: true }
            SegmentedControl {
                model: ["Releases", "Pausiert", "Snapshots", "Verlauf"]
                currentIndex: root.tab === "pins" ? 1 : (root.tab === "snapshots" ? 2 : (root.tab === "history" ? 3 : 0))
                onSelected: (i) => root.tab = ["releases", "pins", "snapshots", "history"][i]
            }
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

            // ============================================================ TAB 1: RELEASES & AUTO-UPDATE
            ColumnLayout {
                visible: root.tab === "releases"
                Layout.fillWidth: true
                spacing: 12

                Card {
                    glass: true
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            Rectangle {
                                width: 44; height: 44; radius: 11
                                color: Theme.accent
                                NavIcon {
                                    anchors.centerIn: parent
                                    name: "activity"
                                    width: 22; height: 22
                                    color: "#FFFFFF"
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    text: "Kernwacht " + (backend ? backend.version() : "")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(17 * Theme.fontScale)
                                    font.weight: Font.DemiBold
                                    color: Theme.textPrimary
                                }
                                Text {
                                    text: {
                                        var st = root.appInfo ? root.appInfo.state : "idle"
                                        if (st === "installed_pending_restart")
                                            return "Update " + (root.appInfo.latest || "") + " wurde automatisch installiert – Neustart übernimmt es."
                                        if (st === "available")
                                            return "Neue Version " + (root.appInfo.latest || "") + " ist auf GitHub verfügbar."
                                        if (st === "up_to_date")
                                            return "Du nutzt die neueste stabile Version."
                                        if (st === "checking") return "Prüfe GitHub-Releases …"
                                        if (st === "installing") return String(root.appInfo.message || "Aktualisiere …")
                                        if (st === "error") return String(root.appInfo.message || "Prüfung fehlgeschlagen.")
                                        return "Quelle: github.com/" + (root.appInfo && root.appInfo.repo ? root.appInfo.repo : "mixxer-labs/kernwacht")
                                    }
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(12 * Theme.fontScale)
                                    color: (root.appInfo && (root.appInfo.state === "available" || root.appInfo.state === "installed_pending_restart"))
                                        ? Theme.ok : Theme.textSecondary
                                    wrapMode: Text.WordWrap
                                    Layout.fillWidth: true
                                }
                            }
                            PrimaryButton {
                                visible: !!(root.appInfo && root.appInfo.state === "installed_pending_restart")
                                text: "Jetzt neu starten"
                                onClicked: if (backend && backend.appUpdate) backend.appUpdate.restart_now()
                            }
                            PrimaryButton {
                                visible: !!(root.appInfo && root.appInfo.state === "available" && root.appInfo.can_update)
                                text: "Jetzt installieren"
                                busy: !!(root.appInfo && root.appInfo.installing)
                                onClicked: if (backend && backend.appUpdate) backend.appUpdate.install_async(false)
                            }
                        }

                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.hairline }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: "Automatisch aktualisieren (GitHub-Releases)"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(13 * Theme.fontScale)
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                }
                                Text {
                                    text: "Lädt und installiert neue stabile Kernwacht-Releases automatisch mit doppelter SHA-256-Prüfung, Backup und Rollback."
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(11.5 * Theme.fontScale)
                                    color: Theme.textSecondary
                                    wrapMode: Text.WordWrap
                                    Layout.fillWidth: true
                                }
                            }
                            AppleSwitch {
                                accessibleName: "Kernwacht automatisch aktualisieren"
                                checked: root.appAutoInstall
                                onToggled: (on) => {
                                    root.appAutoInstall = on
                                    if (backend) backend.settings.set("app_auto_install", on)
                                }
                            }
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 8
                            PillButton {
                                text: "Auf Updates prüfen"
                                enabled: !(root.appInfo && (root.appInfo.checking || root.appInfo.installing))
                                onClicked: {
                                    if (backend && backend.appUpdate) {
                                        backend.appUpdate.check_async(true)
                                        backend.appUpdate.fetch_releases_async()
                                    }
                                }
                            }
                            PillButton {
                                visible: !!(root.appInfo && root.appInfo.has_backup && root.appInfo.can_update)
                                text: "Vorversion " + (root.appInfo && root.appInfo.backup_version ? root.appInfo.backup_version : "") + " wiederherstellen"
                                enabled: !(root.appInfo && root.appInfo.installing)
                                onClicked: rollbackDialog.open()
                            }
                            PillButton {
                                text: "GitHub öffnen"
                                onClicked: if (backend && backend.appUpdate) backend.appUpdate.open_release_page()
                            }
                        }
                    }
                }

                // Release-Historie
                Card {
                    Layout.fillWidth: true
                    contentSpacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "Veröffentlichte Versionen"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(15 * Theme.fontScale)
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                            Layout.fillWidth: true
                        }
                        Controls.BusyIndicator {
                            visible: !!(backend && backend.appUpdate && backend.appUpdate.releasesLoading)
                            running: visible
                            width: 16; height: 16
                        }
                    }

                    Text {
                        visible: root.releases.length === 0
                        text: (backend && backend.appUpdate && backend.appUpdate.releasesLoading)
                            ? "Lade Release-Liste von GitHub …"
                            : "Noch keine Releases geladen. Klicke oben auf „Auf Updates prüfen“."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }

                    Repeater {
                        model: root.releases
                        delegate: ColumnLayout {
                            required property var modelData
                            readonly property bool notesOpen: root.expandedNotesVer === modelData.version
                            Layout.fillWidth: true
                            spacing: 6
                            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.hairline; visible: true }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    RowLayout {
                                        spacing: 8
                                        Text {
                                            text: modelData.name || ("Kernwacht " + modelData.version)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Math.round(13.5 * Theme.fontScale)
                                            font.weight: Font.DemiBold
                                            color: Theme.textPrimary
                                        }
                                        Rectangle {
                                            visible: modelData.status === "current" || modelData.status === "available"
                                            implicitWidth: stTxt.implicitWidth + 12
                                            implicitHeight: 18
                                            radius: 9
                                            color: modelData.status === "available"
                                                ? Qt.alpha(Theme.ok, 0.16) : Theme.accentSoft
                                            Text {
                                                id: stTxt
                                                anchors.centerIn: parent
                                                text: modelData.status === "available" ? "Neu verfügbar" : "Installiert"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Math.round(10 * Theme.fontScale)
                                                font.weight: Font.DemiBold
                                                color: modelData.status === "available" ? Theme.ok : Theme.accent
                                            }
                                        }
                                    }
                                    Text {
                                        text: (modelData.published_at || "")
                                            + (modelData.asset_size ? " · " + root.fmtBytes(modelData.asset_size) : "")
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.round(11.5 * Theme.fontScale)
                                        color: Theme.textSecondary
                                    }
                                }
                                PillButton {
                                    visible: !!(modelData.notes && modelData.notes.length > 0)
                                    text: notesOpen ? "Notizen ausblenden" : "Release-Notizen"
                                    onClicked: root.expandedNotesVer = notesOpen ? "" : modelData.version
                                }
                                PillButton {
                                    text: "Seite"
                                    onClicked: if (modelData.url) Qt.openUrlExternally(modelData.url)
                                }
                            }
                            Rectangle {
                                visible: notesOpen
                                Layout.fillWidth: true
                                implicitHeight: notesTxt.implicitHeight + 18
                                radius: Theme.radiusSmall
                                color: Theme.surfaceSubtle
                                border.color: Theme.hairline
                                border.width: 1
                                Text {
                                    id: notesTxt
                                    anchors.fill: parent
                                    anchors.margins: 9
                                    text: modelData.notes || ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(11.5 * Theme.fontScale)
                                    color: Theme.textSecondary
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }
                }
            }

            // ============================================================ TAB 2: PAUSIERT & ÜBERSPRUNGEN
            ColumnLayout {
                visible: root.tab === "pins"
                Layout.fillWidth: true
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    AppleSearchField {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 320
                        label: "Pausierte Einträge filtern"
                        placeholderText: "Name, Quelle oder Grund suchen …"
                        onTextEdited: (t) => root.pinSearch = t
                    }
                    Item { Layout.fillWidth: true }
                    PillButton {
                        text: "Exportieren"
                        enabled: root.pinsList.length > 0
                        onClicked: {
                            if (backend && backend.copyText(backend.exportPinsJson()))
                                root.toastRequested("Pin-Regeln als JSON in die Zwischenablage kopiert", false)
                        }
                    }
                    PillButton {
                        text: "Importieren"
                        onClicked: {
                            root.importText = backend ? backend.clipboardText() : ""
                            importDialog.open()
                        }
                    }
                    PillButton {
                        visible: root.pinsList.length > 0
                        text: "Alle freigeben"
                        onClicked: {
                            if (backend && backend.clearPins("all"))
                                root.toastRequested("Alle Pin-Regeln wurden entfernt", false)
                        }
                    }
                }

                Card {
                    Layout.fillWidth: true
                    contentSpacing: 8
                    Text {
                        text: root.pinsList.length === 0
                            ? "Keine pausierten oder übersprungenen Updates"
                            : root.pinsList.length + (root.pinsList.length === 1 ? " aktiver Eintrag" : " aktive Einträge")
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(15 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }
                    Text {
                        visible: root.pinsList.length === 0
                        text: "Du kannst in der Ansicht „Updates“ über ••• einzelne Versionen überspringen oder Apps dauerhaft pausieren – sie erscheinen dann hier mit Datum, Quelle und Grund."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }

                    Repeater {
                        model: root.filteredPins
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                RowLayout {
                                    spacing: 6
                                    Text {
                                        text: modelData.label || modelData.key
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.round(13.5 * Theme.fontScale)
                                        font.weight: Font.Medium
                                        color: Theme.textPrimary
                                        elide: Text.ElideRight
                                    }
                                    Rectangle {
                                        implicitWidth: srcP.implicitWidth + 10
                                        implicitHeight: 17
                                        radius: 8.5
                                        color: Theme.surfaceControl
                                        Text {
                                            id: srcP
                                            anchors.centerIn: parent
                                            text: modelData.source || "system"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Math.round(10 * Theme.fontScale)
                                            color: Theme.textSecondary
                                        }
                                    }
                                }
                                Text {
                                    text: (modelData.reason === "held"
                                            ? "Dauerhaft pausiert"
                                            : ("Version übersprungen: " + (modelData.version || "–")))
                                        + (modelData.pinned_at ? " · " + root.fmtDate(modelData.pinned_at) : "")
                                        + (modelData.note ? " · Grund: " + modelData.note : "")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(11.5 * Theme.fontScale)
                                    color: Theme.textSecondary
                                    wrapMode: Text.WordWrap
                                    Layout.fillWidth: true
                                }
                            }
                            PillButton {
                                text: "Wieder aktivieren"
                                onClicked: {
                                    if (backend) backend.unpinUpdateItem(modelData.key)
                                    root.toastRequested("„" + (modelData.label || modelData.key) + "“ wieder aktiviert", false)
                                }
                            }
                        }
                    }
                }
            }

            // ============================================================ TAB 3: SNAPSHOTS & DIFF
            ColumnLayout {
                visible: root.tab === "snapshots"
                Layout.fillWidth: true
                spacing: 12

                Card {
                    glass: true
                    Layout.fillWidth: true
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: "System- & App-Snapshots"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(15 * Theme.fontScale)
                                font.weight: Font.DemiBold
                                color: Theme.textPrimary
                            }
                            Text {
                                text: "Sichert den exakten Versionsstand deiner Systempakete und Flatpaks (ohne Root), damit du jederzeit Änderungen vergleichen kannst."
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                color: Theme.textSecondary
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }
                        PrimaryButton {
                            text: "Snapshot erstellen"
                            onClicked: {
                                if (backend && backend.snapshots)
                                    backend.snapshots.createAsync("", "manual")
                            }
                        }
                    }
                }

                // Diff-Ergebnis
                Card {
                    visible: root.diffResult !== null
                    Layout.fillWidth: true
                    contentSpacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: root.diffResult
                                ? "Vergleich: " + root.diffResult.from_date + " → " + root.diffResult.to_date
                                : ""
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(14 * Theme.fontScale)
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                            Layout.fillWidth: true
                        }
                        PillButton { text: "Schließen"; onClicked: root.diffResult = null }
                    }
                    Text {
                        visible: root.diffResult !== null
                        text: root.diffResult
                            ? ("↑ " + root.diffResult.counts.upgraded + " aktualisiert · + "
                                + root.diffResult.counts.added + " neu · − "
                                + root.diffResult.counts.removed + " entfernt"
                                + (root.diffResult.kernel_changed
                                    ? (" · Kernel: " + root.diffResult.old_kernel + " → " + root.diffResult.new_kernel)
                                    : ""))
                            : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Repeater {
                        model: root.diffResult
                            ? root.toArr(root.diffResult.upgraded).slice(0, 30)
                                .concat(root.toArr(root.diffResult.added).slice(0, 15))
                                .concat(root.toArr(root.diffResult.removed).slice(0, 15))
                            : []
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                text: !modelData.old ? "+" : (!modelData.new ? "−" : "↑")
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(13 * Theme.fontScale)
                                font.weight: Font.Bold
                                color: !modelData.old ? Theme.ok : (!modelData.new ? Theme.danger : Theme.accent)
                                Layout.preferredWidth: 16
                            }
                            Text {
                                text: modelData.name
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: modelData.old && modelData.new
                                    ? (modelData.old + " → " + modelData.new)
                                    : (modelData.new || modelData.old || "")
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11.5 * Theme.fontScale)
                                color: Theme.textSecondary
                                elide: Text.ElideMiddle
                                Layout.maximumWidth: 280
                            }
                        }
                    }
                }

                // Snapshot-Liste
                Card {
                    Layout.fillWidth: true
                    contentSpacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: root.snapshotsList.length === 0
                                ? "Noch keine Snapshots gespeichert"
                                : root.snapshotsList.length + (root.snapshotsList.length === 1 ? " Snapshot" : " Snapshots")
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(15 * Theme.fontScale)
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                            Layout.fillWidth: true
                        }
                        PillButton {
                            visible: root.compareA.length > 0 && root.compareB.length > 0 && root.compareA !== root.compareB
                            text: "Vergleichen"
                            selected: true
                            onClicked: {
                                if (backend && backend.snapshots)
                                    backend.snapshots.compareAsync(root.compareA, root.compareB)
                            }
                        }
                    }

                    Text {
                        visible: root.snapshotsList.length === 0
                        text: "Erstelle deinen ersten Snapshot oder aktiviere automatische Snapshots vor Updates in den Einstellungen."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }

                    Repeater {
                        model: root.snapshotsList
                        delegate: RowLayout {
                            required property var modelData
                            readonly property bool pickedA: root.compareA === modelData.id
                            readonly property bool pickedB: root.compareB === modelData.id
                            Layout.fillWidth: true
                            spacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: (modelData.label || "Snapshot") + " · " + (modelData.date || "")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(13 * Theme.fontScale)
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                }
                                Text {
                                    text: modelData.pkg_count + " Systempakete · " + modelData.flatpak_count + " Flatpaks · Kernel " + (modelData.kernel || "–")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(11.5 * Theme.fontScale)
                                    color: Theme.textSecondary
                                }
                            }
                            PillButton {
                                text: pickedA ? "Basis ✓" : (pickedB ? "Ziel ✓" : "Wählen")
                                selected: pickedA || pickedB
                                onClicked: {
                                    if (pickedA) root.compareA = ""
                                    else if (pickedB) root.compareB = ""
                                    else if (!root.compareA) root.compareA = modelData.id
                                    else root.compareB = modelData.id
                                }
                            }
                            PillButton {
                                text: "Löschen"
                                onClicked: {
                                    if (backend && backend.snapshots)
                                        backend.snapshots.deleteById(modelData.id)
                                    if (root.compareA === modelData.id) root.compareA = ""
                                    if (root.compareB === modelData.id) root.compareB = ""
                                }
                            }
                        }
                    }
                }
            }

            // ============================================================ TAB 4: VERLAUF
            ColumnLayout {
                visible: root.tab === "history"
                Layout.fillWidth: true
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SegmentedControl {
                        model: ["Alle", "Kernwacht", "System"]
                        currentIndex: root.historyFilter === "kernwacht" ? 1 : (root.historyFilter === "system" ? 2 : 0)
                        onSelected: (i) => root.historyFilter = i === 1 ? "kernwacht" : (i === 2 ? "system" : "all")
                    }
                    AppleSearchField {
                        Layout.fillWidth: true
                        label: "Verlauf durchsuchen"
                        placeholderText: "Verlauf durchsuchen …"
                        onTextEdited: (t) => root.historySearch = t
                    }
                    PillButton {
                        text: "Aktualisieren"
                        onClicked: if (backend) backend.historyTimelineAsync()
                    }
                    PillButton {
                        text: "Kopieren"
                        enabled: root.filteredHistory.length > 0
                        onClicked: {
                            var txt = root.filteredHistory.map(function (e) {
                                return (e.date || "") + " · " + (e.title || "") + (e.detail ? " (" + e.detail + ")" : "")
                            }).join("\n")
                            if (backend && backend.copyText(txt))
                                root.toastRequested("Verlauf kopiert", false)
                        }
                    }
                }

                Card {
                    Layout.fillWidth: true
                    contentSpacing: 6
                    Repeater {
                        model: root.filteredHistory
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                RowLayout {
                                    spacing: 6
                                    Text {
                                        text: modelData.title + (modelData.count ? " (" + modelData.count + ")" : "")
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.round(13 * Theme.fontScale)
                                        font.weight: Font.Medium
                                        color: Theme.textPrimary
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                    Rectangle {
                                        visible: !!(modelData.kind && modelData.kind.length > 0)
                                        implicitWidth: kTxt.implicitWidth + 10
                                        implicitHeight: 17
                                        radius: 8.5
                                        color: modelData.source_type === "kernwacht"
                                            ? Theme.accentSoft : Theme.surfaceControl
                                        Text {
                                            id: kTxt
                                            anchors.centerIn: parent
                                            text: modelData.kind || ""
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Math.round(10 * Theme.fontScale)
                                            font.weight: Font.DemiBold
                                            color: modelData.source_type === "kernwacht"
                                                ? Theme.accent : Theme.textSecondary
                                        }
                                    }
                                }
                                Text {
                                    visible: !!(modelData.detail && modelData.detail.length > 0)
                                    text: modelData.detail || ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(11 * Theme.fontScale)
                                    color: Theme.textSecondary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                            Text {
                                text: modelData.date || ""
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11.5 * Theme.fontScale)
                                color: Theme.textSecondary
                            }
                        }
                    }
                    Text {
                        visible: root.filteredHistory.length === 0
                        text: root.historyEntries.length === 0
                            ? "Der Verlauf wird geladen … oder es wurde noch nichts installiert."
                            : "Keine Einträge für diesen Filter gefunden."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                }
            }

            Item { Layout.preferredHeight: 8 }
        }
    }

    // ------------------------------------------------------------ Dialoge
    GlassDialog {
        id: rollbackDialog
        title: "Vorversion wiederherstellen?"
        ColumnLayout {
            anchors.fill: parent
            spacing: 8
            Text {
                text: "Kernwacht wird auf die lokal gesicherte Vorversion "
                    + (root.appInfo && root.appInfo.backup_version ? root.appInfo.backup_version : "")
                    + " zurückgesetzt und neu gestartet. Deine Einstellungen und Daten bleiben erhalten."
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
            PillButton { text: "Abbrechen"; onClicked: rollbackDialog.reject() }
            PrimaryButton {
                destructive: true
                text: "Wiederherstellen"
                onClicked: {
                    rollbackDialog.accept()
                    if (backend && backend.appUpdate) backend.appUpdate.rollback_async()
                }
            }
        }
    }

    GlassDialog {
        id: importDialog
        title: "Pin-Regeln importieren"
        ColumnLayout {
            anchors.fill: parent
            spacing: 8
            Text {
                text: "Füge exportiertes JSON ein (aus der Zwischenablage vorbelegt). Bestehende Regeln bleiben erhalten."
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.textSecondary
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 150
                radius: Theme.radiusSmall
                color: Theme.surfaceSubtle
                border.color: Theme.hairline
                border.width: 1
                Controls.ScrollView {
                    anchors.fill: parent
                    anchors.margins: 8
                    Controls.TextArea {
                        text: root.importText
                        onTextChanged: root.importText = text
                        wrapMode: TextEdit.Wrap
                        font.family: Theme.monoFamily
                        font.pixelSize: Math.round(11 * Theme.fontScale)
                        color: Theme.textPrimary
                        background: null
                    }
                }
            }
        }
        footer: RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            PillButton { text: "Abbrechen"; onClicked: importDialog.reject() }
            PrimaryButton {
                text: "Importieren"
                onClicked: {
                    var res = backend ? backend.importPinsJson(root.importText) : ({ ok: false })
                    if (res && res.ok) {
                        root.toastRequested("Importiert: " + res.imported_held + " pausiert, " + res.imported_skipped + " übersprungen", false)
                        importDialog.accept()
                    } else {
                        root.toastRequested("Ungültiges JSON: " + (res && res.error ? res.error : ""), true)
                    }
                }
            }
        }
    }
}
