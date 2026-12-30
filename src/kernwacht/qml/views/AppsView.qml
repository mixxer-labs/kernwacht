import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import "../components"
import Kernwacht

// Apps: „Installiert" (nur echte Desktop-Apps, Updates, Öffnen, Deinstallieren)
// und „Entdecken" (Suchen, Detail-Blatt, Installieren).
ColumnLayout {
    id: root
    spacing: 12

    signal toastRequested(string msg, bool isError)

    property string mode: "installed"        // installed | discover
    property var allApps: []
    property var storeResults: []
    property string storeQuery: ""
    property string installingAppId: ""
    property string search: ""
    property string filter: "Alle"           // Alle | Favoriten | Update verfügbar | Flatpak | System | Lokal
    property string categoryFilter: "Alle"
    property string sortMode: "name"         // name | size | updates
    property var favorites: backend ? root.toArr(backend.favoritesList) : []
    property var detailPermissions: []
    property bool detailPermissionsLoading: false
    property bool showSystemComponents: false
    property bool selectMode: false
    property var selectedIds: ({})
    property var detailApp: null
    property var storeDetailApp: null
    property var uninstallApp: null
    property var uninstallPreview: null
    property var batchPreview: null
    property bool batchDialogOpen: false
    property bool deleteData: false
    property string scanErrorMsg: ""
    property string storeErrorMsg: ""

    readonly property int selectedCount: Object.keys(selectedIds).filter(function (k) { return selectedIds[k] }).length
    readonly property var updateResult: backend ? backend.updates.lastResult || null : null

    function hasUpdate(a) {
        if (!updateResult) return false
        if (a.source === "Flatpak" && updateResult.flatpak) {
            var fps = root.toArr(updateResult.flatpak)
            for (var i = 0; i < fps.length; i++)
                if (fps[i].app_id === a.app_id) return true
            return false
        }
        if (a.pkg && updateResult.dnf) {
            var dns = root.toArr(updateResult.dnf)
            for (var j = 0; j < dns.length; j++) {
                var base = String(dns[j].name).replace(/\.[^.]+$/, "")
                if (base === a.pkg || dns[j].name === a.pkg) return true
            }
        }
        return false
    }

    function toArr(x) {
        if (!x) return []
        if (Array.isArray(x)) return x
        var out = []
        for (var i = 0; i < x.length; i++) out.push(x[i])
        return out
    }

    readonly property var baseVisibleApps: {
        var list = root.toArr(root.allApps).slice()
        if (!root.showSystemComponents)
            list = list.filter(function (a) { return !a.system_component })
        return list
    }
    readonly property int favAppCount: root.baseVisibleApps.filter(function (a) { return root.isFavorite(a) }).length
    readonly property int updateAppCount: root.baseVisibleApps.filter(function (a) { return root.hasUpdate(a) }).length
    readonly property int flatpakAppCount: root.baseVisibleApps.filter(function (a) { return a.source === "Flatpak" }).length
    readonly property int systemAppCount: root.baseVisibleApps.filter(function (a) { return a.source === "Systempaket" }).length
    readonly property int localAppCount: root.baseVisibleApps.filter(function (a) { return a.source === "Lokal" }).length
    readonly property var availableCategories: {
        var seen = {}
        root.baseVisibleApps.forEach(function (a) {
            var c = a.category || ""
            if (c && c !== "Sonstige" && c !== "Flatpak") seen[c] = true
        })
        return ["Alle"].concat(Object.keys(seen).sort())
    }

    function isFavorite(a) {
        if (!a) return false
        return root.favorites.indexOf(String(a.id || "")) >= 0
    }

    readonly property var filtered: {
        var list = root.baseVisibleApps.slice()
        if (filter === "Favoriten")
            list = list.filter(function (a) { return root.isFavorite(a) })
        else if (filter === "Update verfügbar")
            list = list.filter(function (a) { return root.hasUpdate(a) })
        else if (filter === "Flatpak")
            list = list.filter(function (a) { return a.source === "Flatpak" })
        else if (filter === "System")
            list = list.filter(function (a) { return a.source === "Systempaket" })
        else if (filter === "Lokal")
            list = list.filter(function (a) { return a.source === "Lokal" })
        if (root.categoryFilter !== "Alle")
            list = list.filter(function (a) { return (a.category || "") === root.categoryFilter })
        if (search.length > 1) {
            var q = search.toLowerCase()
            list = list.filter(function (a) {
                return a.name.toLowerCase().indexOf(q) >= 0
                    || (a.comment || "").toLowerCase().indexOf(q) >= 0
                    || (a.generic_name || "").toLowerCase().indexOf(q) >= 0
                    || (a.version || "").toLowerCase().indexOf(q) >= 0
                    || (a.category || "").toLowerCase().indexOf(q) >= 0
            })
        }
        list.sort(function (a, b) {
            if (root.sortMode === "size")
                return (b.size_kb || 0) - (a.size_kb || 0)
            if (root.sortMode === "updates") {
                var ua = root.hasUpdate(a) ? 0 : 1
                var ub = root.hasUpdate(b) ? 0 : 1
                if (ua !== ub) return ua - ub
            }
            return a.name.toLowerCase() < b.name.toLowerCase() ? -1 : 1
        })
        return list
    }

    function toggleSelect(appId) {
        var found = root.toArr(root.allApps).find(function (a) { return a.id === appId })
        if (found && found.safety === "critical") return
        var o = Object.assign({}, selectedIds)
        o[appId] = !o[appId]
        selectedIds = o
    }

    function clearSelection() {
        selectedIds = ({})
        selectMode = false
    }

    function startBatchUninstall() {
        var ids = Object.keys(selectedIds).filter(function (k) { return selectedIds[k] })
        if (!ids.length) return
        batchPreview = null
        deleteData = false
        batchDialogOpen = true
        backend.appsUninstallPreviewBatch(ids)
    }

    function launch(a) {
        var ok = backend.launchApp(a.source,
            a.source === "Flatpak" ? a.app_id : (a.desktop || a.exec || ""), a.scope)
        if (!ok) root.toastRequested("„" + a.name + "“ konnte nicht geöffnet werden.", true)
    }

    function updateApp(a) {
        if (a.source === "Flatpak")
            backend.installer.update_single("Flatpak", a.app_id, a.scope || "user", a.name)
        else if (a.pkg)
            backend.installer.update_single("Fedora", a.pkg, a.scope || "system", a.name)
    }

    Shortcut {
        sequence: "Ctrl+F"
        onActivated: root.mode === "installed" ? searchField.forceInputFocus() : storeSearchField.forceInputFocus()
    }

    Timer {
        id: storeDebounce
        interval: 320
        onTriggered: {
            if (root.storeQuery.trim().length >= 2)
                backend.apps.search_store_async(root.storeQuery.trim())
            else
                root.storeResults = []
        }
    }

    Component.onCompleted: backend.apps.scan_async()

    Connections {
        target: backend ? backend.apps : null
        function onScanDone(res) {
            root.allApps = root.toArr(res.apps)
            root.scanErrorMsg = ""
        }
        function onScanFailed(msg) {
            // Alte Liste behalten und den Fehler zeigen statt eine leere Liste vorzutäuschen
            root.scanErrorMsg = msg && msg.length > 0 ? msg
                : "Die App-Liste konnte nicht gelesen werden. Bitte erneut versuchen."
        }
        function onSearchDone(res) {
            root.storeResults = root.toArr(res.items)
            root.storeErrorMsg = res && res.error ? String(res.error) : ""
        }
    }

    Connections {
        target: backend ? backend : null
        function onPreviewDone(preview) {
            root.uninstallPreview = preview
            root.deleteData = false
            if (preview && preview.error)
                root.toastRequested(String(preview.error), true)
        }
        function onBatchPreviewDone(preview) {
            root.batchPreview = preview
            root.deleteData = false
            if (preview && preview.error)
                root.toastRequested(String(preview.error), true)
        }
        function onFavoritesChanged() {
            root.favorites = root.toArr(backend.favoritesList)
        }
        function onAppPermissionsDone(res) {
            if (root.detailApp && res && res.app_id === root.detailApp.app_id) {
                root.detailPermissions = root.toArr(res.permissions)
                root.detailPermissionsLoading = false
            }
        }
    }

    Connections {
        target: backend ? backend.installer : null
        function onAllDone(res) {
            if (!res) return
            if (res.kind === "uninstall") {
                root.uninstallApp = null
                root.uninstallPreview = null
                root.batchDialogOpen = false
                root.batchPreview = null
                root.clearSelection()
                var hasFail = res.failed && res.failed.length > 0
                root.toastRequested(
                    hasFail ? "Deinstallation mit Teilfehlern beendet" : "App erfolgreich entfernt",
                    hasFail)
                backend.apps.scan_async()
                backend.refreshIcons()
            } else if (res.kind === "app_install") {
                var okInstall = !(res.failed && res.failed.length > 0)
                root.installingAppId = ""
                if (okInstall && root.storeDetailApp) {
                    var doneApp = JSON.parse(JSON.stringify(root.storeDetailApp))
                    doneApp.installed = true
                    root.storeDetailApp = doneApp
                    root.detailApp = null
                }
                root.toastRequested(
                    okInstall ? "App erfolgreich installiert" : "Installation fehlgeschlagen",
                    !okInstall)
                backend.apps.scan_async()
                backend.refreshIcons()
                if (root.storeQuery.trim().length >= 2)
                    backend.apps.search_store_async(root.storeQuery.trim())
                else if (root.mode === "discover")
                    root.storeResults = []
            }
        }
    }

    function fmtSize(kb) {
        if (kb === null || kb === undefined || kb === 0) return "–"
        if (kb >= 1024 * 1024) return (kb / 1024 / 1024).toFixed(1).replace(".", ",") + " GB"
        if (kb >= 1024) return (kb / 1024).toFixed(1).replace(".", ",") + " MB"
        return kb + " KB"
    }

    function fmtBytes(b) {
        if (b === null || b === undefined || !b) return "0 B"
        if (b >= 1024 * 1024 * 1024) return (b / 1024 / 1024 / 1024).toFixed(1).replace(".", ",") + " GB"
        if (b >= 1024 * 1024) return (b / 1024 / 1024).toFixed(1).replace(".", ",") + " MB"
        if (b >= 1024) return (b / 1024).toFixed(0) + " KB"
        return b + " B"
    }

    // ------------------------------------------------------------ Kopf (einheitlich)
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 16
        spacing: 10

        ColumnLayout {
            spacing: 1
            Text {
                text: "Apps"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(22 * Theme.fontScale)
                font.weight: Font.Bold
                color: Theme.textPrimary
            }
            Text {
                text: root.mode === "discover"
                    ? "Neue Programme aus Flathub & " + (backend && backend.systemPmLabel ? backend.systemPmLabel : "System") + "-Quellen"
                    : root.baseVisibleApps.length + (root.baseVisibleApps.length === 1 ? " App installiert" : " Apps installiert")
                        + (root.updateAppCount > 0 ? " · " + root.updateAppCount + " mit Update" : "")
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.textSecondary
            }
        }
        Item { Layout.fillWidth: true }
        SegmentedControl {
            model: ["Installiert", "Entdecken"]
            currentIndex: root.mode === "discover" ? 1 : 0
            onSelected: (i) => root.mode = i === 1 ? "discover" : "installed"
        }
        PillButton {
            visible: root.mode === "installed"
            text: root.selectMode ? "Fertig" : "Auswählen"
            selected: root.selectMode
            enabled: !(backend && backend.operationBusy)
            onClicked: {
                if (root.selectMode) root.clearSelection()
                else root.selectMode = true
            }
        }
        PillButton {
            visible: root.mode === "installed" && root.baseVisibleApps.length > 0
            text: "Liste kopieren"
            onClicked: {
                if (backend && backend.copyAppsMarkdown())
                    root.toastRequested("App-Liste als Markdown kopiert", false)
            }
        }
        PillButton {
            visible: root.mode === "installed"
            text: "Aktualisieren"
            enabled: !(backend && backend.apps.scanning) && !(backend && backend.operationBusy)
            onClicked: backend.apps.scan_async()
        }
    }

    // ------------------------------------------------------------ Installiert
    ColumnLayout {
        visible: root.mode === "installed"
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            AppleSearchField {
                id: searchField
                Layout.fillWidth: true
                Layout.maximumWidth: 320
                label: "Installierte Apps filtern"
                placeholderText: "Apps oder Versionen suchen …"
                onTextEdited: (t) => root.search = t
            }
            Item { Layout.fillWidth: true }
            PillButton {
                visible: root.updateAppCount > 0
                text: "Updates"
                selected: root.sortMode === "updates"
                onClicked: root.sortMode = "updates"
            }
            PillButton {
                text: "Name"
                selected: root.sortMode === "name"
                onClicked: root.sortMode = "name"
            }
            PillButton {
                text: "Größe"
                selected: root.sortMode === "size"
                onClicked: root.sortMode = "size"
            }
            PillButton {
                text: root.showSystemComponents ? "System ausblenden" : "System anzeigen"
                selected: root.showSystemComponents
                onClicked: root.showSystemComponents = !root.showSystemComponents
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 6
            PillButton {
                text: "Alle"
                count: root.baseVisibleApps.length
                selected: root.filter === "Alle"
                onClicked: root.filter = "Alle"
            }
            PillButton {
                visible: root.favAppCount > 0 || root.filter === "Favoriten"
                text: "Favoriten"
                dotColor: Theme.warn
                count: root.favAppCount
                selected: root.filter === "Favoriten"
                onClicked: root.filter = "Favoriten"
            }
            PillButton {
                visible: root.updateAppCount > 0 || root.filter === "Update verfügbar"
                text: "Update verfügbar"
                dotColor: Theme.accent
                count: root.updateAppCount
                selected: root.filter === "Update verfügbar"
                onClicked: root.filter = "Update verfügbar"
            }
            PillButton {
                visible: root.flatpakAppCount > 0
                text: "Flatpak"
                count: root.flatpakAppCount
                selected: root.filter === "Flatpak"
                onClicked: root.filter = "Flatpak"
            }
            PillButton {
                visible: root.systemAppCount > 0
                text: "System"
                count: root.systemAppCount
                selected: root.filter === "System"
                onClicked: root.filter = "System"
            }
            PillButton {
                visible: root.localAppCount > 0
                text: "Lokal"
                count: root.localAppCount
                selected: root.filter === "Lokal"
                onClicked: root.filter = "Lokal"
            }
        }

        Flow {
            visible: root.availableCategories.length > 2
            Layout.fillWidth: true
            spacing: 5
            Repeater {
                model: root.availableCategories
                delegate: PillButton {
                    required property var modelData
                    text: modelData === "Alle" ? "Alle Kategorien" : modelData
                    selected: root.categoryFilter === modelData
                    onClicked: root.categoryFilter = modelData
                }
            }
        }

        Text {
            visible: root.scanErrorMsg.length > 0
            Layout.fillWidth: true
            text: "App-Liste konnte nicht aktualisiert werden: " + root.scanErrorMsg + " Die zuletzt gelesene Liste bleibt angezeigt."
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(12 * Theme.fontScale)
            color: Theme.warn
            wrapMode: Text.WordWrap
        }

        GridView {
            id: grid
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            cellWidth: Math.floor(width / Math.max(2, Math.floor(width / 360)))
            cellHeight: 94
            boundsBehavior: Flickable.StopAtBounds
            Controls.ScrollBar.vertical: Controls.ScrollBar { policy: Controls.ScrollBar.AsNeeded }
            model: root.filtered

            delegate: Item {
                required property var modelData
                width: grid.cellWidth
                height: grid.cellHeight

                Rectangle {
                    id: appCard
                    readonly property bool isSelected: !!root.selectedIds[modelData.id]
                    readonly property bool isCritical: modelData.safety === "critical"
                    readonly property bool upd: root.hasUpdate(modelData)
                    anchors.fill: parent
                    anchors.margins: 5
                    radius: Theme.radius
                    color: isSelected ? Qt.alpha(Theme.accent, 0.15)
                         : cardMa.containsMouse ? Theme.surfaceHover : Theme.surfaceGrouped
                    border.color: isSelected ? Theme.accent
                                : (cardMa.containsMouse ? Theme.hairlineStrong : Theme.hairlineEffective)
                    border.width: 1
                    scale: cardMa.pressed ? 0.975 : (cardMa.containsMouse ? 1.012 : 1.0)
                    Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
                    Behavior on border.color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }
                    Behavior on scale {
                        SpringAnimation {
                            spring: Theme.springPress
                            damping: Theme.springPressDamping
                            epsilon: Theme.springEpsilon
                        }
                    }

                    AppleMenu {
                        id: ctxMenu
                        Controls.MenuItem {
                            text: "Öffnen"
                            onTriggered: root.launch(modelData)
                        }
                        Controls.MenuItem {
                            visible: appCard.upd
                            text: "Aktualisieren"
                            onTriggered: root.updateApp(modelData)
                        }
                        Controls.MenuItem {
                            visible: !appCard.isCritical
                            height: appCard.isCritical ? 0 : implicitHeight
                            text: appCard.isSelected ? "Auswahl aufheben" : "Für Deinstallation auswählen"
                            onTriggered: {
                                root.selectMode = true
                                root.toggleSelect(modelData.id)
                            }
                        }
                        Controls.MenuItem { text: "Details"; onTriggered: root.detailApp = modelData }
                        Controls.MenuSeparator {}
                        Controls.MenuItem {
                            enabled: !appCard.isCritical && !(backend && backend.operationBusy)
                            text: appCard.isCritical ? "Systemkomponente – geschützt" : "Deinstallieren …"
                            onTriggered: {
                                if (appCard.isCritical) return
                                root.uninstallApp = modelData
                                root.uninstallPreview = null
                                backend.appsUninstallPreview(modelData.id)
                            }
                        }
                    }

                    MouseArea {
                        id: cardMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: (mouse) => {
                            if (mouse.button === Qt.RightButton) ctxMenu.popup()
                            else if (root.selectMode && !appCard.isCritical) root.toggleSelect(modelData.id)
                            else root.launch(modelData)
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 12

                        AppleCheckBox {
                            visible: (root.selectMode || appCard.isSelected) && !appCard.isCritical
                            checked: appCard.isSelected
                            onToggled: root.toggleSelect(modelData.id)
                        }

                        AppIcon {
                            iconName: modelData.icon || "application-x-executable"
                            label: modelData.name
                            iconSize: 44
                            Layout.alignment: Qt.AlignVCenter
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                spacing: 6
                                Text {
                                    text: modelData.name
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(14 * Theme.fontScale)
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    visible: appCard.upd
                                    implicitWidth: updTxt.implicitWidth + 14
                                    implicitHeight: 19
                                    radius: 9
                                    color: Qt.alpha(Theme.accent, 0.18)
                                    Text {
                                        id: updTxt
                                        anchors.centerIn: parent
                                        text: "Update verfügbar"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.round(10 * Theme.fontScale)
                                        font.weight: Font.DemiBold
                                        color: Theme.accent
                                    }
                                }
                            }
                            Text {
                                text: (modelData.comment || modelData.generic_name || "")
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                color: Theme.textSecondary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                                visible: text.length > 0
                            }
                            RowLayout {
                                spacing: 6
                                Rectangle {
                                    radius: 4
                                    color: Theme.surfaceGrouped
                                    implicitWidth: srcTxt.implicitWidth + 12
                                    implicitHeight: 18
                                    Text {
                                        id: srcTxt
                                        anchors.centerIn: parent
                                        text: modelData.source === "Flatpak" ? "Flatpak"
                                            : (modelData.source === "Lokal" ? "Lokal" : "System")
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.round(10 * Theme.fontScale)
                                        color: modelData.source === "Flatpak" ? Theme.accent
                                             : (modelData.source === "Lokal" ? Theme.teal : Theme.textSecondary)
                                    }
                                }
                                Text {
                                    visible: !!(modelData.version && modelData.version.length > 0)
                                    text: modelData.version
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(11 * Theme.fontScale)
                                    color: Theme.textSecondary
                                }
                                Text {
                                    text: root.fmtSize(modelData.size_kb)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(11 * Theme.fontScale)
                                    color: Theme.textSecondary
                                }
                            }
                        }

                        ColumnLayout {
                            spacing: 4
                            Layout.alignment: Qt.AlignVCenter
                            PillButton {
                                Layout.alignment: Qt.AlignRight
                                text: "Öffnen"
                                onClicked: root.launch(modelData)
                            }
                            PillButton {
                                Layout.alignment: Qt.AlignRight
                                visible: appCard.upd
                                text: "Aktualisieren"
                                enabled: !(backend && backend.operationBusy)
                                onClicked: root.updateApp(modelData)
                            }
                        }

                        DotMenu {
                            Layout.alignment: Qt.AlignVCenter
                            Controls.MenuItem {
                                text: "Öffnen"
                                onTriggered: root.launch(modelData)
                            }
                            Controls.MenuItem {
                                visible: appCard.upd
                                text: "Aktualisieren"
                                onTriggered: root.updateApp(modelData)
                            }
                            Controls.MenuItem { text: "Details"; onTriggered: root.detailApp = modelData }
                            Controls.MenuItem {
                                enabled: !appCard.isCritical && !(backend && backend.operationBusy)
                                text: appCard.isCritical ? "Systemkomponente – geschützt" : "Deinstallieren …"
                                onTriggered: {
                                    if (appCard.isCritical) return
                                    root.uninstallApp = modelData
                                    root.uninstallPreview = null
                                    backend.appsUninstallPreview(modelData.id)
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                visible: grid.count === 0
                anchors.centerIn: parent
                spacing: 8
                Controls.BusyIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !!(backend && backend.apps.scanning)
                    running: !!(backend && backend.apps.scanning)
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: (backend && backend.apps.scanning) ? "Installierte Apps werden geladen …" : "Keine Apps gefunden."
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13 * Theme.fontScale)
                    color: Theme.textSecondary
                }
                PillButton {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !(backend && backend.apps.scanning) && (root.search.length > 0 || root.filter !== "Alle")
                    text: "Filter zurücksetzen"
                    onClicked: {
                        searchField.text = ""
                        root.search = ""
                        root.filter = "Alle"
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: root.mode === "installed"
            text: root.filtered.length + " Apps angezeigt"
                + (root.showSystemComponents ? "" : " · Systemkomponenten sind ausgeblendet")
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(12 * Theme.fontScale)
            color: Theme.textSecondary
        }

        Text {
            Layout.fillWidth: true
            visible: root.mode === "installed"
            text: "Tipp: Rechtsklick auf eine App zeigt alle Aktionen. Mit „Auswählen“ kannst du mehrere Apps gleichzeitig entfernen – geschützte Systemkomponenten bleiben dabei außen vor."
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(12 * Theme.fontScale)
            color: Theme.textSecondary
            wrapMode: Text.WordWrap
        }
    }

    // ------------------------------------------------------------ Entdecken
    ColumnLayout {
        visible: root.mode === "discover"
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 12

        Card {
            glass: true
            Layout.fillWidth: true
            contentMargins: 16

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    AppleSearchField {
                        id: storeSearchField
                        Layout.fillWidth: true
                        label: "Im Store suchen"
                        placeholderText: "Neue App suchen (z. B. VLC, GIMP, Firefox) …"
                        onTextEdited: (t) => {
                            root.storeQuery = t
                            storeDebounce.restart()
                        }
                    }
                    PrimaryButton {
                        text: "Suchen"
                        enabled: root.storeQuery.trim().length >= 2 && !(backend && backend.apps.searching)
                        busy: !!(backend && backend.apps.searching)
                        onClicked: backend.apps.search_store_async(root.storeQuery.trim())
                    }
                }

                Text {
                    visible: root.storeErrorMsg.length > 0
                    Layout.fillWidth: true
                    text: "Die Suche war nicht erfolgreich: " + root.storeErrorMsg
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(12 * Theme.fontScale)
                    color: Theme.warn
                    wrapMode: Text.WordWrap
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: "Schnellsuche:"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                    Repeater {
                        model: ["VLC", "GIMP", "Firefox", "LibreOffice", "Blender", "Obsidian"]
                        delegate: PillButton {
                            required property var modelData
                            text: modelData
                            onClicked: {
                                storeSearchField.text = modelData
                                root.storeQuery = modelData
                                backend.apps.search_store_async(modelData)
                            }
                        }
                    }
                }
            }
        }

        Card {
            visible: !!(backend && backend.installer.busy) && root.installingAppId.length > 0
            Layout.fillWidth: true
            contentMargins: 12
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Controls.BusyIndicator { width: 18; height: 18; running: true }
                Text {
                    text: "Installiere App …"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13 * Theme.fontScale)
                    color: Theme.textPrimary
                }
            }
        }

        ListView {
            id: storeList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds
            Controls.ScrollBar.vertical: Controls.ScrollBar { policy: Controls.ScrollBar.AsNeeded }
            model: root.storeResults

            delegate: Rectangle {
                required property var modelData
                width: storeList.width
                height: Math.max(84, storeRow.implicitHeight + 24)
                radius: Theme.radius
                color: modelData.recommended ? Qt.alpha(Theme.ok, 0.06) : Theme.surfaceGrouped
                border.color: modelData.recommended ? Qt.alpha(Theme.ok, 0.4) : Theme.hairlineEffective
                border.width: 1

                RowLayout {
                    id: storeRow
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 12

                    AppIcon {
                        iconName: modelData.app_id
                        label: modelData.name || modelData.app_id
                        iconSize: 44
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        RowLayout {
                            spacing: 8
                            Text {
                                text: modelData.name
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(14 * Theme.fontScale)
                                font.weight: Font.Medium
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                            }
                            Rectangle {
                                visible: !!modelData.recommended
                                implicitWidth: recBadgeTxt.implicitWidth + 12
                                implicitHeight: 19
                                radius: 6
                                color: Qt.alpha(Theme.ok, 0.16)
                                Text {
                                    id: recBadgeTxt
                                    anchors.centerIn: parent
                                    text: "Empfohlen"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(10 * Theme.fontScale)
                                    font.weight: Font.DemiBold
                                    color: Theme.ok
                                }
                            }
                            Rectangle {
                                implicitWidth: srcBadgeTxt.implicitWidth + 12
                                implicitHeight: 19
                                radius: 6
                                color: Theme.surfaceGrouped
                                Text {
                                    id: srcBadgeTxt
                                    anchors.centerIn: parent
                                    text: modelData.source === "Flatpak"
                                        ? "Flatpak"
                                        : ("Aus " + (backend && backend.systemPmLabel ? backend.systemPmLabel : "System") + "-Quellen")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(10 * Theme.fontScale)
                                    color: Theme.textSecondary
                                }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.desc || ""
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            color: Theme.textSecondary
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        visible: !!modelData.installed
                        implicitWidth: instTxt.implicitWidth + 18
                        implicitHeight: 30
                        radius: 15
                        color: Qt.alpha(Theme.ok, 0.14)
                        Text {
                            id: instTxt
                            anchors.centerIn: parent
                            text: "Installiert ✓"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            font.weight: Font.Medium
                            color: Theme.ok
                        }
                    }

                    RowLayout {
                        visible: !modelData.installed
                        spacing: 6
                        PillButton {
                            text: "Details"
                            enabled: !(backend && backend.installer.busy)
                            onClicked: root.storeDetailApp = modelData
                        }
                        PrimaryButton {
                            text: "Installieren"
                            enabled: !(backend && backend.installer.busy)
                            busy: !!(backend && backend.installer.busy) && root.installingAppId === modelData.app_id
                            onClicked: {
                                root.installingAppId = modelData.app_id
                                backend.installer.start_install_app(
                                    modelData.source, modelData.app_id,
                                    modelData.remote || "flathub")
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !modelData.installed
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.storeDetailApp = modelData
                    z: -1
                }
            }

            ColumnLayout {
                visible: storeList.count === 0
                anchors.centerIn: parent
                spacing: 8
                Controls.BusyIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !!(backend && backend.apps.searching)
                    running: !!(backend && backend.apps.searching)
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: (backend && backend.apps.searching)
                        ? "Durchsuche App-Quellen …"
                        : (root.storeQuery.trim().length >= 2
                            ? "Keine passende App gefunden."
                            : "Gib oben einen App-Namen ein oder wähle eine Schnellsuche.")
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13 * Theme.fontScale)
                    color: Theme.textSecondary
                }
            }
        }
    }

    // ------------------------------------------------------------ Batch-Leiste
    Card {
        visible: root.mode === "installed" && root.selectedCount > 0
        Layout.fillWidth: true
        contentMargins: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: root.selectedCount + (root.selectedCount === 1 ? " App ausgewählt" : " Apps ausgewählt")
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(13 * Theme.fontScale)
                font.weight: Font.Medium
                color: Theme.textPrimary
            }
            Item { Layout.fillWidth: true }
            PillButton {
                text: "Auswahl aufheben"
                onClicked: root.clearSelection()
            }
            PillButton {
                text: "Alle ausgewählten deinstallieren"
                enabled: !(backend && backend.operationBusy)
                onClicked: root.startBatchUninstall()
            }
        }
    }

    // ------------------------------------------------------------ Detail Installiert
    GlassDialog {
        id: detailDialog
        onClosed: root.detailApp = null
        title: root.detailApp ? root.detailApp.name : ""
        ColumnLayout {
            anchors.fill: parent
            spacing: 8
            RowLayout {
                spacing: 12
                AppIcon {
                    iconName: root.detailApp ? (root.detailApp.icon || "application-x-executable") : ""
                    label: root.detailApp ? root.detailApp.name : ""
                    iconSize: 48
                }
                ColumnLayout {
                    spacing: 2
                    Text {
                        text: root.detailApp ? root.detailApp.name : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(16 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }
                    Text {
                        text: root.detailApp ? (root.detailApp.comment || root.detailApp.generic_name || "") : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }
            Text {
                text: "Quelle: " + (root.detailApp ? (root.detailApp.source === "Flatpak" ? "Flatpak" : (root.detailApp.source === "Lokal" ? "Lokale App" : "Systempaket")) : "")
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.textSecondary
            }
            Text {
                visible: !!(root.detailApp && root.detailApp.version && root.detailApp.version.length > 0)
                text: "Version: " + (root.detailApp ? root.detailApp.version : "")
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.textSecondary
            }
            Text {
                visible: !!(root.detailApp && root.detailApp.category && root.detailApp.category.length > 0)
                text: "Kategorie: " + (root.detailApp ? root.detailApp.category : "")
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.textSecondary
            }
            Text {
                text: "Größe: " + root.fmtSize(root.detailApp ? root.detailApp.size_kb : null)
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.textSecondary
            }
            ColumnLayout {
                visible: !!(root.detailApp && root.detailApp.source === "Flatpak")
                Layout.fillWidth: true
                spacing: 4
                Text {
                    text: root.detailPermissionsLoading
                        ? "Berechtigungen werden geprüft …"
                        : (root.detailPermissions.length > 0 ? "Flatpak-Berechtigungen:" : "Keine besonderen Berechtigungen gemeldet.")
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(12 * Theme.fontScale)
                    font.weight: Font.Medium
                    color: Theme.textPrimary
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 5
                    Repeater {
                        model: root.detailPermissions
                        delegate: Rectangle {
                            required property var modelData
                            implicitWidth: permTxt.implicitWidth + 14
                            implicitHeight: 20
                            radius: 10
                            color: modelData.risk === "high" ? Qt.alpha(Theme.danger, 0.16)
                                 : (modelData.risk === "warn" ? Qt.alpha(Theme.warn, 0.16) : Theme.surfaceControl)
                            Text {
                                id: permTxt
                                anchors.centerIn: parent
                                text: modelData.label || ""
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(10.5 * Theme.fontScale)
                                font.weight: Font.Medium
                                color: modelData.risk === "high" ? Theme.danger
                                     : (modelData.risk === "warn" ? Theme.warn : Theme.textSecondary)
                            }
                        }
                    }
                }
            }
            Text {
                visible: !!(root.detailApp && (root.detailApp.app_id || root.detailApp.pkg || root.detailApp.desktop))
                text: "Kennung: " + (root.detailApp ? (root.detailApp.app_id || root.detailApp.pkg || root.detailApp.desktop) : "")
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(11.5 * Theme.fontScale)
                color: Theme.textTertiary
                elide: Text.ElideMiddle
                Layout.fillWidth: true
            }
            Text {
                visible: !!(root.detailApp && root.detailApp.safety_reason)
                text: root.detailApp && root.detailApp.safety === "critical"
                    ? "Geschützt: " + root.detailApp.safety_reason
                    : root.detailApp ? root.detailApp.safety_reason : ""
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.textSecondary
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
        footer: RowLayout {
            spacing: 8
            PillButton {
                visible: root.detailApp !== null
                text: root.isFavorite(root.detailApp) ? "★ Favorit" : "☆ Favorit"
                selected: root.isFavorite(root.detailApp)
                onClicked: {
                    if (backend && root.detailApp) {
                        var nowFav = backend.toggleFavoriteApp(root.detailApp.id)
                        root.toastRequested(nowFav ? "Zu Favoriten hinzugefügt" : "Aus Favoriten entfernt", false)
                    }
                }
            }
            PillButton {
                visible: !!(root.detailApp && root.detailApp.source === "Flatpak")
                text: "Cache leeren"
                onClicked: {
                    if (backend && root.detailApp) {
                        var freed = backend.clearFlatpakCache(root.detailApp.app_id)
                        root.toastRequested(freed > 0 ? ("Cache geleert (" + root.fmtBytes(freed) + " frei)") : "Cache ist bereits leer", false)
                    }
                }
            }
            PillButton {
                visible: !!(root.detailApp && (root.detailApp.app_id || root.detailApp.pkg))
                text: "Kennung kopieren"
                onClicked: {
                    var idStr = root.detailApp.app_id || root.detailApp.pkg || ""
                    if (backend && backend.copyText(idStr))
                        root.toastRequested("Kennung kopiert", false)
                }
            }
            PillButton {
                visible: !!(root.detailApp && root.detailApp.desktop && root.detailApp.desktop.length > 0)
                text: "Ordner öffnen"
                onClicked: if (backend) backend.openParentPath(root.detailApp.desktop)
            }
            Item { Layout.fillWidth: true }
            PillButton { text: "Schließen"; onClicked: detailDialog.reject() }
            PrimaryButton {
                visible: root.detailApp !== null && root.hasUpdate(root.detailApp)
                text: "Aktualisieren"
                enabled: !(backend && backend.operationBusy)
                onClicked: {
                    root.updateApp(root.detailApp)
                    detailDialog.reject()
                }
            }
            PrimaryButton {
                visible: root.detailApp !== null
                text: "Öffnen"
                onClicked: {
                    root.launch(root.detailApp)
                    detailDialog.reject()
                }
            }
        }
    }

    onDetailAppChanged: {
        if (detailApp) {
            root.detailPermissions = []
            if (detailApp.source === "Flatpak" && backend) {
                root.detailPermissionsLoading = true
                backend.fetchFlatpakPermissions(detailApp.app_id, detailApp.scope || "user")
            } else {
                root.detailPermissionsLoading = false
            }
            detailDialog.open()
        }
    }

    // ------------------------------------------------------------ Detail Entdecken
    GlassDialog {
        id: storeDetailDialog
        title: root.storeDetailApp ? root.storeDetailApp.name : ""
        onClosed: root.storeDetailApp = null
        ColumnLayout {
            anchors.fill: parent
            spacing: 10
            RowLayout {
                spacing: 12
                AppIcon {
                    iconName: root.storeDetailApp ? root.storeDetailApp.app_id : ""
                    label: root.storeDetailApp ? (root.storeDetailApp.name || root.storeDetailApp.app_id) : ""
                    iconSize: 54
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: root.storeDetailApp ? (root.storeDetailApp.name || root.storeDetailApp.app_id) : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(17 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Text {
                        text: root.storeDetailApp
                            ? (root.storeDetailApp.source === "Flatpak" ? "App · isoliert und aktuell" : "Aus den offiziellen Quellen deines Systems")
                            : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                }
            }
            Text {
                visible: !!(root.storeDetailApp && root.storeDetailApp.desc && root.storeDetailApp.desc.length > 0)
                text: root.storeDetailApp ? root.storeDetailApp.desc : ""
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(13 * Theme.fontScale)
                color: Theme.textPrimary
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Text {
                visible: !!(root.storeDetailApp && root.storeDetailApp.recommended)
                text: root.storeDetailApp ? (root.storeDetailApp.recommend_reason || "Empfohlen für dein System.") : ""
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.ok
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Text {
                visible: !!(backend && backend.installer.busy) && root.installingAppId.length > 0
                text: "Installation läuft …"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.accent
            }
        }
        footer: RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            PillButton { text: "Abbrechen"; onClicked: storeDetailDialog.reject() }
            PrimaryButton {
                visible: root.storeDetailApp !== null && !root.storeDetailApp.installed
                text: (backend && backend.installer.busy) && root.installingAppId === (root.storeDetailApp ? root.storeDetailApp.app_id : "")
                    ? "Installiere …" : "Installieren"
                enabled: !(backend && backend.installer.busy)
                busy: !!(backend && backend.installer.busy) && root.installingAppId === (root.storeDetailApp ? root.storeDetailApp.app_id : "")
                onClicked: {
                    root.installingAppId = root.storeDetailApp.app_id
                    backend.installer.start_install_app(
                        root.storeDetailApp.source, root.storeDetailApp.app_id,
                        root.storeDetailApp.remote || "flathub")
                }
            }
            Rectangle {
                visible: root.storeDetailApp !== null && root.storeDetailApp.installed
                implicitWidth: okTxt.implicitWidth + 22
                implicitHeight: 34
                radius: 17
                color: Qt.alpha(Theme.ok, 0.16)
                Text {
                    id: okTxt
                    anchors.centerIn: parent
                    text: "Installiert ✓"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13 * Theme.fontScale)
                    font.weight: Font.Medium
                    color: Theme.ok
                }
            }
        }
    }

    onStoreDetailAppChanged: if (storeDetailApp) storeDetailDialog.open()
        else storeDetailDialog.close()

    // ------------------------------------------------------------ Deinstallieren
    GlassDialog {
        id: uninstallDialog
        title: "App entfernen"
        onClosed: root.uninstallApp = null
        ColumnLayout {
            anchors.fill: parent
            spacing: 10

            Text {
                text: root.uninstallApp ? "„" + root.uninstallApp.name + "“ wirklich entfernen?" : ""
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(15 * Theme.fontScale)
                font.weight: Font.Medium
                color: Theme.textPrimary
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Text {
                visible: !!(root.uninstallPreview && root.uninstallPreview.error)
                text: root.uninstallPreview ? String(root.uninstallPreview.error) : ""
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.danger
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Text {
                visible: !!(root.uninstallPreview && root.uninstallPreview.blocked_by && root.uninstallPreview.blocked_by.length > 0)
                text: "Entfernen ist nicht möglich: Diese App wird noch vom System gebraucht (" +
                      (root.uninstallPreview ? root.uninstallPreview.blocked_by.join(", ") : "") + ")."
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.danger
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Text {
                visible: !root.uninstallPreview
                text: "Wird geprüft …"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.textSecondary
            }
            Text {
                visible: !!(root.uninstallPreview && root.uninstallPreview.blocked_by && root.uninstallPreview.blocked_by.length === 0)
                text: "Ungenutzte Abhängigkeiten werden danach automatisch mitbereinigt."
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.textSecondary
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            ColumnLayout {
                visible: !!(root.uninstallPreview && root.uninstallPreview.data_paths && root.uninstallPreview.data_paths.length > 0)
                Layout.fillWidth: true
                spacing: 4
                AppleCheckBox {
                    text: "App-Daten und Einstellungen ebenfalls löschen"
                    checked: root.deleteData
                    onToggled: (on) => root.deleteData = on
                }
                Repeater {
                    model: root.uninstallPreview ? root.uninstallPreview.data_paths : []
                    delegate: RowLayout {
                        required property var modelData
                        Layout.leftMargin: 28
                        Text {
                            text: modelData.path
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(11 * Theme.fontScale)
                            color: Theme.textSecondary
                            Layout.fillWidth: true
                            elide: Text.ElideMiddle
                        }
                        Text {
                            text: root.fmtBytes(modelData.size || 0)
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(11 * Theme.fontScale)
                            color: Theme.textSecondary
                        }
                    }
                }
            }
        }
        footer: RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            PillButton { text: "Abbrechen"; onClicked: uninstallDialog.reject() }
            PrimaryButton {
                text: "Deinstallieren"
                enabled: !!(root.uninstallPreview
                         && root.uninstallPreview.blocked_by
                         && root.uninstallPreview.blocked_by.length === 0
                         && !backend.installer.busy)
                onClicked: {
                    if (root.uninstallApp && root.uninstallPreview)
                        backend.installer.start_uninstall(root.uninstallApp, root.uninstallPreview, root.deleteData)
                    uninstallDialog.accept()
                }
            }
        }
    }

    onUninstallAppChanged: {
        if (uninstallApp) uninstallDialog.open()
        else uninstallDialog.close()
    }

    // ------------------------------------------------------------ Batch
    GlassDialog {
        id: batchUninstallDialog
        title: "Ausgewählte Apps entfernen"
        visible: root.batchDialogOpen
        onClosed: root.batchDialogOpen = false

        ColumnLayout {
            anchors.fill: parent
            spacing: 10
            Text {
                text: !root.batchPreview
                    ? "Wird geprüft …"
                    : root.batchPreview.error
                      ? String(root.batchPreview.error)
                      : (root.batchPreview.removable_count || 0) + " von " + (root.batchPreview.count || 0) + " Apps können entfernt werden."
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(14 * Theme.fontScale)
                font.weight: Font.Medium
                color: Theme.textPrimary
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Text {
                visible: !!(root.batchPreview && root.batchPreview.blocked_by && root.batchPreview.blocked_by.length > 0)
                text: "Übersprungen (geschützt oder noch gebraucht): " +
                      (root.batchPreview && root.batchPreview.blocked_by ? root.batchPreview.blocked_by.join(" · ") : "")
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.warn
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Text {
                visible: !!(root.batchPreview && root.batchPreview.removable_count > 0)
                text: "Alle zugehörigen ungenutzten Abhängigkeiten werden anschließend automatisch mitbereinigt."
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.textSecondary
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            AppleCheckBox {
                visible: !!(root.batchPreview && root.batchPreview.data_paths && root.batchPreview.data_paths.length > 0)
                text: "App-Daten & Einstellungen mitlöschen (" +
                      root.fmtBytes(root.batchPreview ? root.batchPreview.data_size : 0) + ")"
                checked: root.deleteData
                onToggled: (on) => root.deleteData = on
            }
        }
        footer: RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            PillButton {
                text: "Abbrechen"
                onClicked: {
                    root.batchDialogOpen = false
                    batchUninstallDialog.reject()
                }
            }
            PrimaryButton {
                text: "Jetzt deinstallieren"
                enabled: !!(root.batchPreview && root.batchPreview.removable_count > 0 && !(backend && backend.installer.busy))
                onClicked: {
                    if (root.batchPreview && root.batchPreview.removable_count > 0)
                        backend.installer.start_uninstall_batch(root.batchPreview, root.deleteData)
                    root.batchDialogOpen = false
                    batchUninstallDialog.accept()
                }
            }
        }
    }
}
