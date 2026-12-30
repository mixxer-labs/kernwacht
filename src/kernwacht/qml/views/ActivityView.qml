import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import "../components"
import Kernwacht

// Task-Manager im ruhigen macOS-Aktivitätsanzeige-Stil:
// CPU, RAM, Speicher, Telemetrie-Leiste (Netz, Disk I/O, GPU, Laufzeit),
// Speicher-Assistent (reclaimableList), gebündelte Apps & Hintergrunddienste.
ColumnLayout {
    id: root
    spacing: 12

    signal toastRequested(string msg, bool isError)

    property bool paused: false
    readonly property bool needsTicks: !root.paused
    property int nowTick: 0
    readonly property int standAgeSec: {
        root.nowTick
        if (!root.snap || !root.snap.ts) return 0
        var age = Math.floor(Date.now() / 1000) - Math.floor(root.snap.ts)
        return age > 0 ? age : 0
    }

    Timer {
        interval: 1000
        running: root.paused
        repeat: true
        onTriggered: root.nowTick++
    }

    property var snap: ({})
    property string tab: "apps"          // apps | background
    property var expanded: ({})
    property var killTarget: null        // {name, pids:[...]}
    property bool killForce: false
    property string appSearch: ""
    property string appSort: "cpu"       // cpu | mem | name
    property string bgSearch: ""
    property string bgSort: "cpu"        // cpu | mem
    property bool reclaimExpanded: false
    property var reclaimSel: ({})

    readonly property var appGroups: root.toArr(root.snap.app_groups)
    readonly property var procs: root.toArr(root.snap.procs)
    readonly property bool hasData: root.snap && root.snap.ts !== undefined
    readonly property var cpu: snap.cpu || ({})
    readonly property var mem: snap.mem || ({})
    readonly property var net: snap.net || ({})
    readonly property var diskIo: snap.disk_io || ({})
    readonly property var gpus: root.toArr(snap.gpu)
    readonly property var sysInfo: snap.system || ({})
    readonly property var disks: root.toArr(snap.disks)
    readonly property var rootDisk: {
        for (var i = 0; i < root.disks.length; i++)
            if (root.disks[i].mount === "/") return root.disks[i]
        return root.disks.length > 0 ? root.disks[0] : ({})
    }
    readonly property var insights: backend ? root.toArr(backend.insightsList) : []
    readonly property var reclaimables: backend ? root.toArr(backend.reclaimableList) : []

    readonly property var userGroups: {
        var out = []
        for (var i = 0; i < root.appGroups.length; i++)
            if (root.appGroups[i].kind === "app") out.push(root.appGroups[i])
        var q = root.appSearch.trim().toLowerCase()
        if (q.length > 0)
            out = out.filter(function (g) {
                return (g.name || "").toLowerCase().indexOf(q) >= 0
                    || root.procsOf(g.id).some(function (p) { return (p.name || "").toLowerCase().indexOf(q) >= 0 })
            })
        out.sort(function (a, b) {
            if (root.appSort === "mem") return (b.rss || 0) - (a.rss || 0)
            if (root.appSort === "name")
                return String(a.name || "").toLowerCase() < String(b.name || "").toLowerCase() ? -1 : 1
            return (b.cpu || 0) - (a.cpu || 0)
        })
        return out
    }
    readonly property var backgroundGroups: {
        var out = []
        for (var i = 0; i < root.appGroups.length; i++)
            if (root.appGroups[i].kind === "system") out.push(root.appGroups[i])
        var q = root.bgSearch.trim().toLowerCase()
        if (q.length > 0)
            out = out.filter(function (g) {
                return (g.name || "").toLowerCase().indexOf(q) >= 0
                    || root.procsOf(g.id).some(function (p) { return (p.name || "").toLowerCase().indexOf(q) >= 0 })
            })
        out.sort(function (a, b) {
            return root.bgSort === "mem" ? (b.rss - a.rss) : (b.cpu - a.cpu)
        })
        return out
    }

    readonly property int selectedReclaimCount: {
        var n = 0
        for (var i = 0; i < root.reclaimables.length; i++)
            if (root.reclaimSel[root.reclaimables[i].pid]) n++
        return n
    }

    Connections {
        target: backend ? backend.monitor : null
        function onTick(s) { root.snap = s }
    }

    function toArr(x) {
        if (!x) return []
        if (Array.isArray(x)) return x
        var out = []
        for (var i = 0; i < x.length; i++) out.push(x[i])
        return out
    }

    function procsOf(groupId) {
        var out = []
        for (var i = 0; i < root.procs.length; i++)
            if (root.procs[i].group === groupId) out.push(root.procs[i])
        return out
    }

    function isExpanded(groupId) { return root.expanded[groupId] === true }

    function toggleExpanded(groupId) {
        var e = Object.assign({}, root.expanded)
        e[groupId] = !e[groupId]
        root.expanded = e
    }

    function fmtGb(bytes) {
        if (bytes === null || bytes === undefined || !bytes) return "0 GB"
        if (bytes >= 1024 * 1024 * 1024) return (bytes / 1024 / 1024 / 1024).toFixed(1).replace(".", ",") + " GB"
        if (bytes >= 1024 * 1024) return (bytes / 1024 / 1024).toFixed(0) + " MB"
        return (bytes / 1024).toFixed(0) + " KB"
    }

    function fmtRate(bps) {
        var v = Number(bps || 0)
        if (v >= 1024 * 1024) return (v / 1024 / 1024).toFixed(1).replace(".", ",") + " MB/s"
        if (v >= 1024) return (v / 1024).toFixed(0) + " KB/s"
        return Math.round(v) + " B/s"
    }

    function fmtUptime(sec) {
        var s = Math.max(0, Math.floor(Number(sec || 0)))
        if (s === 0) return "–"
        var d = Math.floor(s / 86400)
        var h = Math.floor((s % 86400) / 3600)
        var m = Math.floor((s % 3600) / 60)
        if (d > 0) return d + " T " + h + " Std."
        if (h > 0) return h + " Std. " + m + " Min."
        return m + " Min."
    }

    function fmtCpu(v) { return (v || 0).toFixed(1).replace(".", ",") + " %" }

    function cpuWord(v) {
        if (v < 15) return "Ruhig"
        if (v < 60) return "Aktiv"
        return "Stark ausgelastet"
    }

    function groupPids(g) {
        var out = []
        var ps = root.procsOf(g.id)
        for (var i = 0; i < ps.length; i++)
            if (ps[i].is_user && !ps[i].protected) out.push(ps[i].pid)
        if (out.length === 0 && g.pids) {
            var gp = root.toArr(g.pids)
            for (var j = 0; j < gp.length; j++) out.push(gp[j])
        }
        return out
    }

    function killGroup(g, force) {
        var pids = root.groupPids(g)
        if (pids.length === 0) {
            root.toastRequested("„" + g.name + "“ kann nicht beendet werden.", true)
            return
        }
        root.killTarget = { name: g.name, pids: pids }
        root.killForce = force
        killDialog.open()
    }

    function killOne(p, force) {
        root.killTarget = { name: p.name, pids: [p.pid] }
        root.killForce = force
        killDialog.open()
    }

    function setPriority(p, niceVal, label) {
        if (!backend) return
        var ok = backend.renice(p.pid, niceVal)
        root.toastRequested(
            ok ? "Priorität von „" + p.name + "“ auf " + label + " gesetzt"
               : "Priorität von „" + p.name + "“ konnte nicht geändert werden",
            !ok)
    }

    function reclaimSelected() {
        if (!backend) return
        var pids = []
        for (var i = 0; i < root.reclaimables.length; i++) {
            var pid = root.reclaimables[i].pid
            if (root.reclaimSel[pid]) pids.push(pid)
        }
        if (pids.length === 0) return
        var res = backend.reclaimProcesses(pids)
        root.reclaimSel = ({})
        var closed = res && res.closed ? res.closed : 0
        var freed = res && res.freed_bytes ? root.fmtGb(res.freed_bytes) : ""
        root.toastRequested(
            closed > 0
                ? (closed === 1 ? "1 Prozess beendet" : closed + " Prozesse beendet") + (freed ? " (" + freed + " freigegeben)" : "")
                : "Kein Prozess konnte beendet werden",
            closed === 0)
    }

    // ------------------------------------------------------------ Kopf
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 16
        spacing: 10

        ColumnLayout {
            spacing: 1
            Text {
                text: "Task-Manager"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(22 * Theme.fontScale)
                font.weight: Font.Bold
                color: Theme.textPrimary
            }
            Text {
                text: root.hasData
                    ? (root.userGroups.length === 1 ? "1 App geöffnet" : root.userGroups.length + " Apps geöffnet")
                        + " · " + root.procs.length + (root.procs.length === 1 ? " Prozess läuft" : " Prozesse laufen")
                    : "Wird geladen …"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.textSecondary
            }
        }
        Item { Layout.fillWidth: true }
        SegmentedControl {
            model: ["Geöffnete Apps", "Hintergrund"]
            currentIndex: root.tab === "background" ? 1 : 0
            onSelected: (i) => root.tab = i === 1 ? "background" : "apps"
        }
        PillButton {
            text: root.paused ? "Fortsetzen" : "Pausieren"
            selected: root.paused
            onClicked: root.paused = !root.paused
        }
        Text {
            visible: root.paused
            text: "Stand vor " + root.standAgeSec + " s"
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(11.5 * Theme.fontScale)
            color: Theme.warn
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

            // ------------------------------------------------------------ Hinweise (alle Insights)
            Repeater {
                model: root.tab === "apps" ? root.insights : []
                delegate: Card {
                    required property var modelData
                    Layout.fillWidth: true
                    contentMargins: 13
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Rectangle {
                            width: 8; height: 8; radius: 4
                            color: modelData.severity === "info" ? Theme.accent : Theme.warn
                            Layout.alignment: Qt.AlignVCenter
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                visible: !!(modelData.title && modelData.title.length > 0)
                                text: modelData.title || ""
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12.5 * Theme.fontScale)
                                font.weight: Font.DemiBold
                                color: Theme.textPrimary
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData.text || ""
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                color: Theme.textSecondary
                                wrapMode: Text.WordWrap
                            }
                        }
                        PillButton {
                            visible: modelData.id && String(modelData.id).indexOf("disk-") === 0
                            text: "Aufräumen"
                            onClicked: if (backend) backend.requestView(3)
                        }
                        PillButton {
                            visible: !!(modelData.actions && modelData.actions.length > 0)
                            text: modelData.actions && modelData.actions.length > 0 ? modelData.actions[0].label : ""
                            onClicked: {
                                var acts = modelData.actions
                                if (acts && acts.length > 0 && acts[0].id === "terminate") {
                                    var pids = root.toArr(acts[0].payload)
                                    var done = 0
                                    for (var i = 0; i < pids.length; i++)
                                        if (backend.killProc(pids[i], false)) done++
                                    root.toastRequested(done > 0 ? "App beendet" : "App konnte nicht beendet werden", done === 0)
                                }
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ 3 Haupt-Kennzahlen
            GridLayout {
                Layout.fillWidth: true
                columns: root.width >= 760 ? 3 : 1
                columnSpacing: 12
                rowSpacing: 12

                // CPU
                Card {
                    glass: true
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentMargins: 16
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "Prozessor (CPU)"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(14 * Theme.fontScale)
                                font.weight: Font.DemiBold
                                color: Theme.textPrimary
                                Layout.fillWidth: true
                            }
                            Text {
                                text: (root.cpu.percent || 0).toFixed(0).replace(".", ",") + " %"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(22 * Theme.fontScale)
                                font.weight: Font.DemiBold
                                color: (root.cpu.percent || 0) > 85 ? Theme.warn : Theme.textPrimary
                            }
                        }
                        Sparkline {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 42
                            values: root.toArr(root.cpu.history)
                            lineColor: (root.cpu.percent || 0) > 85 ? Theme.warn : Theme.accent
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: root.cpuWord(root.cpu.percent || 0)
                                    + (root.cpu.cores ? " · " + root.cpu.cores + " Kerne" : "")
                                    + (root.cpu.freq_mhz ? " · " + (root.cpu.freq_mhz / 1000).toFixed(1).replace(".", ",") + " GHz" : "")
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11.5 * Theme.fontScale)
                                color: Theme.textSecondary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                visible: root.cpu.temp !== null && root.cpu.temp !== undefined
                                text: root.cpu.temp !== null && root.cpu.temp !== undefined
                                    ? root.cpu.temp.toFixed(0) + " °C" : ""
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11.5 * Theme.fontScale)
                                color: root.cpu.temp > 85 ? Theme.warn : Theme.textSecondary
                            }
                        }
                    }
                }

                // RAM
                Card {
                    glass: true
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentMargins: 16
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "Arbeitsspeicher"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(14 * Theme.fontScale)
                                font.weight: Font.DemiBold
                                color: Theme.textPrimary
                                Layout.fillWidth: true
                            }
                            Text {
                                text: (root.mem.percent || 0).toFixed(0) + " %"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(22 * Theme.fontScale)
                                font.weight: Font.DemiBold
                                color: (root.mem.percent || 0) > 85 ? Theme.warn : Theme.textPrimary
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 8
                            radius: 4
                            color: Theme.surfaceControl
                            clip: true
                            Rectangle {
                                height: parent.height
                                width: parent.width * (root.mem.total_kb ? Math.min(1, (root.mem.used_kb || 0) / root.mem.total_kb) : 0)
                                radius: 4
                                color: (root.mem.percent || 0) > 85 ? Theme.warn : Theme.accent
                                Behavior on width { NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingSmooth } }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.fmtGb((root.mem.used_kb || 0) * 1024) + " von "
                                + root.fmtGb((root.mem.total_kb || 0) * 1024) + " genutzt"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(11.5 * Theme.fontScale)
                            color: Theme.textSecondary
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.mem.swap_total_kb > 0
                                ? "Frei: " + root.fmtGb((root.mem.available_kb || 0) * 1024)
                                    + " · Swap" + (root.mem.zram ? " (zRAM)" : "") + ": "
                                    + root.fmtGb((root.mem.swap_used_kb || 0) * 1024)
                                : "Frei: " + root.fmtGb((root.mem.available_kb || 0) * 1024)
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(11 * Theme.fontScale)
                            color: Theme.textTertiary
                            elide: Text.ElideRight
                        }
                    }
                }

                // Speicher
                Card {
                    glass: true
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentMargins: 16
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "Speicher"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(14 * Theme.fontScale)
                                font.weight: Font.DemiBold
                                color: Theme.textPrimary
                                Layout.fillWidth: true
                            }
                            Text {
                                text: root.rootDisk.percent !== undefined ? root.rootDisk.percent.toFixed(0) + " %" : "–"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(22 * Theme.fontScale)
                                font.weight: Font.DemiBold
                                color: (root.rootDisk.percent || 0) > 90 ? Theme.warn : Theme.textPrimary
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 8
                            radius: 4
                            color: Theme.surfaceControl
                            clip: true
                            Rectangle {
                                height: parent.height
                                width: parent.width * Math.min(1, (root.rootDisk.percent || 0) / 100)
                                radius: 4
                                color: (root.rootDisk.percent || 0) > 90 ? Theme.warn : Theme.teal
                                Behavior on width { NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingSmooth } }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.rootDisk.total
                                ? root.fmtGb(root.rootDisk.used || 0) + " von " + root.fmtGb(root.rootDisk.total) + " belegt"
                                : "Speicherplatz wird ermittelt …"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(11.5 * Theme.fontScale)
                            color: Theme.textSecondary
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: (root.rootDisk.free ? "Frei: " + root.fmtGb(root.rootDisk.free) : "")
                                + (root.snap.nvme_temp !== null && root.snap.nvme_temp !== undefined
                                    ? " · SSD " + root.snap.nvme_temp.toFixed(0) + " °C" : "")
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(11 * Theme.fontScale)
                            color: Theme.textTertiary
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Kompakte Telemetrie-Leiste
            Card {
                visible: root.hasData
                Layout.fillWidth: true
                contentMargins: 13
                Flow {
                    Layout.fillWidth: true
                    spacing: 20

                    ColumnLayout {
                        spacing: 1
                        Text {
                            text: "Netzwerk"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(10.5 * Theme.fontScale)
                            color: Theme.textTertiary
                        }
                        Text {
                            text: "↓ " + root.fmtRate(root.net.rx_bps) + "   ↑ " + root.fmtRate(root.net.tx_bps)
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12.5 * Theme.fontScale)
                            font.weight: Font.Medium
                            color: Theme.textPrimary
                        }
                    }

                    ColumnLayout {
                        spacing: 1
                        Text {
                            text: "Laufwerk-Aktivität"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(10.5 * Theme.fontScale)
                            color: Theme.textTertiary
                        }
                        Text {
                            text: "Lesen " + root.fmtRate(root.diskIo.read_bps) + " · Schreiben " + root.fmtRate(root.diskIo.write_bps)
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12.5 * Theme.fontScale)
                            font.weight: Font.Medium
                            color: Theme.textPrimary
                        }
                    }

                    ColumnLayout {
                        visible: root.gpus.length > 0
                        spacing: 1
                        Text {
                            text: root.gpus.length > 0 ? (root.gpus[0].name || "Grafikkarte") : "Grafikkarte"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(10.5 * Theme.fontScale)
                            color: Theme.textTertiary
                            elide: Text.ElideRight
                            Layout.maximumWidth: 220
                        }
                        Text {
                            text: {
                                if (root.gpus.length === 0) return ""
                                var g = root.gpus[0]
                                var parts = []
                                if (g.busy !== null && g.busy !== undefined) parts.push(g.busy + " %")
                                if (g.temp !== null && g.temp !== undefined) parts.push(g.temp.toFixed(0) + " °C")
                                if (g.power_mw !== null && g.power_mw !== undefined)
                                    parts.push((g.power_mw / 1000).toFixed(0) + " W")
                                if (g.vram_used && g.vram_total)
                                    parts.push(root.fmtGb(g.vram_used) + "/" + root.fmtGb(g.vram_total))
                                return parts.length ? parts.join(" · ") : "Aktiv"
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12.5 * Theme.fontScale)
                            font.weight: Font.Medium
                            color: Theme.textPrimary
                        }
                    }

                    ColumnLayout {
                        spacing: 1
                        Text {
                            text: "Laufzeit & Kernel"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(10.5 * Theme.fontScale)
                            color: Theme.textTertiary
                        }
                        Text {
                            text: root.fmtUptime(root.sysInfo.uptime_sec)
                                + (root.sysInfo.kernel ? " · " + root.sysInfo.kernel : "")
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12.5 * Theme.fontScale)
                            font.weight: Font.Medium
                            color: Theme.textPrimary
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Speicher-Assistent
            Card {
                visible: root.tab === "apps" && root.reclaimables.length > 0
                Layout.fillWidth: true
                contentMargins: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            text: "Inaktive Speicherfresser gefunden"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(13.5 * Theme.fontScale)
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                        }
                        Text {
                            text: root.reclaimables.length === 1
                                ? "1 Hintergrundprozess belegt auffällig viel Speicher oder CPU."
                                : root.reclaimables.length + " Prozesse belegen auffällig viel Speicher oder CPU."
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(11.5 * Theme.fontScale)
                            color: Theme.textSecondary
                        }
                    }
                    PillButton {
                        text: root.reclaimExpanded ? "Ausblenden" : "Prüfen"
                        count: root.reclaimables.length
                        onClicked: root.reclaimExpanded = !root.reclaimExpanded
                    }
                }

                ColumnLayout {
                    visible: root.reclaimExpanded
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: root.reclaimExpanded ? root.reclaimables : []
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 10
                            AppleCheckBox {
                                accessibleName: modelData.name + " zum Beenden auswählen"
                                checked: !!root.reclaimSel[modelData.pid]
                                onToggled: (on) => {
                                    var o = Object.assign({}, root.reclaimSel)
                                    o[modelData.pid] = on
                                    root.reclaimSel = o
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    text: modelData.name + " (PID " + modelData.pid + ")"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(12.5 * Theme.fontScale)
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: modelData.reason || ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(11 * Theme.fontScale)
                                    color: Theme.textSecondary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                            Text {
                                text: root.fmtGb(modelData.rss)
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                color: Theme.textSecondary
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Item { Layout.fillWidth: true }
                        PillButton {
                            visible: root.selectedReclaimCount > 0
                            text: "Auswahl leeren"
                            onClicked: root.reclaimSel = ({})
                        }
                        PrimaryButton {
                            text: root.selectedReclaimCount === 1
                                ? "1 Prozess beenden"
                                : root.selectedReclaimCount + " Prozesse beenden"
                            enabled: root.selectedReclaimCount > 0
                            onClicked: root.reclaimSelected()
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Geöffnete Apps
            ColumnLayout {
                visible: root.tab === "apps"
                Layout.fillWidth: true
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    AppleSearchField {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 300
                        label: "Geöffnete Apps filtern"
                        placeholderText: "Apps oder Prozesse suchen …"
                        onTextEdited: (t) => root.appSearch = t
                    }
                    Item { Layout.fillWidth: true }
                    PillButton { text: "CPU"; selected: root.appSort === "cpu"; onClicked: root.appSort = "cpu" }
                    PillButton { text: "Speicher"; selected: root.appSort === "mem"; onClicked: root.appSort = "mem" }
                    PillButton { text: "Name"; selected: root.appSort === "name"; onClicked: root.appSort = "name" }
                }

                Card {
                    Layout.fillWidth: true
                    contentSpacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "Geöffnete Apps"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(15 * Theme.fontScale)
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: root.userGroups.length === 1 ? "1 App" : root.userGroups.length + " Apps"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            color: Theme.textSecondary
                        }
                    }

                    Text {
                        visible: root.userGroups.length === 0
                        text: root.hasData
                            ? (root.appSearch.length > 0 ? "Keine passende App gefunden." : "Derzeit laufen keine eigenen Programme.")
                            : "Liste wird gerade erstellt …"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }

                    Repeater {
                        model: root.tab === "apps" ? root.userGroups : []
                        delegate: groupRowComponent
                    }
                }
            }

            // ------------------------------------------------------------ Hintergrund
            ColumnLayout {
                visible: root.tab === "background"
                Layout.fillWidth: true
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    AppleSearchField {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 320
                        label: "Hintergrund-Dienste durchsuchen"
                        placeholderText: "Hintergrund-Dienste durchsuchen …"
                        onTextEdited: (t) => root.bgSearch = t
                    }
                    Item { Layout.fillWidth: true }
                    PillButton { text: "Nach CPU"; selected: root.bgSort === "cpu"; onClicked: root.bgSort = "cpu" }
                    PillButton { text: "Nach Speicher"; selected: root.bgSort === "mem"; onClicked: root.bgSort = "mem" }
                }

                Card {
                    Layout.fillWidth: true
                    contentSpacing: 4
                    Text {
                        text: "Hintergrund & System"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(15 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }
                    Text {
                        text: "Diese Dienste gehören zum Betriebssystem und laufen im Hintergrund. Sie brauchen in der Regel keine Aufmerksamkeit."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: root.backgroundGroups.length === 0
                        text: "Keine Hintergrund-Dienste gefunden."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                    Repeater {
                        model: root.tab === "background" ? root.backgroundGroups : []
                        delegate: groupRowComponent
                    }
                }
            }

            // ------------------------------------------------------------ Weitere Laufwerke
            Card {
                visible: root.disks.length > 1
                Layout.fillWidth: true
                contentSpacing: 8
                Text {
                    text: "Laufwerke"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(15 * Theme.fontScale)
                    font.weight: Font.DemiBold
                    color: Theme.textPrimary
                }
                Repeater {
                    model: root.disks
                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 3
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: modelData.mount || "/"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12.5 * Theme.fontScale)
                                font.weight: Font.Medium
                                color: Theme.textPrimary
                                Layout.fillWidth: true
                                elide: Text.ElideMiddle
                            }
                            Text {
                                text: root.fmtGb(modelData.used) + " / " + root.fmtGb(modelData.total)
                                    + " (" + (modelData.percent || 0).toFixed(0) + " %)"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11.5 * Theme.fontScale)
                                color: Theme.textSecondary
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 5
                            radius: 2.5
                            color: Theme.surfaceControl
                            clip: true
                            Rectangle {
                                height: parent.height
                                width: parent.width * Math.min(1, (modelData.percent || 0) / 100)
                                radius: 2.5
                                color: (modelData.percent || 0) > 90 ? Theme.warn : Theme.teal
                            }
                        }
                    }
                }
            }

            Item { Layout.preferredHeight: 8 }
        }
    }

    // ------------------------------------------------------------ Gruppen-Zeile
    Component {
        id: groupRowComponent
        ColumnLayout {
            id: groupRowRoot
            required property var modelData
            readonly property bool open: root.isExpanded(modelData.id)
            Layout.fillWidth: true
            spacing: 0

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 56
                radius: Theme.radiusSmall
                color: rowMa.containsMouse ? Theme.surfaceHover : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.animFastMs; easing.type: Theme.easingSmooth } }

                RowLayout {
                    z: 2
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    AppIcon {
                        iconName: modelData.icon || "application-x-executable"
                        label: modelData.name
                        iconSize: 34
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        RowLayout {
                            spacing: 6
                            Text {
                                Layout.fillWidth: true
                                text: modelData.name
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(13 * Theme.fontScale)
                                font.weight: Font.Medium
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                            }
                            Rectangle {
                                visible: modelData.kind === "system" || modelData.protected
                                implicitWidth: badgeText.implicitWidth + 12
                                implicitHeight: 18
                                radius: 9
                                color: Qt.alpha(modelData.kind === "system" ? Theme.textSecondary : Theme.warn, 0.16)
                                Text {
                                    id: badgeText
                                    anchors.centerIn: parent
                                    text: modelData.kind === "system" ? "System" : "Geschützt"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(10 * Theme.fontScale)
                                    font.weight: Font.DemiBold
                                    color: modelData.kind === "system" ? Theme.textSecondary : Theme.warn
                                }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.count + (modelData.count === 1 ? " Prozess" : " Prozesse")
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(11 * Theme.fontScale)
                            color: Theme.textSecondary
                            elide: Text.ElideRight
                        }
                    }

                    Text {
                        text: root.fmtCpu(modelData.cpu)
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textPrimary
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: 58
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Text {
                        text: root.fmtGb(modelData.rss)
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textPrimary
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: 70
                        Layout.alignment: Qt.AlignVCenter
                    }

                    PillButton {
                        visible: modelData.kind === "app" && !modelData.protected
                        text: "Beenden"
                        onClicked: root.killGroup(modelData, false)
                    }
                    DotMenu {
                        visible: modelData.kind === "app" && !modelData.protected
                        accessibleName: "Aktionen für " + modelData.name
                        Layout.alignment: Qt.AlignVCenter
                        Controls.MenuItem {
                            text: "Beenden"
                            onTriggered: root.killGroup(modelData, false)
                        }
                        Controls.MenuItem {
                            text: "Sofort beenden"
                            onTriggered: root.killGroup(modelData, true)
                        }
                    }

                    Text {
                        text: "›"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(18 * Theme.fontScale)
                        color: Theme.textSecondary
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: 16
                        horizontalAlignment: Text.AlignHCenter
                        rotation: groupRowRoot.open ? 90 : 0
                        Behavior on rotation { NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingSmooth } }
                    }
                }

                MouseArea {
                    id: rowMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleExpanded(modelData.id)
                }
            }

            Item {
                Layout.fillWidth: true
                implicitHeight: groupRowRoot.open ? detailCol.implicitHeight : 0
                clip: true
                Behavior on implicitHeight { NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingSmooth } }

                ColumnLayout {
                    id: detailCol
                    width: parent.width
                    spacing: 0

                    Repeater {
                        model: groupRowRoot.open ? root.procsOf(groupRowRoot.modelData.id) : []
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.leftMargin: 50
                            Layout.rightMargin: 10
                            implicitHeight: 34
                            spacing: 8

                            Text {
                                text: modelData.name + "  ·  PID " + modelData.pid
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: root.fmtCpu(modelData.cpu)
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * Theme.fontScale)
                                color: Theme.textSecondary
                                horizontalAlignment: Text.AlignRight
                                Layout.preferredWidth: 54
                            }
                            Text {
                                text: root.fmtGb(modelData.rss)
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * Theme.fontScale)
                                color: Theme.textSecondary
                                horizontalAlignment: Text.AlignRight
                                Layout.preferredWidth: 60
                            }
                            PillButton {
                                text: "Beenden"
                                visible: modelData.is_user
                                onClicked: root.killOne(modelData, false)
                            }
                            DotMenu {
                                visible: modelData.is_user
                                accessibleName: "Optionen für Prozess " + modelData.name
                                Controls.MenuItem {
                                    text: "Priorität: Niedrig (Nice 10)"
                                    onTriggered: root.setPriority(modelData, 10, "Niedrig")
                                }
                                Controls.MenuItem {
                                    text: "Priorität: Normal (Nice 0)"
                                    onTriggered: root.setPriority(modelData, 0, "Normal")
                                }
                                Controls.MenuItem {
                                    text: "Priorität: Etwas höher (Nice -5)"
                                    onTriggered: root.setPriority(modelData, -5, "Etwas höher")
                                }
                                Controls.MenuSeparator {}
                                Controls.MenuItem {
                                    text: "Sofort beenden"
                                    onTriggered: root.killOne(modelData, true)
                                }
                            }
                        }
                    }

                    Text {
                        visible: groupRowRoot.open && root.procsOf(groupRowRoot.modelData.id).length === 0
                        text: "Keine laufenden Prozesse mehr in dieser App."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(11 * Theme.fontScale)
                        color: Theme.textSecondary
                        Layout.leftMargin: 50
                        Layout.bottomMargin: 8
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------ Bestätigung
    GlassDialog {
        id: killDialog
        title: root.killForce ? "Sofort beenden?" : "App beenden?"
        ColumnLayout {
            anchors.fill: parent
            spacing: 8
            Text {
                text: root.killTarget ? "„" + root.killTarget.name + "“ beenden?" : ""
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(15 * Theme.fontScale)
                font.weight: Font.Medium
                color: Theme.textPrimary
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Text {
                text: root.killForce
                    ? "Die App wird sofort beendet. Ungespeicherte Daten gehen verloren."
                    : "Die App bekommt eine Chance, offene Arbeit zu speichern, und wird dann beendet."
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * Theme.fontScale)
                color: Theme.textSecondary
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
        footer: RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            PillButton { text: "Abbrechen"; onClicked: killDialog.reject() }
            PrimaryButton {
                destructive: root.killForce
                text: root.killForce ? "Sofort beenden" : "Beenden"
                onClicked: {
                    if (root.killTarget) {
                        var pids = root.toArr(root.killTarget.pids)
                        var done = 0
                        for (var i = 0; i < pids.length; i++)
                            if (backend.killProc(pids[i], root.killForce)) done++
                        root.toastRequested(
                            done > 0 ? root.killTarget.name + " beendet."
                                     : root.killTarget.name + " konnte nicht beendet werden.",
                            done === 0)
                    }
                    killDialog.accept()
                }
            }
        }
    }
}
