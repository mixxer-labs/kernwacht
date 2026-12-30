"""Kernwacht – Haupteinstieg.

Verdrahtet Qt/QML mit den Backend-Diensten. Die UI läuft komplett
asynchron: blockierende Arbeit passiert in QThreadPool oder QProcess.
"""
from __future__ import annotations

import os
import re
import shlex
import shutil
import sys
import time
from pathlib import Path

from PySide6.QtCore import QCoreApplication, QDir, QObject, Property, QTimer, Signal, Slot
from PySide6.QtGui import QGuiApplication, QIcon
from PySide6.QtQml import QQmlApplicationEngine

from . import APP_NAME, __version__, APP_ID
from .backend import resource_advisor
from .backend.app_manager import AppManagerService
from .backend.autostart import AutostartService
from .backend.cleaner import CleanerService
from .backend.history import HistoryService
from .backend.install_flow import InstallController
from .backend.monitor import MonitorService
from .backend.power import PowerService
from .backend.privileged_helper import (PrivilegedRunner, current_username,
                                        helper_drift as _helper_drift,
                                        passwordless_enabled as _pw_enabled)
from .backend.self_update import AppUpdateService
from .backend.settings import SettingsService
from .backend.snapshots import SnapshotService
from .backend.updater import UpdaterService
from .backend import version_pins
from .backend.util import STATE_DIR, distro_family, distro_pretty_name, load_json, save_json, short_distro_name, system_pm_label

FAVORITES_FILE = STATE_DIR / "favorites.json"


def _polkit_policy_present() -> bool:
    """True, wenn die Polkit-Aktion für Kernwacht installiert ist (fehlerfest)."""
    try:
        return Path("/usr/share/polkit-1/actions/org.kernwacht.policy").is_file()
    except OSError:
        return False


class Backend(QObject):
    """Sammelt alle Dienste für die QML-Oberfläche."""

    insightsChanged = Signal("QVariant")
    previewDone = Signal("QVariant")
    batchPreviewDone = Signal("QVariant")
    polkitStateChanged = Signal()
    passwordlessStateChanged = Signal()
    passwordlessFinished = Signal(bool)
    iconsReadyChanged = Signal()
    iconRevisionChanged = Signal()
    operationBusyChanged = Signal()
    pinsChanged = Signal()
    favoritesChanged = Signal()
    appPermissionsDone = Signal("QVariant")
    maintenanceDone = Signal(str, bool, str)
    navigateRequested = Signal(int)   # View-Wechsel durch UI-Aktionen (z. B. Insight-Karten)

    # Dienste als QML-Properties sichtbar machen (Attribute allein
    # sind über die QML-Typabfrage nicht erreichbar).
    _updates = Property("QObject*", lambda self: self._upd, constant=True)
    settings = Property("QObject*", lambda self: self._set, constant=True)
    updates = _updates
    apps = Property("QObject*", lambda self: self._app, constant=True)
    monitor = Property("QObject*", lambda self: self._mon, constant=True)
    autostart = Property("QObject*", lambda self: self._auto, constant=True)
    cleaner = Property("QObject*", lambda self: self._clean, constant=True)
    history = Property("QObject*", lambda self: self._hist, constant=True)
    power = Property("QObject*", lambda self: self._pow, constant=True)
    helper = Property("QObject*", lambda self: self._help, constant=True)
    installer = Property("QObject*", lambda self: self._inst, constant=True)
    appUpdate = Property("QObject*", lambda self: self._appupd, constant=True)
    snapshots = Property("QObject*", lambda self: self._snaps, constant=True)
    favoritesList = Property("QVariantList", lambda self: self._favorites, notify=favoritesChanged)
    distroName = Property(str, lambda self: getattr(self, "_distro_name", "Linux"),
                          constant=True)
    distroShortName = Property(str, lambda self: getattr(self, "_distro_short_name", "Linux"),
                               constant=True)
    systemPmLabel = Property(str, lambda self: getattr(self, "_system_pm_label", "System"),
                             constant=True)
    pinsState = Property("QVariant", lambda self: version_pins.load_pins(), notify=pinsChanged)
    insightsList = Property("QVariantList", lambda self: self._insights, notify=insightsChanged)
    reclaimableList = Property("QVariantList", lambda self: self._reclaimable, notify=insightsChanged)
    polkitInstalled = Property(bool, lambda self: _polkit_policy_present(), notify=polkitStateChanged)
    # System-Helper veraltet? (weicht von der mitgelieferten Kopie ab)
    helperDrift = Property(bool, lambda self: _helper_drift(), notify=polkitStateChanged)
    # Echter Systemzustand der Passwortfrei-Regel (kein lokales Flag)
    passwordlessEnabled = Property(bool, lambda self: _pw_enabled(), notify=passwordlessStateChanged)
    iconsReadyProp = Property(bool, lambda self: getattr(self, "_icons_ready", False), notify=iconsReadyChanged)
    iconsReady = iconsReadyProp
    iconRevision = Property(int, lambda self: getattr(self, "_icon_revision", 0),
                            notify=iconRevisionChanged)
    operationBusy = Property(bool, lambda self: bool(
        self._inst.busy or self._upd.checking or self._help.running
        or (getattr(self, "_appupd", None) is not None
            and self._appupd._info.get("installing"))), notify=operationBusyChanged)

    def __init__(self, parent=None):
        super().__init__(parent)
        self._set = SettingsService(self)
        self._upd = UpdaterService(self)
        self._app = AppManagerService(self)
        self._mon = MonitorService(self)
        self._auto = AutostartService(self)
        self._clean = CleanerService(self)
        self._hist = HistoryService(self)
        self._pow = PowerService(self)
        self._help = PrivilegedRunner(self)
        self._inst = InstallController(self)
        self._snaps = SnapshotService(self)
        self._appupd = AppUpdateService(
            self, auto_install=self._set.get("app_auto_install", True) is not False)
        favs = load_json(FAVORITES_FILE, [])
        self._favorites: list[str] = [str(x) for x in favs] if isinstance(favs, list) else []
        try:
            self._distro_name = distro_pretty_name() or "Linux"
            self._distro_short_name = short_distro_name() or "Linux"
            self._system_pm_label = system_pm_label() or "System"
        except Exception:  # noqa: BLE001 – Anzeige darf nie abstürzen
            self._distro_name = "Linux"
            self._distro_short_name = "Linux"
            self._system_pm_label = "System"
        self._insights: list = []
        self._reclaimable: list = []
        self._preview_task = None
        self._batch_preview_task = None
        self._icons_ready = False
        self._icon_revision = 0
        self._icon_refreshing = False
        self._last_icon_theme = self.settings.value("theme") or "dark"
        self._help.finished.connect(self._on_helper_finished)
        self._help.runningChanged.connect(lambda _r: self.operationBusyChanged.emit())
        self._inst.busyChanged.connect(lambda _b: self.operationBusyChanged.emit())
        self._upd.checkingChanged.connect(lambda _c: self.operationBusyChanged.emit())
        self._appupd.infoChanged.connect(lambda: self.operationBusyChanged.emit())
        self._appupd.restartRequested.connect(self._on_app_restart)
        # Icon-Index im Hintergrund aufbauen (niemals im UI-Thread durchsuchen)
        from .backend import icon_provider
        from .backend.util import AsyncTask
        if icon_provider.icons_ready():
            self._icons_ready = True
        else:
            task = AsyncTask(icon_provider.preload)
            task.signals.done.connect(self._on_icons_preloaded)
            task.signals.error.connect(self._on_icons_preloaded)
            self._icon_task = task
            task.start()

        # Monitor-Timer an den Refresh-Temp und die Einstellungen koppeln
        self.monitor.setInterval(self.settings.refresh_ms)
        self.settings.changed.connect(self._on_settings_changed)
        self.monitor.tick.connect(self._on_tick)

    @Slot(object)
    def _on_icons_preloaded(self, _res=None) -> None:
        self._icons_ready = True
        self._clear_icon_cache(emit_ready=True)

    def _clear_icon_cache(self, emit_ready: bool = False) -> None:
        self._icon_url_cache = {}
        self._icon_revision = getattr(self, "_icon_revision", 0) + 1
        if emit_ready:
            self.iconsReadyChanged.emit()
        self.iconRevisionChanged.emit()

    @Slot()
    def refreshIcons(self) -> None:
        """Baut den Icon-Index im Hintergrund neu auf (z. B. nach App-Installation)."""
        if getattr(self, "_icon_refreshing", False):
            return
        from .backend import icon_provider
        from .backend.util import AsyncTask
        self._icon_refreshing = True
        task = AsyncTask(icon_provider.refresh)

        def _done(_res=None):
            self._icon_refreshing = False
            self._clear_icon_cache(emit_ready=True)

        task.signals.done.connect(_done)
        task.signals.error.connect(_done)
        self._icon_refresh_task = task
        task.start()

    @Slot()
    def shutdown(self) -> None:
        """Alles sauber anhalten (keine laufenden Timer/Threads beim Schließen)."""
        try:
            self._mon.stop()
        except Exception:  # noqa: BLE001
            pass

    @Slot(int, str)
    def _on_helper_finished(self, code: int, subcommand: str) -> None:
        if subcommand == "configure-passwordless":
            self.passwordlessStateChanged.emit()
            self.passwordlessFinished.emit(code == 0)
            self.polkitStateChanged.emit()

    @Slot(object)
    def _on_tick(self, snap: dict) -> None:
        procs = snap.get("procs", [])
        self._insights = resource_advisor.analyze(
            snap, procs, snap.get("cpu", {}).get("history"))
        self._reclaimable = resource_advisor.find_reclaimable_processes(
            procs, own_pid=os.getpid())
        self.insightsChanged.emit(self._insights)

    @Slot(result="QVariantList")
    def insights(self):
        return self._insights

    @Slot(str, result=str)
    def iconUrl(self, name):
        return self.iconUrlThemed(name, False)

    @Slot(str, bool, result=str)
    def iconUrlThemed(self, name, dark: bool):
        """Liefert eine file://-URL für einen Icon-Namen (gecacht, hell/dunkel)."""
        if not getattr(self, "_icons_ready", False):
            return ""  # Index wird gerade gebaut → QML zeigt das Monogramm-Fallback
        cache = getattr(self, "_icon_url_cache", None)
        if cache is None:
            cache = self._icon_url_cache = {}
        key = (name, bool(dark))
        if key in cache:
            return cache[key]
        from PySide6.QtCore import QUrl
        from .backend import icon_provider
        url = ""
        try:
            path = icon_provider.resolve_icon(name or "", dark=bool(dark))
            if path:
                url = QUrl.fromLocalFile(path).toString()
        except Exception:  # noqa: BLE001
            url = ""
        cache[key] = url
        return url

    @Slot(int)
    def requestView(self, index: int) -> None:
        self.navigateRequested.emit(index)

    @Slot()
    def _on_settings_changed(self) -> None:
        self.monitor.setInterval(self.settings.refresh_ms)
        if getattr(self, "_appupd", None) is not None:
            self._appupd.set_auto_install(
                self.settings.get("app_auto_install", True) is not False)
        theme = self.settings.value("theme") or "dark"
        if theme != getattr(self, "_last_icon_theme", None):
            self._last_icon_theme = theme
            self._clear_icon_cache()

    @Slot(result=str)
    def version(self) -> str:
        return __version__

    @Slot(result=str)
    def appId(self) -> str:
        return APP_ID

    @Slot()
    def _on_app_restart(self) -> None:
        """Nach erfolgreicher Selbst-Aktualisierung geordnet beenden.

        Der neue Prozess wird vom Dienst abgekoppelt gestartet, sobald
        diese Instanz beendet ist – kein doppeltes Fenster, keine Kollision.
        """
        QTimer.singleShot(250, QGuiApplication.quit)

    @Slot(result=str)
    def diagnosticsText(self) -> str:
        """Kopierbarer Hilfe-Text für Support-Anfragen (keine privaten Daten)."""
        lines: list[str] = []

        def add(label: str, fn) -> None:
            try:
                val = fn()
            except Exception:  # noqa: BLE001 – Diagnose darf nie abstürzen
                val = ""
            if val not in ("", None):
                lines.append(f"{label}: {val}")

        def _qt_version() -> str:
            from PySide6.QtCore import qVersion
            return qVersion()

        def _last_check() -> str:
            last = self._set.last_check()
            ts = last.get("ts") if isinstance(last, dict) else 0
            return time.strftime("%d.%m.%Y %H:%M", time.localtime(ts)) if ts else ""

        def _pending() -> str:
            res = getattr(self._upd, "lastResult", None)
            return str(res.get("total", 0)) if isinstance(res, dict) else "unbekannt"

        add("Kernwacht", lambda: __version__)
        add("Python", lambda: sys.version.split()[0])
        add("Qt", _qt_version)
        add("Linux-Distribution", lambda: self._distro_name)
        add("Paketfamilie", lambda: distro_family())
        add("Installationsart", lambda: self._appupd._info.get("mode", ""))
        add("Modulpfad", lambda: str(Path(__file__).resolve()))
        add("Polkit-Richtlinie installiert",
            lambda: "ja" if _polkit_policy_present() else "nein")
        add("Helper verfügbar",
            lambda: "ja" if self._help.helperAvailable() else "nein")
        add("System-Helper veraltet",
            lambda: "ja – sudo-Neuinstallation nötig (siehe install.sh)" if _helper_drift() else "nein")
        add("Hintergrund-Prüfung aktiv",
            lambda: "ja" if self._set.timer_active() else "nein")
        add("Letzte Update-Prüfung", _last_check)
        add("Ausstehende Updates", _pending)
        add("App-Aktualisierung", lambda: self._appupd._info.get("state", ""))
        return "\n".join(lines)

    @Slot(result=bool)
    def copyDiagnostics(self) -> bool:
        """Kopiert den Diagnose-Text in die Zwischenablage."""
        return self.copyText(self.diagnosticsText())

    @Slot(str, result=bool)
    def copyText(self, text: str) -> bool:
        """Kopiert beliebigen Text sicher in die Zwischenablage."""
        try:
            QGuiApplication.clipboard().setText(str(text or ""))
            return True
        except Exception:  # noqa: BLE001
            return False

    @Slot(result=str)
    def polkitInstallCommand(self) -> str:
        """Liefert den exakten sudo-Befehl zur Einrichtung von Helper & Polkit."""
        return (
            "sudo install -m 0755 ~/.local/share/kernwacht/kernwacht-helper /usr/libexec/kernwacht-helper && "
            "sudo install -m 0755 ~/.local/share/kernwacht/kernwacht-helper-update /usr/libexec/kernwacht-helper-update && "
            "sudo install -m 0755 ~/.local/share/kernwacht/kernwacht-helper-manage /usr/libexec/kernwacht-helper-manage && "
            "sudo install -m 0755 ~/.local/share/kernwacht/kernwacht-helper-configure /usr/libexec/kernwacht-helper-configure && "
            "sudo install -m 0644 ~/.local/share/kernwacht/org.kernwacht.policy /usr/share/polkit-1/actions/org.kernwacht.policy"
        )

    @Slot(str, result=bool)
    def openPath(self, path: str) -> bool:
        """Öffnet einen lokalen Ordner sicher im Dateimanager."""
        try:
            p = Path(str(path or "")).expanduser()
            if not p.exists():
                return False
            from PySide6.QtCore import QUrl
            from PySide6.QtGui import QDesktopServices
            return bool(QDesktopServices.openUrl(QUrl.fromLocalFile(str(p))))
        except Exception:  # noqa: BLE001
            return False

    @Slot(str, result=bool)
    def openParentPath(self, path: str) -> bool:
        """Öffnet den übergeordneten Ordner einer Datei im Dateimanager."""
        try:
            p = Path(str(path or "")).expanduser()
            target = p.parent if p.suffix or p.is_file() else p
            if not target.exists():
                return False
            from PySide6.QtCore import QUrl
            from PySide6.QtGui import QDesktopServices
            return bool(QDesktopServices.openUrl(QUrl.fromLocalFile(str(target))))
        except Exception:  # noqa: BLE001
            return False

    @Slot(result=str)
    def autostartDir(self) -> str:
        """Liefert den Benutzer-Autostart-Ordner (~/.config/autostart)."""
        p = Path.home() / ".config" / "autostart"
        p.mkdir(parents=True, exist_ok=True)
        return str(p)

    # --- Versionsverwaltung (Überspringen / Einfrieren / Export / Import) ---
    @Slot(str, str, str, result=bool)
    def skipUpdateVersion(self, key: str, version: str, label: str = "") -> bool:
        return self.skipUpdateVersionWithReason(key, version, label, "", "")

    @Slot(str, str, str, str, str, result=bool)
    def skipUpdateVersionWithReason(self, key: str, version: str, label: str = "",
                                    reason: str = "", source: str = "") -> bool:
        if not str(key or "").strip():
            return False
        version_pins.skip_version(key, version, label, reason=reason, source=source)
        self.pinsChanged.emit()
        return True

    @Slot(str, str, result=bool)
    def holdUpdateItem(self, key: str, label: str = "") -> bool:
        return self.holdUpdateItemWithReason(key, label, "", "")

    @Slot(str, str, str, str, result=bool)
    def holdUpdateItemWithReason(self, key: str, label: str = "",
                                 reason: str = "", source: str = "") -> bool:
        if not str(key or "").strip():
            return False
        version_pins.hold_item(key, label, reason=reason, source=source)
        self.pinsChanged.emit()
        return True

    @Slot(str, result=bool)
    def unpinUpdateItem(self, key: str) -> bool:
        if not str(key or "").strip():
            return False
        version_pins.unpin_item(key)
        self.pinsChanged.emit()
        return True

    @Slot(str, result=bool)
    def clearPins(self, kind: str = "all") -> bool:
        version_pins.clear_pins(kind)
        self.pinsChanged.emit()
        return True

    @Slot(result=str)
    def exportPinsJson(self) -> str:
        return version_pins.export_pins_json()

    @Slot(str, result="QVariant")
    def importPinsJson(self, raw: str) -> dict:
        try:
            res = version_pins.import_pins_json(raw, merge=True)
            self.pinsChanged.emit()
            return {"ok": True, **res}
        except Exception as exc:  # noqa: BLE001
            return {"ok": False, "error": str(exc)}

    @Slot(result="QVariantList")
    def pinnedEntries(self):
        return version_pins.list_entries()

    # --- App-Favoriten, Berechtigungen, Export & Wartung --------------------
    @Slot(str, result=bool)
    def isFavoriteApp(self, appId: str) -> bool:
        return str(appId or "") in self._favorites

    @Slot(str, result=bool)
    def toggleFavoriteApp(self, appId: str) -> bool:
        aid = str(appId or "").strip()
        if not aid:
            return False
        if aid in self._favorites:
            self._favorites.remove(aid)
            now_fav = False
        else:
            self._favorites.append(aid)
            now_fav = True
        save_json(FAVORITES_FILE, self._favorites)
        self.favoritesChanged.emit()
        return now_fav

    @Slot(str, str)
    def fetchFlatpakPermissions(self, appId: str, scope: str = "user") -> None:
        from .backend.util import AsyncTask
        task = AsyncTask(lambda: {
            "app_id": appId,
            "permissions": self.apps.flatpak_permissions(appId, scope),
        })
        self._perm_task = task
        task.signals.done.connect(self.appPermissionsDone.emit)
        task.signals.error.connect(lambda _e: self.appPermissionsDone.emit({"app_id": appId, "permissions": []}))
        task.start()

    @Slot(str, result=int)
    def clearFlatpakCache(self, appId: str) -> int:
        return self.apps.clear_flatpak_cache(appId)

    @Slot(result=bool)
    def copyAppsMarkdown(self) -> bool:
        from .backend.app_manager import format_apps_markdown
        return self.copyText(format_apps_markdown(self.apps.apps))

    @Slot()
    def repairFlatpakUserAsync(self) -> None:
        from .backend.util import AsyncTask
        task = AsyncTask(self.apps.repair_flatpak_user)
        self._maint_task = task
        task.signals.done.connect(lambda ok: self.maintenanceDone.emit(
            "flatpak-repair", bool(ok),
            "Flatpak-Installation erfolgreich geprüft und repariert"
            if ok else "Flatpak-Reparatur fehlgeschlagen"))
        task.signals.error.connect(lambda _e: self.maintenanceDone.emit(
            "flatpak-repair", False, "Flatpak-Reparatur fehlgeschlagen"))
        task.start()

    @Slot()
    def rebuildIconCacheAsync(self) -> None:
        from .backend.util import AsyncTask
        from .backend.util import run as _run

        def _do():
            hicolor = Path.home() / ".local" / "share" / "icons" / "hicolor"
            if hicolor.is_dir():
                _run(["gtk-update-icon-cache", "-f", str(hicolor)], timeout=20)
            self.refreshIcons()
            return True

        task = AsyncTask(_do)
        self._icon_maint_task = task
        task.signals.done.connect(lambda ok: self.maintenanceDone.emit(
            "icon-cache", bool(ok), "Icon-Cache wurde neu aufgebaut"))
        task.signals.error.connect(lambda _e: self.maintenanceDone.emit(
            "icon-cache", False, "Icon-Cache konnte nicht neu aufgebaut werden"))
        task.start()

    @Slot(result=str)
    def clipboardText(self) -> str:
        try:
            return str(QGuiApplication.clipboard().text() or "")
        except Exception:  # noqa: BLE001
            return ""

    # --- QML-Helfer --------------------------------------------------------
    @Slot(result="QVariantList")
    def autostartList(self):
        return self.autostart.list()

    @Slot(str, bool, result=bool)
    def autostartSet(self, sourceFile: str, enabled: bool) -> bool:
        for e in self.autostart.list():
            if e["source_file"] == sourceFile:
                return self.autostart.set_enabled(e, enabled)
        return False

    @Slot()
    def historyTimelineAsync(self):
        """Verlauf asynchron laden (dnf5 history ist zu langsam für die UI)."""
        self.history.timeline_async()

    @Slot(result="QVariantList")
    def powerChoices(self):
        return self.power.choices()

    @Slot(result=str)
    def powerCurrent(self):
        return self.power.current()

    @Slot(str, result=bool)
    def powerSet(self, profile: str) -> bool:
        return self.power.setProfile(profile)

    @Slot(result=bool)
    def powerAvailable(self):
        return self.power.available()

    @Slot(int, result="QVariantList")
    def procsFor(self, limit: int):
        return self.monitor.last_snapshot.get("procs", [])[:limit]

    @Slot(result="QVariantList")
    def appGroups(self):
        """App-Gruppen aus dem letzten Monitor-Snapshot (leer, wenn nie gelaufen)."""
        return self.monitor.last_snapshot.get("app_groups", [])

    @Slot(int, int, result=bool)
    def renice(self, pid: int, nice_val: int) -> bool:
        if pid <= 1 or not (-20 <= nice_val <= 19):
            return False
        try:
            os.setpriority(os.PRIO_PROCESS, pid, nice_val)
            return True
        except (PermissionError, OSError):
            return False

    @Slot(int, bool, result=bool)
    def killProc(self, pid: int, force: bool) -> bool:
        if pid <= 1:
            return False
        try:
            import signal as sig
            os.kill(pid, sig.SIGKILL if force else sig.SIGTERM)
            return True
        except (PermissionError, OSError):
            return False

    # --- App-Start & Deinstall-Vorschau ------------------------------------
    @Slot(str, str, str, result=bool)
    def launchApp(self, source: str, target: str, scope: str) -> bool:
        """Startet eine App abgekoppelt. Nur validierte Ziele."""
        from PySide6.QtCore import QProcess
        if source == "Flatpak":
            if not re.match(r"^[A-Za-z0-9._-]+(\.[A-Za-z0-9._-]+)+$", target):
                return False
            args = ["run"]
            if scope == "system":
                args.append("--system")
            args.append(target)
            return QProcess.startDetached("flatpak", args)[0]
        if not target:
            return False
        p = Path(target)
        if target.endswith(".desktop") and p.is_file():
            if shutil.which("gio"):
                return QProcess.startDetached("gio", ["launch", str(p)])[0]
            if shutil.which("gtk-launch"):
                return QProcess.startDetached("gtk-launch", [p.stem])[0]
        # Fallback: Exec-Zeile bereinigen (%-Platzhalter entfernen)
        try:
            tokens = shlex.split(target)
        except ValueError:
            return False
        cleaned = [t for t in tokens if not re.match(r"^%[fFuUdDnNickvm]$", t)]
        if not cleaned:
            return False
        if cleaned[0] == "env":
            cleaned = cleaned[1:]
            while cleaned and "=" in cleaned[0] and not cleaned[0].startswith("/"):
                cleaned = cleaned[1:]
        if not cleaned:
            return False
        prog = cleaned[0]
        if not prog.startswith("/"):
            resolved = shutil.which(prog)
            if not resolved:
                return False
            prog = resolved
        elif not Path(prog).exists():
            return False
        return QProcess.startDetached(prog, cleaned[1:])[0]

    @Slot("QVariantList", result="QVariant")
    def reclaimProcesses(self, pids) -> dict:
        """Schließt ausgewählte unnötige Benutzerprozesse sauber (SIGTERM)."""
        import signal as sig
        from .backend.util import to_py
        own_pid = os.getpid()
        procs_by_pid = {p.get("pid"): p for p in self.monitor.last_snapshot.get("procs", [])}
        closed = 0
        failed = 0
        freed_bytes = 0
        for raw_pid in to_py(pids) or []:
            try:
                pid = int(raw_pid)
            except (TypeError, ValueError):
                failed += 1
                continue
            proc = procs_by_pid.get(pid)
            if pid <= 100 or pid == own_pid:
                failed += 1
                continue
            if proc is not None and resource_advisor._is_protected_proc(proc, own_pid=own_pid):
                failed += 1
                continue
            try:
                os.kill(pid, sig.SIGTERM)
                closed += 1
                if proc is not None:
                    freed_bytes += int(proc.get("rss", 0) or 0)
            except (PermissionError, OSError):
                failed += 1
        if closed > 0 and self.monitor.isRunning():
            QTimer.singleShot(400, self.monitor._collect)
        return {"closed": closed, "freed_bytes": freed_bytes, "failed": failed}

    @Slot(bool, result=bool)
    def setPasswordlessUpdates(self, enabled: bool) -> bool:
        """Schaltet die Passwortfrei-Regel über den Polkit-Helper ein/aus.

        Der Schalter in der UI zeigt danach den echten Systemzustand.
        """
        if self._help.isRunning() or self._inst.busy:
            return False
        mode = "enable" if enabled else "disable"
        return self._help.start("configure-passwordless", [mode, current_username()])

    @Slot()
    def refreshPasswordless(self) -> None:
        self.passwordlessStateChanged.emit()

    @Slot(str)
    def appsUninstallPreview(self, appId: str) -> None:
        """Asynchrone Deinstall-Vorschau (Größen können dauern)."""
        from .backend.util import AsyncTask
        app = next((a for a in self.apps.apps if a.get("id") == appId), None)
        if app is None:
            self.previewDone.emit({"error": "App nicht gefunden"})
            return
        task = AsyncTask(lambda: self.apps.uninstall_preview(app))
        self._preview_task = task
        task.signals.done.connect(self.previewDone.emit)
        task.signals.error.connect(lambda e: self.previewDone.emit({"error": e}))
        task.start()

    @Slot("QVariantList")
    def appsUninstallPreviewBatch(self, appIds) -> None:
        """Asynchrone Vorschau für mehrere ausgewählte Apps."""
        from .backend.util import AsyncTask, to_py
        ids = set(str(i) for i in (to_py(appIds) or []))
        selected_apps = [a for a in self.apps.apps if a.get("id") in ids]
        if not selected_apps:
            self.batchPreviewDone.emit({"error": "Keine Apps ausgewählt"})
            return
        task = AsyncTask(lambda: self.apps.uninstall_preview_batch(selected_apps))
        self._batch_preview_task = task
        task.signals.done.connect(self.batchPreviewDone.emit)
        task.signals.error.connect(lambda e: self.batchPreviewDone.emit({"error": e}))
        task.start()


def main() -> int:
    os.environ.setdefault("QQC2_STYLE", "Basic")
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    QCoreApplication.setOrganizationName(APP_NAME)
    QCoreApplication.setApplicationName(APP_NAME)
    QCoreApplication.setApplicationVersion(__version__)

    app = QGuiApplication(sys.argv)
    app.setDesktopFileName(APP_ID)
    app.setApplicationDisplayName(APP_NAME)
    icon_path = Path(__file__).resolve().parent / "data" / "kernwacht.svg"
    if icon_path.is_file():
        app.setWindowIcon(QIcon(str(icon_path)))

    backend = Backend()

    # QML-Pfad + Theme-Singleton registrieren
    qml_dir = Path(__file__).resolve().parent / "qml"
    engine = QQmlApplicationEngine()
    engine.addImportPath(str(qml_dir))
    engine.rootContext().setContextProperty("backend", backend)
    engine.load(str(qml_dir / "Main.qml"))
    if not engine.rootObjects():
        print("QML konnte nicht geladen werden.", file=sys.stderr)
        return 1

    # Hintergrund-Check-Timer beim Start sicherstellen
    backend.settings.apply_background_check()
    # Beim Start automatisch nach Updates suchen (einstellbar, Standard: ein)
    if backend.settings.get("auto_check", True) is not False:
        last = backend.settings.last_check()
        age_h = (time.time() - last.get("ts", 0)) / 3600 if last else 999
        backend.updates.check_async(age_h > 4)
    # Eigene neue Kernwacht-Version suchen (gedrosselt, Installation nur per Klick)
    if backend.settings.get("app_updates_enabled", True) is not False:
        backend.appUpdate.check_async(False)
    app.aboutToQuit.connect(backend.shutdown)

    return app.exec()


if __name__ == "__main__":
    raise SystemExit(main())