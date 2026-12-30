import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import "../components"
import Kernwacht

// Startseite: Updates. Hero-Statuskarte, verständliche Gruppen mit freier
// Auswahl (Deine Apps · System & Sicherheit · Geräte-Firmware), Verlauf.
ColumnLayout {
    id: root
    spacing: 14

    signal toastRequested(string msg, bool isError)

    property var result: backend ? backend.updates.lastResult || null : null
    property string statusText: ""
    property string errorText: ""
    property string logText: ""
    property bool logVisible: false
    property bool checking: backend ? backend.updates.checking : false
    property bool systemExpanded: false
    property bool rebootDismissed: false
    property bool historyOpen: false
    property var historyEntries: []
    property real checkProgressFrac: 0.0
    property int installTotalSteps: 0
    property int installDoneSteps: 0
    property var selDnf: ({})
    property var selFp: ({})
    property var selFw: ({})
    property var selRuntime: ({})
    property var selTools: ({})
    property var selStandalone: ({})
    property var selAppImage: ({})
    property var appInfo: backend && backend.appUpdate ? backend.appUpdate.info : ({})
    property bool seenWelcome: backend ? backend.settings.value("seen_welcome") === true : false
    property string categoryFilter: "all"   // all | security | apps | runtime | system | tools | standalone | firmware | appimages
    property string updateSearch: ""
    property string historyFilter: "all"    // all | kernwacht | system
    property string historySearch: ""
    property var pinsState: backend ? backend.pinsState : ({ "skipped": {}, "held": {} })
    property bool pinnedExpanded: false
    property var pinDraft: null    // {mode, key, version, label, source}
    property string pinReasonInput: ""
    // Fehlertext blockiert die Anzeige nur, wenn es keine installierbaren Ergebnisse gibt
    readonly property bool hasErrorNoResult: errorText.length > 0 && root.activeTotalCount === 0

    readonly property bool busy: backend ? backend.installer.busy : false
    readonly property real activeProgress: {
        if (checking) return Math.max(0.12, checkProgressFrac)
        if (busy && installTotalSteps > 0) return Math.min(1.0, Math.max(0.08, installDoneSteps / installTotalSteps))
        return 0.0
    }

    // ---- Versionsverwaltung (Überspringen / Pausieren) ---------------------
    function itemPinKey(x, fallbackPrefix, idx) {
        if (!x) return ""
        if (x.id) return String(x.id)
        if (x.ref) return "flatpak-runtime:" + (x.scope || "user") + ":" + x.ref
        if (x.app_id) return "flatpak:" + (x.scope || "user") + ":" + x.app_id
        if (fallbackPrefix === "dnf") return "dnf:" + x.name
        if (fallbackPrefix === "fw") return String(x.id || ("fw" + idx))
        return String(fallbackPrefix) + ":" + String(x.name || idx)
    }

    function itemIsPinned(key, version) {
        var ps = root.pinsState || {}
        var held = ps.held || {}
        var skipped = ps.skipped || {}
        if (held[key]) return true
        var sv = skipped[key]
        if (sv && (!version || String(sv) === String(version))) return true
        return false
    }

    function matchesSearch(label, extra) {
        var q = root.updateSearch.trim().toLowerCase()
        if (!q.length) return true
        return String(label || "").toLowerCase().indexOf(q) >= 0
            || String(extra || "").toLowerCase().indexOf(q) >= 0
    }

    function plural(n, singular, pluralWord) {
        return n + " " + (n === 1 ? singular : pluralWord)
    }

    // ---- abgeleitete Listen (gefiltert + unpin-fähig) ----------------------
    readonly property var rawDnfItems: result && result.dnf ? root.toArr(result.dnf) : []
    readonly property var rawFpItems: result && result.flatpak ? root.toArr(result.flatpak) : []
    readonly property var rawRuntimeItems: result && result.flatpak_runtimes ? root.toArr(result.flatpak_runtimes) : []
    readonly property var rawToolItems: result && result.tools ? root.toArr(result.tools) : []
    readonly property var rawStandaloneItems: result && result.standalone ? root.toArr(result.standalone) : []
    readonly property var rawFwItems: result && result.firmware ? root.toArr(result.firmware) : []
    readonly property var rawAppImageItems: result && result.appimages ? root.toArr(result.appimages) : []

    readonly property var dnfItems: root.rawDnfItems.filter(function (x) {
        return !root.itemIsPinned(root.itemPinKey(x, "dnf", 0), x.version)
    })
    readonly property var appDnfItems: root.dnfItems.filter(function (x) { return x.is_app })
    readonly property var systemDnfItems: root.dnfItems.filter(function (x) { return !x.is_app })
    readonly property var fpItems: root.rawFpItems.filter(function (x) {
        return !root.itemIsPinned(root.itemPinKey(x, "fp", 0), x.version)
    })
    readonly property var runtimeItems: root.rawRuntimeItems.filter(function (x, i) {
        return !root.itemIsPinned(root.itemPinKey(x, "rt", i), x.version)
    })
    readonly property var toolItems: root.rawToolItems.filter(function (x, i) {
        return !root.itemIsPinned(root.itemPinKey(x, "tool", i), x.version)
    })
    readonly property var standaloneItems: root.rawStandaloneItems.filter(function (x, i) {
        return !root.itemIsPinned(root.itemPinKey(x, "standalone", i), x.version)
    })
    readonly property var autoStandaloneItems: root.standaloneItems.filter(function (x) { return !x.manual })
    readonly property var manualStandaloneItems: root.standaloneItems.filter(function (x) { return !!x.manual })
    readonly property var appImageItems: root.rawAppImageItems
    readonly property var skippedSources: result && result.skipped ? root.toArr(result.skipped) : []
    readonly property var fwItems: root.rawFwItems.filter(function (x, i) {
        return !root.itemIsPinned(root.itemPinKey(x, "fw", i), x.release)
    })

    // Gefilterte Ansichts-Listen (Filter-Chip + Suchfeld)
    readonly property var visibleFpItems: (root.categoryFilter === "all" || root.categoryFilter === "apps")
        ? root.fpItems.filter(function (x) { return root.matchesSearch(x.name, x.app_id) }) : []
    readonly property var visibleAppDnfItems: (root.categoryFilter === "all" || root.categoryFilter === "apps" || root.categoryFilter === "security")
        ? root.appDnfItems.filter(function (x) {
            return (root.categoryFilter !== "security" || !!x.security)
                && root.matchesSearch(x.app_name || x.name, x.name)
        }) : []
    readonly property var visibleRuntimeItems: (root.categoryFilter === "all" || root.categoryFilter === "runtime")
        ? root.runtimeItems.filter(function (x) { return root.matchesSearch(x.name, x.ref) }) : []
    readonly property var visibleToolItems: (root.categoryFilter === "all" || root.categoryFilter === "tools")
        ? root.toolItems.filter(function (x) { return root.matchesSearch(x.name, x.source) }) : []
    readonly property var visibleAutoStandalone: (root.categoryFilter === "all" || root.categoryFilter === "standalone")
        ? root.autoStandaloneItems.filter(function (x) { return root.matchesSearch(x.name, x.app) }) : []
    readonly property var visibleManualStandalone: (root.categoryFilter === "all" || root.categoryFilter === "standalone")
        ? root.manualStandaloneItems.filter(function (x) { return root.matchesSearch(x.name, x.app) }) : []
    readonly property var visibleSystemDnfItems: (root.categoryFilter === "all" || root.categoryFilter === "system" || root.categoryFilter === "security")
        ? root.systemDnfItems.filter(function (x) {
            return (root.categoryFilter !== "security" || !!x.security)
                && root.matchesSearch(x.name, x.version)
        }) : []
    readonly property var visibleFwItems: (root.categoryFilter === "all" || root.categoryFilter === "firmware")
        ? root.fwItems.filter(function (x) { return root.matchesSearch(x.name, x.release) }) : []
    readonly property var visibleAppImageItems: (root.categoryFilter === "all" || root.categoryFilter === "appimages")
        ? root.appImageItems.filter(function (x) { return root.matchesSearch(x.name, x.path) }) : []

    readonly property var pinnedList: {
        var out = []
        var ps = root.pinsState || {}
        var held = ps.held || {}
        var skipped = ps.skipped || {}
        Object.keys(held).sort().forEach(function (k) {
            out.push({ key: k, label: held[k] || k, version: "", reason: "held" })
        })
        Object.keys(skipped).sort().forEach(function (k) {
            out.push({ key: k, label: k, version: skipped[k], reason: "skipped" })
        })
        return out
    }

    readonly property int appsCount: root.fpItems.length + root.appDnfItems.length
    readonly property int securityCount: root.dnfItems.filter(function (x) { return x.security }).length
    readonly property int systemTotalSize: {
        var s = 0
        root.systemDnfItems.forEach(function (x) { if (x.size) s += x.size })
        return s
    }
    readonly property int activeTotalCount: root.dnfItems.length + root.fpItems.length
        + root.runtimeItems.length + root.toolItems.length + root.fwItems.length
        + root.autoStandaloneItems.length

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

    function applyResult(res) {
        if (!res) return
        root.result = res
        root.errorText = ""
        root.rebootDismissed = false
        var d = {}
        if (res.dnf) root.toArr(res.dnf).forEach(function (x) { d[x.name] = true })
        root.selDnf = d
        var f = {}
        if (res.flatpak) root.toArr(res.flatpak).forEach(function (x) { f[x.scope + ":" + x.app_id] = true })
        root.selFp = f
        var w = {}
        if (res.firmware) root.toArr(res.firmware).forEach(function (x, i) { w[x.id || ("fw" + i)] = true })
        root.selFw = w
        var r = {}
        if (res.flatpak_runtimes) root.toArr(res.flatpak_runtimes).forEach(function (x, i) {
            r[x.id || (x.scope + ":" + x.ref)] = true
        })
        root.selRuntime = r
        var t = {}
        if (res.tools) root.toArr(res.tools).forEach(function (x, i) {
            t[x.id || (x.source + ":" + x.name)] = true
        })
        root.selTools = t
        var sa = {}
        if (res.standalone) root.toArr(res.standalone).forEach(function (x, i) {
            if (!x.manual) sa[root.standaloneKey(x, i)] = true
        })
        root.selStandalone = sa
        var ai = {}
        if (res.appimages) root.toArr(res.appimages).forEach(function (x, i) {
            if (!x.manual) ai[root.appImageKey(x, i)] = true
        })
        root.selAppImage = ai
    }

    function fmtBytes(bytes) {
        if (bytes === null || bytes === undefined || !bytes) return ""
        var n = bytes, units = ["B", "KB", "MB", "GB", "TB"]
        var i = 0
        while (n >= 1024 && i < units.length - 1) { n /= 1024; i++ }
        return (i === 0 ? n.toFixed(0) : n.toFixed(1).replace(".", ",")) + " " + units[i]
    }

    function fmtWhen(ts) {
        if (!ts) return ""
        var d = new Date(ts * 1000)
        var now = new Date()
        var sameDay = d.toDateString() === now.toDateString()
        var yesterday = new Date(now); yesterday.setDate(now.getDate() - 1)
        var prefix = sameDay ? "heute" : (d.toDateString() === yesterday.toDateString() ? "gestern" : "am " + d.toLocaleDateString(Qt.locale(), "d. MMMM"))
        var hh = ("0" + d.getHours()).slice(-2), mm = ("0" + d.getMinutes()).slice(-2)
        return "Zuletzt geprüft: " + prefix + ", " + hh + ":" + mm + " Uhr"
    }

    function totalSelected() {
        var n = Object.keys(selDnf).filter(function (k) { return selDnf[k] }).length
        n += Object.keys(selFp).filter(function (k) { return selFp[k] }).length
        n += Object.keys(selFw).filter(function (k) { return selFw[k] }).length
        n += Object.keys(selRuntime).filter(function (k) { return selRuntime[k] }).length
        n += Object.keys(selTools).filter(function (k) { return selTools[k] }).length
        n += Object.keys(selStandalone).filter(function (k) { return selStandalone[k] }).length
        n += Object.keys(selAppImage).filter(function (k) { return selAppImage[k] }).length
        return n
    }

    function sumSelectedSize() {
        var t = 0
        root.dnfItems.forEach(function (x) { if (selDnf[x.name] && x.size) t += x.size })
        root.fpItems.forEach(function (x) { if (selFp[x.scope + ":" + x.app_id] && x.size) t += x.size })
        root.fwItems.forEach(function (x, i) { if (selFw[x.id || ("fw" + i)] && x.size) t += x.size })
        root.runtimeItems.forEach(function (x, i) { if (selRuntime[root.runtimeKey(x, i)] && x.size) t += x.size })
        root.toolItems.forEach(function (x, i) { if (selTools[root.toolKey(x, i)] && x.size) t += x.size })
        return t
    }

    function allSelected() {
        return result && root.activeTotalCount > 0 && totalSelected() >= root.activeTotalCount
    }

    function openHistory() {
        root.historyEntries = []
        root.historySearch = ""
        root.historyFilter = "all"
        if (backend) backend.historyTimelineAsync()
        historyDialog.open()
    }

    function resetFilters() {
        root.categoryFilter = "all"
        root.updateSearch = ""
    }

    readonly property int visibleTotalCount: root.visibleFpItems.length + root.visibleAppDnfItems.length
        + root.visibleRuntimeItems.length + root.visibleToolItems.length
        + root.visibleAutoStandalone.length + root.visibleManualStandalone.length
        + root.visibleSystemDnfItems.length + root.visibleFwItems.length
        + root.visibleAppImageItems.length

    function selectAll(on) {
        var d = {}
        root.dnfItems.forEach(function (x) { d[x.name] = on })
        root.selDnf = d
        var f = {}
        root.fpItems.forEach(function (x) { f[x.scope + ":" + x.app_id] = on })
        root.selFp = f
        var w = {}
        root.fwItems.forEach(function (x, i) { w[x.id || ("fw" + i)] = on })
        root.selFw = w
        var r = {}
        root.runtimeItems.forEach(function (x, i) {
            r[x.id || (x.scope + ":" + x.ref)] = on
        })
        root.selRuntime = r
        var t = {}
        root.toolItems.forEach(function (x, i) {
            t[x.id || (x.source + ":" + x.name)] = on
        })
        root.selTools = t
        var sa = {}
        root.autoStandaloneItems.forEach(function (x, i) {
            sa[root.standaloneKey(x, i)] = on
        })
        root.selStandalone = sa
        var ai = {}
        root.appImageItems.forEach(function (x, i) {
            if (!x.manual) ai[root.appImageKey(x, i)] = on
        })
        root.selAppImage = ai
    }

    function toggleDnf(name) {
        var o = Object.assign({}, selDnf); o[name] = !o[name]; selDnf = o
    }
    function toggleFp(key) {
        var o = Object.assign({}, selFp); o[key] = !o[key]; selFp = o
    }
    function toggleFw(key) {
        var o = Object.assign({}, selFw); o[key] = !o[key]; selFw = o
    }
    function runtimeKey(x, i) { return x.id || (x.scope + ":" + x.ref) }
    function toolKey(x, i) { return x.id || (x.source + ":" + x.name) }
    function toggleRuntime(key) {
        var o = Object.assign({}, selRuntime); o[key] = !o[key]; selRuntime = o
    }
    function toggleTool(key) {
        var o = Object.assign({}, selTools); o[key] = !o[key]; selTools = o
    }
    function standaloneKey(x, i) { return x.id || ("standalone:" + (x.app || x.name || i)) }
    function appImageKey(x, i) { return x.id || ("appimage:" + (x.path || i)) }
    function toggleAppImage(key) {
        var o = Object.assign({}, selAppImage); o[key] = !o[key]; selAppImage = o
    }
    function toggleStandalone(key) {
        var o = Object.assign({}, selStandalone); o[key] = !o[key]; selStandalone = o
    }
    function setGroupStandalone(items, on) {
        var o = Object.assign({}, selStandalone)
        items.forEach(function (x, i) { o[root.standaloneKey(x, i)] = on })
        selStandalone = o
    }
    function setGroupRuntime(items, on) {
        var o = Object.assign({}, selRuntime)
        items.forEach(function (x, i) { o[root.runtimeKey(x, i)] = on })
        selRuntime = o
    }
    function setGroupTools(items, on) {
        var o = Object.assign({}, selTools)
        items.forEach(function (x, i) { o[root.toolKey(x, i)] = on })
        selTools = o
    }
    function sourceLabel(source) {
        var map = { "npm": "npm", "cargo": "Cargo", "rustup": "rustup", "pipx": "pipx", "snap": "Snap" }
        return map[source] || source
    }
    function selectOnlySecurity() {
        var d = {}
        root.dnfItems.forEach(function (x) { if (x.security) d[x.name] = true })
        root.selDnf = d
        root.selFp = ({})
        root.selFw = ({})
        root.selRuntime = ({})
        root.selTools = ({})
        root.selStandalone = ({})
        root.selAppImage = ({})
        if (root.totalSelected() > 0) installConfirmDialog.open()
    }
    function selectOnlyApps() {
        var d = {}, f = {}, sa = {}
        root.appDnfItems.forEach(function (x) { d[x.name] = true })
        root.fpItems.forEach(function (x) { f[x.scope + ":" + x.app_id] = true })
        root.autoStandaloneItems.forEach(function (x, i) { sa[root.standaloneKey(x, i)] = true })
        root.selDnf = d
        root.selFp = f
        root.selFw = ({})
        root.selRuntime = ({})
        root.selTools = ({})
        root.selStandalone = sa
        root.selAppImage = ({})
        root.toastRequested("Nur Apps ausgewählt (" + root.totalSelected() + ")", false)
    }
    function selectOnlyTools() {
        var t = {}
        root.toolItems.forEach(function (x, i) { t[root.toolKey(x, i)] = true })
        root.selDnf = ({})
        root.selFp = ({})
        root.selFw = ({})
        root.selRuntime = ({})
        root.selTools = t
        root.selStandalone = ({})
        root.selAppImage = ({})
        root.toastRequested("Nur Werkzeuge ausgewählt (" + root.totalSelected() + ")", false)
    }
    function skipVersionFor(key, version, label, source) {
        if (!key) return
        root.pinDraft = { mode: "skip", key: key, version: version || "", label: label || key, source: source || "" }
        root.pinReasonInput = ""
        pinReasonDialog.open()
    }
    function holdFor(key, label, source) {
        if (!key) return
        root.pinDraft = { mode: "hold", key: key, version: "", label: label || key, source: source || "" }
        root.pinReasonInput = ""
        pinReasonDialog.open()
    }
    function unpinKey(key) {
        if (!backend || !key) return
        backend.unpinUpdateItem(key)
        root.toastRequested("Wieder aktiviert", false)
    }
    function copyUpdateSummary() {
        if (!backend || !result) return
        var lines = ["Kernwacht Update-Übersicht (" + root.activeTotalCount + " offen)"]
        root.fpItems.forEach(function (x) { lines.push("- Flatpak: " + x.name + " → " + x.version) })
        root.appDnfItems.forEach(function (x) { lines.push("- App: " + (x.app_name || x.name) + " → " + x.version) })
        root.systemDnfItems.forEach(function (x) { lines.push("- System: " + x.name + " → " + x.version + (x.security ? " [Sicherheit]" : "")) })
        root.toolItems.forEach(function (x) { lines.push("- " + x.source + ": " + x.name + " → " + x.version) })
        root.fwItems.forEach(function (x) { lines.push("- Firmware: " + x.name + " → " + x.release) })
        if (backend.copyText(lines.join("\n")))
            root.toastRequested("Update-Übersicht kopiert", false)
    }
    function setGroupDnf(items, on) {
        var o = Object.assign({}, selDnf)
        items.forEach(function (x) { o[x.name] = on })
        selDnf = o
    }
    function groupAllOn(items, getter) {
        if (!items.length) return false
        return items.every(function (x, i) { return getter(x, i) })
    }

    function install() {
        if (!result || busy || checking) return
        var sel = {
            dnf: Object.keys(selDnf).filter(function (k) { return selDnf[k] }),
            flatpak_user: Object.keys(selFp).filter(function (k) { return selFp[k] && k.indexOf("user:") === 0 })
                .map(function (k) { return k.slice(5) }),
            flatpak_system: Object.keys(selFp).filter(function (k) { return selFp[k] && k.indexOf("system:") === 0 })
                .map(function (k) { return k.slice(7) }),
            firmware: Object.keys(selFw).filter(function (k) { return selFw[k] })
        }
        var runtimeSel = root.runtimeItems.filter(function (x, i) { return !!selRuntime[root.runtimeKey(x, i)] })
        sel.flatpak_runtime_user = runtimeSel.filter(function (x) { return (x.scope || "user") === "user" })
            .map(function (x) { return x.ref }).filter(function (x) { return x && x.length > 0 })
        sel.flatpak_runtime_system = runtimeSel.filter(function (x) { return x.scope === "system" })
            .map(function (x) { return x.ref }).filter(function (x) { return x && x.length > 0 })
        var toolSel = root.toolItems.filter(function (x, i) { return !!selTools[root.toolKey(x, i)] })
        sel.npm = toolSel.filter(function (x) { return x.source === "npm" }).map(function (x) { return x.name })
        sel.cargo = toolSel.filter(function (x) { return x.source === "cargo" }).map(function (x) { return x.name })
        sel.rustup = toolSel.filter(function (x) { return x.source === "rustup" }).map(function (x) { return x.name })
        sel.pipx = toolSel.filter(function (x) { return x.source === "pipx" }).map(function (x) { return x.name })
        var saKeys = []
        root.autoStandaloneItems.forEach(function (x, i) {
            var k = root.standaloneKey(x, i)
            if (selStandalone[k]) saKeys.push(k)
        })
        sel.standalone = saKeys
        var aiKeys = []
        root.appImageItems.forEach(function (x, i) {
            var k = root.appImageKey(x, i)
            if (!x.manual && selAppImage[k]) aiKeys.push(k)
        })
        sel.appimages = aiKeys
        // Firmware: IDs verwenden, Platzhalter (fw0 …) auf "alle bekannten IDs" auflösen
        if (sel.firmware.length > 0 && sel.firmware.every(function (k) { return k.indexOf("fw") === 0 })) {
            sel.firmware = root.fwItems.map(function (x) { return x.id || "" }).filter(function (x) { return x.length > 0 })
            if (sel.firmware.length === 0) sel.firmware = true
        }
        var plan = backend.updates.install_plan(result, sel)
        if (!plan || !plan.steps || !plan.steps.length) {
            toastRequested("Bitte wähle zuerst mindestens ein Update aus.", true)
            return
        }
        // Vor dem Update automatisch einen System-Snapshot anlegen (einstellbar)
        if (backend.snapshots && backend.settings.value("auto_snapshot_before_update") !== false) {
            backend.snapshots.createAsync("Vor Update (" + root.totalSelected() + ")", "preupdate")
        }
        logText = ""
        installTotalSteps = plan.steps.length
        installDoneSteps = 0
        statusText = ""
        backend.installer.start_job(plan.steps, result, "updates")
    }

    function doCheck() {
        if (checking || busy) return
        errorText = ""
        checkProgressFrac = 0.15
        statusText = ""
        backend.updates.check_async(true)
    }

    Component.onCompleted: { if (result) applyResult(result) }

    // ------------------------------------------------------------ Signale
    Connections {
        target: backend ? backend.updates : null
        function onCheckingChanged(c) { root.checking = c }
        function onCheckDone(res) {
            root.checking = false
            root.checkProgressFrac = 1.0
            root.statusText = ""
            root.applyResult(res)
            if (res && res.errors && res.errors.length > 0)
                root.errorText = res.errors.join(" ")
        }
        function onCheckProgress(msg) {
            root.statusText = msg
            if (msg.indexOf("parallel") >= 0) root.checkProgressFrac = 0.18
            else if (msg.indexOf("Systempakete") >= 0) root.checkProgressFrac = 0.30
            else if (msg.indexOf("Flatpak") >= 0) root.checkProgressFrac = 0.45
            else if (msg.indexOf("Firmware") >= 0) root.checkProgressFrac = 0.58
            else if (msg.indexOf("Werkzeuge") >= 0) root.checkProgressFrac = 0.68
            else if (msg.indexOf("eigenständige") >= 0) root.checkProgressFrac = 0.80
            else if (msg.indexOf("AppImages") >= 0) root.checkProgressFrac = 0.92
        }
        function onCheckFailed(msg) {
            root.checking = false
            root.checkProgressFrac = 0.0
            root.statusText = ""
            root.errorText = msg && msg.length > 0 ? msg
                : "Die Suche ist fehlgeschlagen. Bitte prüfe deine Internetverbindung und versuche es erneut."
        }
    }

    Connections {
        target: backend ? backend.installer : null
        function onStepStarted(label) { root.statusText = label }
        function onStepResult(kind, ok) { root.installDoneSteps += 1 }
        function onLog(line) { root.logText += line + "\n" }
        function onAllDone(res) {
            if (!res || res.kind !== "updates") return
            var hasFail = res.failed && res.failed.length > 0
            root.statusText = hasFail
                ? "Einige Updates konnten nicht installiert werden. Details findest du unten."
                : (busy ? "" : "Fertig.")
            if (hasFail && root.logText.length === 0)
                root.logText = "Mindestens ein Schritt ist fehlgeschlagen. Bitte versuche es erneut."
        }
    }

    Connections {
        target: backend ? backend.history : null
        function onTimelineDone(entries) { root.historyEntries = root.toArr(entries) }
    }

    Connections {
        target: backend ? backend : null
        function onPinsChanged() {
            root.pinsState = backend.pinsState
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
            spacing: 14

            // ------------------------------------------------------------ Einheitlicher Kopf
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 16
                spacing: 10
                ColumnLayout {
                    spacing: 1
                    Text {
                        text: "Updates"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(22 * Theme.fontScale)
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }
                    Text {
                        text: (backend && backend.distroShortName ? backend.distroShortName : "Linux")
                            + " · alle Quellen an einem Ort"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                }
                Item { Layout.fillWidth: true }
                PillButton {
                    text: "Verlauf"
                    onClicked: root.openHistory()
                }
            }

            // ------------------------------------------------------------ Begrüßung (nur beim ersten Start)
            Card {
                visible: !root.seenWelcome
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: "Willkommen bei Kernwacht"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(16 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }
                    Text {
                        text: "Hier aktualisierst du alles an einem Ort: Apps, Laufzeiten, Systempakete, Firmware und Werkzeuge. Es wird nichts ohne deine Auswahl installiert – du siehst immer, was sich ändert."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    PillButton {
                        text: "Verstanden"
                        onClicked: {
                            root.seenWelcome = true
                            backend.settings.set("seen_welcome", true)
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Kernwacht-Update verfügbar / automatisch installiert
            Card {
                visible: !!(root.appInfo && (root.appInfo.state === "available" || root.appInfo.state === "installed_pending_restart"))
                Layout.fillWidth: true
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Text {
                        Layout.fillWidth: true
                        text: root.appInfo && root.appInfo.state === "installed_pending_restart"
                            ? "Kernwacht " + (root.appInfo.latest || "") + " wurde automatisch installiert. Starte neu, um die neue Version zu nutzen."
                            : "Kernwacht" + (root.appInfo && root.appInfo.latest ? " " + root.appInfo.latest : "") + " ist verfügbar. Mit geprüfter Prüfsumme und Backup."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(13 * Theme.fontScale)
                        color: Theme.textPrimary
                        wrapMode: Text.WordWrap
                    }
                    PrimaryButton {
                        visible: !!(root.appInfo && root.appInfo.state === "installed_pending_restart")
                        text: "Jetzt neu starten"
                        onClicked: if (backend && backend.appUpdate) backend.appUpdate.restart_now()
                    }
                    PrimaryButton {
                        visible: !!(root.appInfo && root.appInfo.state === "available" && root.appInfo.can_update)
                        text: "Kernwacht aktualisieren"
                        busy: !!(root.appInfo && root.appInfo.installing)
                        onClicked: backend.appUpdate.install_async(false)
                    }
                    PillButton {
                        visible: !!(root.appInfo && root.appInfo.state === "available" && !root.appInfo.can_update)
                        text: "Release-Seite öffnen"
                        onClicked: backend.appUpdate.open_release_page()
                    }
                    PillButton {
                        text: "Details"
                        onClicked: if (backend) backend.requestView(3)
                    }
                }
            }

            // ------------------------------------------------------------ Hero
            Card {
                glass: true
                Layout.fillWidth: true
                contentMargins: 22

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 18

                    // Status-Icon
                    Rectangle {
                        Layout.alignment: Qt.AlignTop
                        width: 54; height: 54; radius: 27
                        color: root.checking ? Qt.alpha(Theme.accent, 0.16)
                             : root.busy ? Qt.alpha(Theme.accent, 0.16)
                             : root.hasErrorNoResult ? Qt.alpha(Theme.danger, 0.14)
                             : (result && root.activeTotalCount > 0) ? Qt.alpha(Theme.accent, 0.16)
                             : Qt.alpha(Theme.ok, 0.15)
                        border.color: root.hasErrorNoResult ? Qt.alpha(Theme.danger, 0.45)
                            : Qt.alpha(Theme.accent, 0.22)
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: root.checking || root.busy ? "⟳"
                                : root.hasErrorNoResult ? "!"
                                : (result && root.activeTotalCount > 0) ? String(root.activeTotalCount) : "✓"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(((result && root.activeTotalCount > 0 && !root.checking && !root.busy) ? 20 : 24) * Theme.fontScale)
                            font.weight: Font.Bold
                            color: root.hasErrorNoResult ? Theme.danger
                                : (result && root.activeTotalCount > 0) || root.checking || root.busy ? Theme.accent : Theme.ok
                        }
                        RotationAnimator on rotation {
                            running: (root.checking || root.busy) && !Theme.reduceMotion
                            from: 0; to: 360; duration: 1400; loops: Animation.Infinite
                            easing.type: Easing.Linear
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Text {
                            text: root.checking ? "Suche nach Updates …"
                                : root.busy ? "Installiere Updates …"
                                : root.hasErrorNoResult ? "Suche fehlgeschlagen"
                                : result === null ? "Bereit zur Prüfung"
                                : root.activeTotalCount > 0
                                    ? root.plural(root.activeTotalCount, "Update verfügbar", "Updates verfügbar")
                                    : "Dein System ist aktuell"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(24 * Theme.fontScale)
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        Text {
                            text: root.busy && statusText.length > 0 ? statusText
                                : root.checking && statusText.length > 0 ? statusText
                                : root.hasErrorNoResult ? root.errorText
                                : result && result.ts ? root.fmtWhen(result.ts)
                                : "Prüft Apps, Laufzeiten, Systempakete, Firmware und Werkzeuge."
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(13 * Theme.fontScale)
                            color: Theme.textSecondary
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        Text {
                            visible: !!(root.errorText.trim().length > 0 && result && root.activeTotalCount > 0 && !root.checking && !root.busy)
                            text: "Einige Quellen konnten nicht geprüft werden: " + root.errorText.trim() + " Die gefundenen Updates kannst du trotzdem installieren."
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            color: Theme.warn
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        Text {
                            visible: !!(result && root.activeTotalCount > 0 && !root.checking && !root.busy)
                            text: {
                                var parts = []
                                if (root.appsCount > 0) parts.push(root.plural(root.appsCount, "App", "Apps"))
                                if (root.runtimeItems.length > 0) parts.push(root.plural(root.runtimeItems.length, "Laufzeit", "Laufzeiten"))
                                if (root.systemDnfItems.length > 0)
                                    parts.push(root.plural(root.systemDnfItems.length, "Systempaket", "Systempakete")
                                        + (root.securityCount > 0 ? " (" + root.securityCount + "× Sicherheit)" : ""))
                                if (root.toolItems.length > 0) parts.push(root.plural(root.toolItems.length, "Werkzeug", "Werkzeuge"))
                                if (root.fwItems.length > 0) parts.push(root.fwItems.length + " Firmware")
                                if (root.autoStandaloneItems.length > 0)
                                    parts.push(root.plural(root.autoStandaloneItems.length, "eigenständige App", "eigenständige Apps"))
                                return parts.join(" · ")
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12.5 * Theme.fontScale)
                            color: Theme.textSecondary
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        Text {
                            visible: !!(result && root.activeTotalCount > 0 && !root.checking && !root.busy)
                            text: "Häkchen wählen die Updates – nichts läuft ohne deinen Klick. Mit ••• kannst du einzelne Versionen überspringen."
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(11.5 * Theme.fontScale)
                            color: Theme.textTertiary
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        Text {
                            visible: !!(root.skippedSources.filter(function (s) { return String(s).trim().length > 0 }).length > 0 && !root.checking && !root.busy)
                            text: "Übersprungen (nicht installiert): " + root.skippedSources.filter(function (s) { return String(s).trim().length > 0 }).join(", ") + "."
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(11 * Theme.fontScale)
                            color: Theme.textTertiary
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                    }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignTop
                        spacing: 8

                        PrimaryButton {
                            Layout.alignment: Qt.AlignRight
                            visible: !root.checking && !root.busy
                            text: result && root.activeTotalCount > 0
                                    ? (root.totalSelected() < root.activeTotalCount && root.totalSelected() > 0
                                        ? root.totalSelected() + " von " + root.activeTotalCount + " installieren"
                                        : root.plural(root.activeTotalCount, "Update installieren", "Updates installieren"))
                                    : root.hasErrorNoResult ? "Erneut versuchen"
                                    : "Nach Updates suchen"
                            enabled: !(result && root.activeTotalCount > 0) || totalSelected() > 0
                            onClicked: {
                                if (result && root.activeTotalCount > 0) installConfirmDialog.open()
                                else root.doCheck()
                            }
                        }
                        PrimaryButton {
                            Layout.alignment: Qt.AlignRight
                            visible: root.checking || root.busy
                            text: root.busy ? "Installiere …" : "Suche läuft …"
                            enabled: false
                            busy: true
                        }
                        RowLayout {
                            Layout.alignment: Qt.AlignRight
                            visible: !root.busy && !root.checking && !!(result && root.activeTotalCount > 0)
                            spacing: 6
                            PillButton {
                                visible: root.securityCount > 0 && root.securityCount < root.activeTotalCount
                                text: "Nur Sicherheit"
                                dotColor: Theme.ok
                                count: root.securityCount
                                onClicked: root.selectOnlySecurity()
                            }
                            PillButton {
                                text: "Erneut suchen"
                                onClicked: root.doCheck()
                            }
                        }
                    }
                }

                // Neustart-Hinweis (volle Kartenbreite → sauber auf schmalen Fenstern)
                Rectangle {
                    visible: !!(result && result.reboot) && !root.rebootDismissed
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    implicitHeight: Math.max(46, rebootRow.implicitHeight + 18)
                    radius: Theme.radiusSmall
                    color: Qt.alpha(Theme.warn, 0.12)
                    border.color: Qt.alpha(Theme.warn, 0.45)
                    border.width: 1
                    RowLayout {
                        id: rebootRow
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 10
                        Text {
                            Layout.fillWidth: true
                            text: "Ein Neustart wird empfohlen, weil der Systemkern erneuert wurde."
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12.5 * Theme.fontScale)
                            color: Theme.textPrimary
                            wrapMode: Text.WordWrap
                        }
                        PillButton {
                            text: "Jetzt neu starten"
                            onClicked: restartConfirm.open()
                        }
                        PillButton {
                            text: "Später"
                            onClicked: root.rebootDismissed = true
                        }
                    }
                }

                // Fortschritt
                Rectangle {
                    visible: root.checking || root.busy
                    Layout.fillWidth: true
                    Layout.topMargin: 10
                    implicitHeight: 6
                    radius: 3
                    color: Theme.surfaceGrouped
                    clip: true
                    Rectangle {
                        height: parent.height
                        width: parent.width * root.activeProgress
                        radius: 3
                        color: Theme.accent
                        Behavior on width { NumberAnimation { duration: 260; easing.type: Theme.easingSmooth } }
                    }
                }
                Text {
                    visible: root.busy && installTotalSteps > 0
                    Layout.fillWidth: true
                    text: statusText.length > 0 ? statusText + "  (" + Math.round(root.activeProgress * 100) + " %)"
                        : Math.round(root.activeProgress * 100) + " % abgeschlossen"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(12 * Theme.fontScale)
                    color: Theme.textSecondary
                }
            }

            // ---- Filter-Chips + Suche + Verlauf ----------------------------
            ColumnLayout {
                Layout.fillWidth: true
                visible: !!(result && (result.total > 0 || root.appImageItems.length > 0 || root.pinnedList.length > 0) && !root.checking && !root.busy)
                spacing: 8

                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    PillButton {
                        text: "Alle"
                        count: root.activeTotalCount
                        selected: root.categoryFilter === "all"
                        onClicked: root.categoryFilter = "all"
                    }
                    PillButton {
                        visible: root.securityCount > 0
                        text: "Sicherheit"
                        dotColor: Theme.ok
                        count: root.securityCount
                        selected: root.categoryFilter === "security"
                        onClicked: root.categoryFilter = "security"
                    }
                    PillButton {
                        visible: root.appsCount > 0
                        text: "Apps"
                        count: root.appsCount
                        selected: root.categoryFilter === "apps"
                        onClicked: root.categoryFilter = "apps"
                    }
                    PillButton {
                        visible: root.systemDnfItems.length > 0
                        text: "System"
                        count: root.systemDnfItems.length
                        selected: root.categoryFilter === "system"
                        onClicked: root.categoryFilter = "system"
                    }
                    PillButton {
                        visible: root.runtimeItems.length > 0
                        text: "Laufzeiten"
                        count: root.runtimeItems.length
                        selected: root.categoryFilter === "runtime"
                        onClicked: root.categoryFilter = "runtime"
                    }
                    PillButton {
                        visible: root.toolItems.length > 0
                        text: "Werkzeuge"
                        count: root.toolItems.length
                        selected: root.categoryFilter === "tools"
                        onClicked: root.categoryFilter = "tools"
                    }
                    PillButton {
                        visible: root.standaloneItems.length > 0
                        text: "Eigenständig"
                        count: root.standaloneItems.length
                        selected: root.categoryFilter === "standalone"
                        onClicked: root.categoryFilter = "standalone"
                    }
                    PillButton {
                        visible: root.fwItems.length > 0
                        text: "Firmware"
                        count: root.fwItems.length
                        selected: root.categoryFilter === "firmware"
                        onClicked: root.categoryFilter = "firmware"
                    }
                    PillButton {
                        visible: root.appImageItems.length > 0
                        text: "AppImages"
                        count: root.appImageItems.length
                        selected: root.categoryFilter === "appimages"
                        onClicked: root.categoryFilter = "appimages"
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    AppleSearchField {
                        visible: root.activeTotalCount >= 4 || root.updateSearch.length > 0
                        Layout.fillWidth: true
                        Layout.maximumWidth: 300
                        label: "Updates filtern"
                        placeholderText: "Updates durchsuchen …"
                        onTextEdited: (t) => root.updateSearch = t
                    }
                    Text {
                        visible: root.totalSelected() < root.activeTotalCount && root.activeTotalCount > 0
                        activeFocusOnTab: visible
                        Accessible.role: Accessible.Button
                        Accessible.name: "Alle auswählen"
                        Keys.onPressed: (event) => {
                            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                root.selectAll(true)
                                event.accepted = true
                            }
                        }
                        text: "Alle auswählen"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12.5 * Theme.fontScale)
                        font.weight: Font.Medium
                        color: Theme.accent
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectAll(true)
                        }
                    }
                    Text {
                        visible: root.totalSelected() > 0
                        activeFocusOnTab: visible
                        Accessible.role: Accessible.Button
                        Accessible.name: "Auswahl aufheben"
                        Keys.onPressed: (event) => {
                            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                root.selectAll(false)
                                event.accepted = true
                            }
                        }
                        text: "Auswahl aufheben"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12.5 * Theme.fontScale)
                        color: Theme.textSecondary
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectAll(false)
                        }
                    }
                    Item { Layout.fillWidth: true }
                    PillButton {
                        visible: root.appsCount > 0 && root.appsCount < root.activeTotalCount
                        text: "Nur Apps"
                        onClicked: root.selectOnlyApps()
                    }
                    PillButton {
                        visible: root.toolItems.length > 0 && root.toolItems.length < root.activeTotalCount
                        text: "Nur Werkzeuge"
                        onClicked: root.selectOnlyTools()
                    }
                    PillButton {
                        visible: root.activeTotalCount > 0
                        text: "Übersicht kopieren"
                        onClicked: root.copyUpdateSummary()
                    }
                }
            }

            // ------------------------------------------------------------ Deine Apps
            Card {
                visible: (root.visibleFpItems.length + root.visibleAppDnfItems.length) > 0
                Layout.fillWidth: true

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    AppleCheckBox {
                        checked: root.groupAllOn(root.visibleFpItems, function (x) { return !!root.selFp[x.scope + ":" + x.app_id] })
                            && root.groupAllOn(root.visibleAppDnfItems, function (x) { return !!root.selDnf[x.name] })
                        onToggled: (on) => {
                            var o = Object.assign({}, root.selFp)
                            root.visibleFpItems.forEach(function (x) { o[x.scope + ":" + x.app_id] = on })
                            root.selFp = o
                            root.setGroupDnf(root.visibleAppDnfItems, on)
                        }
                    }
                    Text {
                        text: "Deine Apps"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(16 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.plural(root.visibleFpItems.length + root.visibleAppDnfItems.length, "Update", "Updates")
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                }

                Repeater {
                    model: root.visibleFpItems
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 12
                        AppleCheckBox {
                            checked: !!root.selFp[modelData.scope + ":" + modelData.app_id]
                            onToggled: root.toggleFp(modelData.scope + ":" + modelData.app_id)
                        }
                        AppIcon {
                            iconName: modelData.app_id
                            label: modelData.name || modelData.app_id
                            iconSize: 38
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: modelData.name || modelData.app_id
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(14 * Theme.fontScale)
                                font.weight: Font.Medium
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: (modelData.current && modelData.current.length > 0
                                    ? modelData.current + " → " + modelData.version
                                    : modelData.version)
                                    + (root.fmtBytes(parseInt(modelData.size)) ? " · " + root.fmtBytes(parseInt(modelData.size)) : "")
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                color: Theme.textSecondary
                                elide: Text.ElideRight
                            }
                        }
                        DotMenu {
                            Controls.MenuItem {
                                text: "Diese Version überspringen"
                                onTriggered: root.skipVersionFor(root.itemPinKey(modelData, "fp", 0), modelData.version, modelData.name || modelData.app_id)
                            }
                            Controls.MenuItem {
                                text: "Updates für diese App pausieren"
                                onTriggered: root.holdFor(root.itemPinKey(modelData, "fp", 0), modelData.name || modelData.app_id)
                            }
                        }
                    }
                }

                Repeater {
                    model: root.visibleAppDnfItems
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 12
                        AppleCheckBox {
                            checked: !!root.selDnf[modelData.name]
                            onToggled: root.toggleDnf(modelData.name)
                        }
                        AppIcon {
                            iconName: modelData.icon || ""
                            label: modelData.app_name || modelData.name
                            iconSize: 38
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            RowLayout {
                                spacing: 6
                                Text {
                                    text: modelData.app_name || modelData.name
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(14 * Theme.fontScale)
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    visible: !!modelData.security
                                    implicitWidth: appSecTxt.implicitWidth + 12
                                    implicitHeight: 18
                                    radius: 9
                                    color: Qt.alpha(Theme.ok, 0.16)
                                    Text {
                                        id: appSecTxt
                                        anchors.centerIn: parent
                                        text: "Sicherheit"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.round(10 * Theme.fontScale)
                                        font.weight: Font.DemiBold
                                        color: Theme.ok
                                    }
                                }
                            }
                            Text {
                                text: (modelData.current && modelData.current.length > 0
                                    ? String(modelData.current) + " → " + String(modelData.version).split("-")[0]
                                    : String(modelData.version).split("-")[0])
                                    + (root.fmtBytes(modelData.size) ? " · " + root.fmtBytes(modelData.size) + " Download" : "")
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                color: Theme.textSecondary
                                elide: Text.ElideRight
                            }
                        }
                        DotMenu {
                            Controls.MenuItem {
                                text: "Diese Version überspringen"
                                onTriggered: root.skipVersionFor(root.itemPinKey(modelData, "dnf", 0), modelData.version, modelData.app_name || modelData.name)
                            }
                            Controls.MenuItem {
                                text: "Updates pausieren"
                                onTriggered: root.holdFor(root.itemPinKey(modelData, "dnf", 0), modelData.app_name || modelData.name)
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Flatpak-Laufzeiten
            Card {
                visible: root.visibleRuntimeItems.length > 0
                Layout.fillWidth: true

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    AppleCheckBox {
                        checked: root.groupAllOn(root.visibleRuntimeItems, function (x, i) {
                            return !!root.selRuntime[root.runtimeKey(x, i)]
                        })
                        onToggled: (on) => root.setGroupRuntime(root.visibleRuntimeItems, on)
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            text: "Flatpak-Laufzeiten"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(16 * Theme.fontScale)
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                        }
                        Text {
                            text: "Bausteine für Flatpak-Apps (z. B. Grafiktreiber und Designs)."
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            color: Theme.textSecondary
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                    }
                    Text {
                        text: root.plural(root.visibleRuntimeItems.length, "Update", "Updates")
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                }

                Repeater {
                    model: root.visibleRuntimeItems
                    delegate: RowLayout {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        spacing: 10
                        AppleCheckBox {
                            checked: !!root.selRuntime[root.runtimeKey(modelData, index)]
                            onToggled: root.toggleRuntime(root.runtimeKey(modelData, index))
                        }
                        AppIcon {
                            iconName: modelData.app_id || modelData.ref || "application-x-addon"
                            label: modelData.name || modelData.app_id || modelData.ref
                            iconSize: 36
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: modelData.name || modelData.app_id || modelData.ref
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(14 * Theme.fontScale)
                                font.weight: Font.Medium
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: (modelData.current && modelData.current.length > 0
                                    ? modelData.current + " → " + modelData.version
                                    : (modelData.version || modelData.ref))
                                    + (modelData.origin ? " · " + modelData.origin : "")
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                color: Theme.textSecondary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                        Rectangle {
                            implicitWidth: scopeTxt.implicitWidth + 14
                            implicitHeight: 19
                            radius: 9
                            color: Theme.surfaceControl
                            Text {
                                id: scopeTxt
                                anchors.centerIn: parent
                                text: modelData.scope === "system" ? "Für alle Benutzer" : "Nur für dich"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(10 * Theme.fontScale)
                                color: Theme.textSecondary
                            }
                        }
                        DotMenu {
                            accessibleName: "Optionen für " + (modelData.name || modelData.app_id || modelData.ref)
                            Controls.MenuItem {
                                text: "Diese Version überspringen"
                                onTriggered: root.skipVersionFor(root.itemPinKey(modelData, "rt", index), modelData.version, modelData.name || modelData.app_id || modelData.ref)
                            }
                            Controls.MenuItem {
                                text: "Updates für diese Laufzeit pausieren"
                                onTriggered: root.holdFor(root.itemPinKey(modelData, "rt", index), modelData.name || modelData.app_id || modelData.ref)
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Werkzeuge & Entwicklung
            Card {
                visible: root.visibleToolItems.length > 0
                Layout.fillWidth: true

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    AppleCheckBox {
                        checked: root.groupAllOn(root.visibleToolItems, function (x, i) {
                            return !!root.selTools[root.toolKey(x, i)]
                        })
                        onToggled: (on) => root.setGroupTools(root.visibleToolItems, on)
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            text: "Werkzeuge & Entwicklung"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(16 * Theme.fontScale)
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                        }
                        Text {
                            text: "Global installierte Werkzeuge für npm, Cargo, rustup und pipx – ohne Passwort im Benutzerordner."
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            color: Theme.textSecondary
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                    }
                    Text {
                        text: root.plural(root.visibleToolItems.length, "Update", "Updates")
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                }

                Repeater {
                    model: root.visibleToolItems
                    delegate: RowLayout {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        spacing: 10
                        AppleCheckBox {
                            checked: !!root.selTools[root.toolKey(modelData, index)]
                            onToggled: root.toggleTool(root.toolKey(modelData, index))
                        }
                        AppIcon {
                            iconName: modelData.icon || (modelData.source === "npm" ? "package-x-generic" : "text-x-rust")
                            label: modelData.name
                            iconSize: 36
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: modelData.name
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(14 * Theme.fontScale)
                                font.weight: Font.Medium
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: (modelData.current && modelData.current.length > 0
                                    ? modelData.current + " → " + modelData.version
                                    : modelData.version)
                                    + (modelData.needs_root ? " · Administratorrechte nötig" : " · kein Passwort nötig")
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                color: Theme.textSecondary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                        Rectangle {
                            implicitWidth: toolSrcTxt.implicitWidth + 14
                            implicitHeight: 19
                            radius: 9
                            color: Qt.alpha(Theme.accent, 0.14)
                            Text {
                                id: toolSrcTxt
                                anchors.centerIn: parent
                                text: root.sourceLabel(modelData.source)
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(10 * Theme.fontScale)
                                font.weight: Font.DemiBold
                                color: Theme.accent
                            }
                        }
                        DotMenu {
                            accessibleName: "Optionen für " + modelData.name
                            Controls.MenuItem {
                                text: "Diese Version überspringen"
                                onTriggered: root.skipVersionFor(root.itemPinKey(modelData, "tool", index), modelData.version, modelData.name)
                            }
                            Controls.MenuItem {
                                text: "Updates für dieses Werkzeug pausieren"
                                onTriggered: root.holdFor(root.itemPinKey(modelData, "tool", index), modelData.name)
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Eigenständige Apps
            Card {
                visible: (root.visibleAutoStandalone.length + root.visibleManualStandalone.length) > 0
                Layout.fillWidth: true

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    AppleCheckBox {
                        visible: root.visibleAutoStandalone.length > 0
                        checked: root.groupAllOn(root.visibleAutoStandalone, function (x, i) {
                            return !!root.selStandalone[root.standaloneKey(x, i)]
                        })
                        onToggled: (on) => root.setGroupStandalone(root.visibleAutoStandalone, on)
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            text: "Eigenständige Apps"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(16 * Theme.fontScale)
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                        }
                        Text {
                            text: "Programme außerhalb von " + (backend && backend.systemPmLabel ? backend.systemPmLabel : "System") + " und Flatpak (z. B. Google Antigravity, OpenWhispr, Snap). "
                                + "Kernwacht prüft offizielle Quellen und aktualisiert sie automatisch, wo möglich."
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            color: Theme.textSecondary
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                    }
                    Text {
                        text: root.plural(root.visibleAutoStandalone.length + root.visibleManualStandalone.length, "Update", "Updates")
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                }

                Repeater {
                    model: root.visibleAutoStandalone
                    delegate: RowLayout {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        spacing: 10
                        AppleCheckBox {
                            checked: !!root.selStandalone[root.standaloneKey(modelData, index)]
                            onToggled: root.toggleStandalone(root.standaloneKey(modelData, index))
                        }
                        AppIcon {
                            iconName: modelData.icon || "application-x-executable"
                            label: modelData.name || modelData.app || "App"
                            iconSize: 36
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: modelData.name || modelData.app || "Eigenständige App"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(14 * Theme.fontScale)
                                font.weight: Font.Medium
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: (modelData.current && modelData.current.length > 0
                                    ? modelData.current + " → " + modelData.version
                                    : modelData.version)
                                    + " · kein Passwort nötig"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                color: Theme.textSecondary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                        DotMenu {
                            accessibleName: "Optionen für " + (modelData.name || modelData.app || "App")
                            Controls.MenuItem {
                                text: "Diese Version überspringen"
                                onTriggered: root.skipVersionFor(root.itemPinKey(modelData, "standalone", index), modelData.version, modelData.name || modelData.app)
                            }
                            Controls.MenuItem {
                                text: "Updates für diese App pausieren"
                                onTriggered: root.holdFor(root.itemPinKey(modelData, "standalone", index), modelData.name || modelData.app)
                            }
                        }
                    }
                }

                Repeater {
                    model: root.visibleManualStandalone
                    delegate: ColumnLayout {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        spacing: 2
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            AppIcon {
                                iconName: modelData.icon || "application-x-executable"
                                label: modelData.name || modelData.app || "App"
                                iconSize: 36
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: modelData.name || modelData.app || "Eigenständige App"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(14 * Theme.fontScale)
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: (modelData.current && modelData.current.length > 0
                                        ? modelData.current + " → " + modelData.version
                                        : modelData.version)
                                        + " · bitte selbst aktualisieren"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(12 * Theme.fontScale)
                                    color: Theme.textSecondary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                            Rectangle {
                                implicitWidth: manualStandaloneTxt.implicitWidth + 14
                                implicitHeight: 19
                                radius: 9
                                color: Qt.alpha(Theme.warn, 0.16)
                                Text {
                                    id: manualStandaloneTxt
                                    anchors.centerIn: parent
                                    text: modelData.manual ? "Manuell" : "Automatisch"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(10 * Theme.fontScale)
                                    font.weight: Font.DemiBold
                                    color: Theme.warn
                                }
                            }
                        }
                        Text {
                            visible: (modelData.hint || "").length > 0
                            text: "So geht’s: " + (modelData.hint || "")
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            color: Theme.textSecondary
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                            Layout.leftMargin: 46
                        }
                        Text {
                            visible: (modelData.url || "").length > 0
                            text: "Hersteller-Seite öffnen"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            font.weight: Font.Medium
                            color: Theme.accent
                            Layout.leftMargin: 46
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Qt.openUrlExternally(modelData.url)
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ System & Sicherheit
            Card {
                visible: root.visibleSystemDnfItems.length > 0
                Layout.fillWidth: true

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    AppleCheckBox {
                        checked: root.groupAllOn(root.visibleSystemDnfItems, function (x) { return !!root.selDnf[x.name] })
                        onToggled: (on) => root.setGroupDnf(root.visibleSystemDnfItems, on)
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            text: "System & Sicherheit"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(16 * Theme.fontScale)
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                        }
                        Text {
                            text: root.plural(root.visibleSystemDnfItems.length, "Systempaket", "Systempakete")
                                + (root.securityCount > 0 ? " · davon " + root.securityCount + " Sicherheit" : "")
                                + (root.systemTotalSize > 0 ? " · " + root.fmtBytes(root.systemTotalSize) + " Download" : "")
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            color: Theme.textSecondary
                        }
                    }
                    Item { Layout.fillWidth: true }
                    PillButton {
                        text: root.systemExpanded ? "Weniger anzeigen" : root.visibleSystemDnfItems.length + " anzeigen"
                        onClicked: root.systemExpanded = !root.systemExpanded
                    }
                }

                Item {
                    Layout.fillWidth: true
                    readonly property bool showList: root.systemExpanded || root.updateSearch.trim().length > 0 || root.categoryFilter === "security"
                    implicitHeight: showList ? systemList.implicitHeight : 0
                    clip: true
                    Behavior on implicitHeight { NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingSmooth } }

                    ColumnLayout {
                        id: systemList
                        width: parent.width
                        spacing: 4

                        Repeater {
                            model: (root.systemExpanded || root.updateSearch.trim().length > 0 || root.categoryFilter === "security")
                                ? root.visibleSystemDnfItems : []
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 10
                                AppleCheckBox {
                                    accessibleName: modelData.name + " auswählen"
                                    checked: !!root.selDnf[modelData.name]
                                    onToggled: root.toggleDnf(modelData.name)
                                }
                                Text {
                                    text: modelData.name
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(13 * Theme.fontScale)
                                    color: Theme.textPrimary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    visible: !!modelData.security
                                    implicitWidth: secTxt.implicitWidth + 14
                                    implicitHeight: 19
                                    radius: 9
                                    color: Qt.alpha(Theme.ok, 0.16)
                                    Text {
                                        id: secTxt
                                        anchors.centerIn: parent
                                        text: "Sicherheit"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.round(10 * Theme.fontScale)
                                        font.weight: Font.DemiBold
                                        color: Theme.ok
                                    }
                                }
                                Text {
                                    text: String(modelData.version).split("-")[0]
                                        + (root.fmtBytes(modelData.size) ? " · " + root.fmtBytes(modelData.size) : "")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(12 * Theme.fontScale)
                                    color: Theme.textSecondary
                                }
                                DotMenu {
                                    accessibleName: "Optionen für " + modelData.name
                                    Controls.MenuItem {
                                        text: "Diese Version überspringen"
                                        onTriggered: root.skipVersionFor(root.itemPinKey(modelData, "dnf", 0), modelData.version, modelData.name)
                                    }
                                    Controls.MenuItem {
                                        text: "Paket pausieren"
                                        onTriggered: root.holdFor(root.itemPinKey(modelData, "dnf", 0), modelData.name)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Geräte-Firmware
            Card {
                visible: root.visibleFwItems.length > 0
                Layout.fillWidth: true
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    AppleCheckBox {
                        checked: root.groupAllOn(root.visibleFwItems, function (x, i) { return !!root.selFw[x.id || ("fw" + i)] })
                        onToggled: (on) => {
                            var o = {}
                            root.visibleFwItems.forEach(function (x, i) { o[x.id || ("fw" + i)] = on })
                            root.selFw = o
                        }
                    }
                    Text {
                        text: "Geräte-Firmware"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(16 * Theme.fontScale)
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.plural(root.visibleFwItems.length, "Update", "Updates")
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                }
                Repeater {
                    model: root.visibleFwItems
                    delegate: RowLayout {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        spacing: 10
                        AppleCheckBox {
                            checked: !!root.selFw[modelData.id || ("fw" + index)]
                            onToggled: root.toggleFw(modelData.id || ("fw" + index))
                        }
                        AppIcon {
                            iconName: "drive-harddisk"
                            label: modelData.name
                            iconSize: 34
                        }
                        Text {
                            text: modelData.name + ": " + (modelData.current && modelData.current.length > 0 ? modelData.current + " → " : "") + (modelData.release || "")
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(13 * Theme.fontScale)
                            color: Theme.textPrimary
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        DotMenu {
                            accessibleName: "Optionen für " + modelData.name
                            Controls.MenuItem {
                                text: "Diese Version überspringen"
                                onTriggered: root.skipVersionFor(root.itemPinKey(modelData, "fw", index), modelData.release, modelData.name)
                            }
                            Controls.MenuItem {
                                text: "Firmware pausieren"
                                onTriggered: root.holdFor(root.itemPinKey(modelData, "fw", index), modelData.name)
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ AppImages (manuell)
            Card {
                visible: root.visibleAppImageItems.length > 0
                Layout.fillWidth: true

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        AppIcon {
                            iconName: "application-x-executable"
                            label: "AppImage"
                            iconSize: 34
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "AppImages"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(16 * Theme.fontScale)
                                font.weight: Font.DemiBold
                                color: Theme.textPrimary
                            }
                            Text {
                                text: "Programme als einzelne Datei. Mit .zsync aktualisiert Kernwacht sie direkt; ohne .zsync bitte in der App nach Updates suchen."
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(12 * Theme.fontScale)
                                color: Theme.textSecondary
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }
                    }
                    Repeater {
                        model: root.visibleAppImageItems
                        delegate: RowLayout {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            spacing: 10
                            AppleCheckBox {
                                visible: !modelData.manual
                                checked: !!root.selAppImage[root.appImageKey(modelData, index)]
                                onToggled: root.toggleAppImage(root.appImageKey(modelData, index))
                            }
                            AppIcon {
                                iconName: modelData.icon || "application-x-executable"
                                label: modelData.name || modelData.path
                                iconSize: 32
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: modelData.name
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(13 * Theme.fontScale)
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: modelData.path || ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(11 * Theme.fontScale)
                                    color: Theme.textSecondary
                                    elide: Text.ElideMiddle
                                    Layout.fillWidth: true
                                }
                            }
                            PillButton {
                                visible: !!(modelData.path && modelData.path.length > 0)
                                text: "Ordner"
                                onClicked: if (backend) backend.openParentPath(modelData.path)
                            }
                            Rectangle {
                                implicitWidth: manualTxt.implicitWidth + 14
                                implicitHeight: 19
                                radius: 9
                                color: modelData.manual ? Qt.alpha(Theme.warn, 0.15) : Qt.alpha(Theme.accent, 0.14)
                                Text {
                                    id: manualTxt
                                    anchors.centerIn: parent
                                    text: modelData.manual ? "Manuell" : "Automatisch"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(10 * Theme.fontScale)
                                    font.weight: Font.DemiBold
                                    color: modelData.manual ? Theme.warn : Theme.accent
                                }
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Pausierte / übersprungene Updates
            Card {
                visible: root.pinnedList.length > 0
                Layout.fillWidth: true

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: "Pausierte & übersprungene Updates"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(15 * Theme.fontScale)
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.plural(root.pinnedList.length, "Eintrag wird", "Einträge werden") + " aktuell zurückgehalten."
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            color: Theme.textSecondary
                        }
                    }
                    Item { Layout.fillWidth: true }
                    PillButton {
                        text: root.pinnedExpanded ? "Ausblenden" : "Verwalten"
                        count: root.pinnedList.length
                        onClicked: root.pinnedExpanded = !root.pinnedExpanded
                    }
                }

                Item {
                    Layout.fillWidth: true
                    implicitHeight: root.pinnedExpanded ? pinnedCol.implicitHeight : 0
                    clip: true
                    Behavior on implicitHeight { NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingSmooth } }
                    ColumnLayout {
                        id: pinnedCol
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: root.pinnedExpanded ? root.pinnedList : []
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 10
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text {
                                        text: modelData.label
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.round(13 * Theme.fontScale)
                                        font.weight: Font.Medium
                                        color: Theme.textPrimary
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: modelData.reason === "held"
                                            ? "Dauerhaft pausiert"
                                            : ("Version übersprungen: " + modelData.version)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.round(11.5 * Theme.fontScale)
                                        color: Theme.textSecondary
                                    }
                                }
                                PillButton {
                                    text: "Wieder aktivieren"
                                    onClicked: root.unpinKey(modelData.key)
                                }
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Leerer Filter-Zustand
            Card {
                visible: !!(result && root.activeTotalCount > 0 && !root.checking && !root.busy && root.visibleTotalCount === 0)
                Layout.fillWidth: true
                contentMargins: 24
                ColumnLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "Keine passenden Updates für diesen Filter."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(14 * Theme.fontScale)
                        font.weight: Font.Medium
                        color: Theme.textPrimary
                    }
                    PillButton {
                        Layout.alignment: Qt.AlignHCenter
                        text: "Filter zurücksetzen"
                        onClicked: root.resetFilters()
                    }
                }
            }

            // ------------------------------------------------------------ Ruhzustand
            Item {
                visible: !!(result && root.activeTotalCount === 0 && !root.checking && errorText.length === 0)
                Layout.fillWidth: true
                implicitHeight: 170
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 10
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 58; height: 58; radius: 29
                        color: Qt.alpha(Theme.ok, 0.14)
                        border.color: Qt.alpha(Theme.ok, 0.35)
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: "✓"
                            font.pixelSize: Math.round(27 * Theme.fontScale)
                            font.weight: Font.Bold
                            color: Theme.ok
                        }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "Alles auf dem neuesten Stand."
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(15 * Theme.fontScale)
                        font.weight: Font.Medium
                        color: Theme.textPrimary
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: result && result.ts ? root.fmtWhen(result.ts) : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(12 * Theme.fontScale)
                        color: Theme.textSecondary
                    }
                }
            }

            // ------------------------------------------------------------ Log (standardmäßig geschlossen)
            Card {
                visible: root.busy || root.logText.length > 0
                Layout.fillWidth: true

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Controls.BusyIndicator {
                        visible: root.busy
                        width: 18; height: 18
                        running: root.busy
                    }
                    Text {
                        text: root.busy ? (statusText.length > 0 ? statusText : "Installiere …") : "Fertig – technische Details"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(13 * Theme.fontScale)
                        color: Theme.textPrimary
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    PillButton {
                        text: root.logVisible ? "Details ausblenden" : "Details anzeigen"
                        onClicked: root.logVisible = !root.logVisible
                    }
                }

                Item {
                    Layout.fillWidth: true
                    implicitHeight: root.logVisible ? 170 : 0
                    clip: true
                    Behavior on implicitHeight { NumberAnimation { duration: Theme.animMs; easing.type: Theme.easingSpring } }
                    Controls.ScrollView {
                        anchors.fill: parent
                        clip: true
                        Controls.TextArea {
                            text: root.logText
                            readOnly: true
                            wrapMode: TextEdit.Wrap
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(12 * Theme.fontScale)
                            selectByMouse: true
                            background: null
                            color: Theme.textSecondary
                        }
                    }
                }
            }

            Item { Layout.preferredHeight: 10 }
        }
    }

    // ------------------------------------------------------------ Dialoge
    GlassDialog {
        id: installConfirmDialog
        title: "Updates installieren"
        ColumnLayout {
            anchors.fill: parent
            spacing: 10
            Text {
                text: root.totalSelected() + " ausgewählte Updates" + (root.sumSelectedSize() > 0 ? " · ca. " + root.fmtBytes(root.sumSelectedSize()) : "") + " werden installiert."
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(13 * Theme.fontScale)
                color: Theme.textPrimary
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Text {
                text: "Systempakete fragen einmalig nach deinem Passwort. Nicht ausgewählte Updates bleiben unverändert."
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
            PillButton { text: "Abbrechen"; onClicked: installConfirmDialog.reject() }
            PrimaryButton {
                text: "Jetzt installieren"
                onClicked: {
                    installConfirmDialog.accept()
                    root.install()
                }
            }
        }
    }

    GlassDialog {
        id: restartConfirm
        title: "Jetzt neu starten?"
        ColumnLayout {
            anchors.fill: parent
            spacing: 10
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
            PillButton { text: "Später"; onClicked: restartConfirm.reject() }
            PrimaryButton {
                text: "Jetzt neu starten"
                onClicked: {
                    restartConfirm.accept()
                    backend.helper.start("reboot", [])
                }
            }
        }
    }

    GlassDialog {
        id: historyDialog
        title: "Update-Verlauf"
        width: Math.min(620, winWidth())
        function winWidth() { return parent ? parent.width - 48 : 620 }

        ColumnLayout {
            anchors.fill: parent
            spacing: 10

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
                    placeholderText: "Suchen …"
                    onTextEdited: (t) => root.historySearch = t
                }
            }

            Controls.ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: 360
                clip: true
                ColumnLayout {
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: root.filteredHistory
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: histRow.implicitHeight + 14
                            radius: Theme.radiusSmall
                            color: Theme.surfaceGrouped
                            border.color: Theme.hairline
                            border.width: 1

                            RowLayout {
                                id: histRow
                                anchors.fill: parent
                                anchors.margins: 8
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
                                            implicitWidth: kindTxt.implicitWidth + 10
                                            implicitHeight: 17
                                            radius: 8.5
                                            color: modelData.source_type === "kernwacht"
                                                ? Theme.accentSoft : Theme.surfaceHover
                                            Text {
                                                id: kindTxt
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
                                        text: modelData.detail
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
        }
        footer: RowLayout {
            spacing: 8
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
            Item { Layout.fillWidth: true }
            PillButton { text: "Schließen"; onClicked: historyDialog.reject() }
        }
    }

    GlassDialog {
        id: pinReasonDialog
        title: root.pinDraft && root.pinDraft.mode === "hold" ? "Updates pausieren" : "Version überspringen"
        ColumnLayout {
            anchors.fill: parent
            spacing: 10
            Text {
                text: root.pinDraft
                    ? (root.pinDraft.mode === "hold"
                        ? "Alle künftigen Updates für „" + root.pinDraft.label + "“ werden pausiert."
                        : "Version " + (root.pinDraft.version || "?") + " von „" + root.pinDraft.label + "“ wird übersprungen. Neuere Versionen erscheinen wieder normal.")
                    : ""
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(13 * Theme.fontScale)
                color: Theme.textPrimary
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            AppleSearchField {
                Layout.fillWidth: true
                label: "Optionaler Grund"
                placeholderText: "Optionaler Grund (z. B. Kompatibilität) …"
                text: root.pinReasonInput
                onTextEdited: (t) => root.pinReasonInput = t
            }
        }
        footer: RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            PillButton { text: "Abbrechen"; onClicked: pinReasonDialog.reject() }
            PrimaryButton {
                text: root.pinDraft && root.pinDraft.mode === "hold" ? "Pausieren" : "Überspringen"
                onClicked: {
                    if (backend && root.pinDraft) {
                        var d = root.pinDraft
                        if (d.mode === "hold")
                            backend.holdUpdateItemWithReason(d.key, d.label, root.pinReasonInput, d.source)
                        else
                            backend.skipUpdateVersionWithReason(d.key, d.version, d.label, root.pinReasonInput, d.source)
                        root.toastRequested(
                            d.mode === "hold" ? ("Updates pausiert für " + d.label) : ("Version übersprungen: " + d.label),
                            false)
                    }
                    pinReasonDialog.accept()
                }
            }
        }
    }
}
