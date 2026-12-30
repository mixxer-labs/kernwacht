"""Leistungsmodus über KDEs nativen D-Bus (org.kde.Solid.PowerManagement)
mit automatischem Fallback auf powerprofilesctl (GNOME, Hyprland, Sway u. a.).
"""
from __future__ import annotations

import shutil
import subprocess

from PySide6.QtCore import QObject, Signal, Slot
from PySide6.QtDBus import QDBusConnection, QDBusInterface, QDBusMessage


def _reply_ok(reply) -> bool:
    """QDBusMessage hat kein isValid – nur ein sauberer Antwort-Typ zählt."""
    try:
        return reply.type() == QDBusMessage.MessageType.ReplyMessage
    except AttributeError:
        return False

SERVICE = "org.kde.Solid.PowerManagement"
PATH = "/org/kde/Solid/PowerManagement/Actions/PowerProfile"
_VALID_PROFILES = ("power-saver", "balanced", "performance")

_LABELS = {
    "power-saver": "Energiesparen",
    "balanced": "Ausbalanciert",
    "performance": "Leistung",
}


class PowerService(QObject):
    profileChanged = Signal(str)
    availableChanged = Signal(bool)

    def __init__(self, parent=None):
        super().__init__(parent)
        bus = QDBusConnection.sessionBus()
        self._iface = QDBusInterface(
            SERVICE, PATH,
            "org.kde.Solid.PowerManagement.Actions.PowerProfile",
            bus, self) if bus.isConnected() else None
        self._dbus_available = self._iface is not None and self._iface.isValid()
        self._cli_bin = None if self._dbus_available else shutil.which("powerprofilesctl")
        self._available = self._dbus_available or bool(self._cli_bin)
        if self._dbus_available:
            try:
                self._iface.call("configuredProfileChanged")  # noop, nur Validierung
            except Exception:  # noqa: BLE001
                pass

    @Slot(result=bool)
    def available(self) -> bool:
        return self._available

    @Slot(result="QStringList")
    def choices(self) -> list:
        cached = getattr(self, "_choices_cache", None)
        if cached is not None:
            return list(cached)
        if not self._available:
            return []
        if self._dbus_available:
            reply = self._iface.call("profileChoices")
            if _reply_ok(reply):
                result = list(reply.arguments()[0])
                self._choices_cache = result
                return list(result)
            return []
        if self._cli_bin:
            try:
                r = subprocess.run([self._cli_bin, "list"], capture_output=True, text=True,
                                   timeout=5, check=False)
                if r.returncode == 0:
                    found = [p for p in _VALID_PROFILES if f"{p}:" in r.stdout]
                    if found:
                        self._choices_cache = found
                        return list(found)
            except (OSError, subprocess.TimeoutExpired):
                pass
        return []

    @Slot(result=str)
    def current(self) -> str:
        if not self._available:
            return ""
        if self._dbus_available:
            reply = self._iface.call("currentProfile")
            if _reply_ok(reply):
                return str(reply.arguments()[0])
            return ""
        if self._cli_bin:
            try:
                r = subprocess.run([self._cli_bin, "get"], capture_output=True, text=True,
                                   timeout=5, check=False)
                if r.returncode == 0:
                    return r.stdout.strip()
            except (OSError, subprocess.TimeoutExpired):
                pass
        return ""

    @Slot(result=str)
    def currentLabel(self) -> str:
        cur = self.current()
        return _LABELS.get(cur, cur or "Unbekannt")

    @Slot(str, result=bool)
    def setProfile(self, profile: str) -> bool:
        if not self._available or profile not in _VALID_PROFILES:
            return False
        if self._dbus_available:
            reply = self._iface.call("setProfile", profile)
            ok = _reply_ok(reply)
        elif self._cli_bin:
            try:
                r = subprocess.run([self._cli_bin, "set", profile], capture_output=True,
                                   text=True, timeout=5, check=False)
                ok = r.returncode == 0
            except (OSError, subprocess.TimeoutExpired):
                ok = False
        else:
            ok = False
        if ok:
            self.profileChanged.emit(profile)
        return ok

    @staticmethod
    def label(profile: str) -> str:
        return _LABELS.get(profile, profile)