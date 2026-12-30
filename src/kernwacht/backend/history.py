"""Update-Verlauf: System-Paketmanager (DNF5, apt, pacman) + eigene Ereignis-Logs."""
from __future__ import annotations

import json
import re
from datetime import datetime
from pathlib import Path

from PySide6.QtCore import QObject, Signal

from .util import UPDATE_LOG, distro_family, run, system_pm_label

HOME = Path.home()


_DNF5_ROW_RE = re.compile(
    r"^\s*(\d+)\s+(.+?)\s+(\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2})\s+([A-Za-z,\s]+?)\s+(\d+)\s*$"
)


def parse_dnf5_history(text: str) -> list[dict]:
    """Zerlegt `dnf5 history list` in Transaktionen.

    Unterstützt sowohl das moderne dnf5-Tabellenformat:
      '91 dnf upgrade --refresh --assume 2026-12-06 06:51:14 E, I, U  26'
    als auch das ältere Pipe-Format:
      '12 | 01.12.2026 10:33 | Upgrade | glibc-2.42-...'
    """
    items = []
    for line in text.splitlines():
        if "|" in line:
            parts = [p.strip() for p in line.split("|")]
            if len(parts) >= 3 and parts[0].isdigit():
                items.append({
                    "id": int(parts[0]),
                    "date": parts[1],
                    "action": parts[2],
                    "detail": parts[3] if len(parts) > 3 else "",
                    "count": 0,
                })
            continue
        m = _DNF5_ROW_RE.match(line)
        if m:
            items.append({
                "id": int(m.group(1)),
                "date": m.group(3).strip(),
                "action": m.group(4).strip(),
                "detail": m.group(2).strip(),
                "count": int(m.group(5)),
            })
    return items


def parse_apt_history(text: str) -> list[dict]:
    """Zerlegt /var/log/apt/history.log in Transaktionen (Debian/Ubuntu)."""
    items = []
    block: dict[str, str] = {}
    for line in (text or "").splitlines() + [""]:
        s = line.strip()
        if not s:
            if block.get("Start-Date") and block.get("Commandline"):
                cmd = block["Commandline"]
                action = "Upgrade" if "upgrade" in cmd.lower() else (
                    "Remove" if any(w in cmd.lower() for w in ("remove", "purge")) else "Install")
                pkgs = block.get(action, "")
                count = len([p for p in pkgs.split("),") if p.strip()]) if pkgs else 0
                items.append({
                    "date": block["Start-Date"],
                    "action": action,
                    "detail": cmd[:120],
                    "count": count,
                })
            block = {}
            continue
        if ":" in s:
            k, _, v = s.partition(":")
            block[k.strip()] = v.strip()
    return list(reversed(items))


def parse_pacman_history(text: str) -> list[dict]:
    """Zerlegt /var/log/pacman.log in Transaktionen (Arch Linux)."""
    items = []
    pat = re.compile(r"^\[(\d{4}-\d{2}-\d{2})T(\d{2}:\d{2}:\d{2})[^\]]*\]\s+\[ALPM\]\s+(upgraded|installed|removed)\s+(.+)$")
    for line in (text or "").splitlines():
        m = pat.match(line.strip())
        if not m:
            continue
        verb = {"upgraded": "Upgrade", "installed": "Install", "removed": "Erase"}[m.group(3)]
        items.append({
            "date": f"{m.group(1)} {m.group(2)}",
            "action": verb,
            "detail": m.group(4).strip()[:120],
            "count": 1,
        })
    return list(reversed(items))


def read_own_log(limit: int = 80) -> list[dict]:
    out = []
    try:
        lines = UPDATE_LOG.read_text(encoding="utf-8").splitlines()
        for line in lines[-limit:][::-1]:
            try:
                out.append(json.loads(line))
            except ValueError:
                continue
    except OSError:
        pass
    return out


_DNF_ACTION_TITLES = {
    "Install": "Pakete installiert",
    "I": "Pakete installiert",
    "Upgrade": "Updates installiert",
    "U": "Updates installiert",
    "Erase": "Pakete entfernt",
    "Remove": "Pakete entfernt",
    "E": "Pakete entfernt",
    "Reinstall": "Pakete neu installiert",
    "R": "Pakete neu installiert",
    "Downgrade": "Pakete zurückgestuft",
    "D": "Pakete zurückgestuft",
}

_OWN_LOG_TITLES = {
    "dnf-clean-packages": "Paket-Cache geleert",
    "dnf-autoremove": "Unbenutzte Pakete entfernt",
    "dnf-remove": "App-Paket entfernt",
    "journal-vacuum": "Systemprotokolle bereinigt",
    "trash": "Papierkorb geleert",
    "flatpak_unused": "Verwaiste Flatpak-Laufzeiten entfernt",
    "flatpak_uninstall": "Flatpak-App entfernt",
    "flatpak_install": "Flatpak-App installiert",
    "dnf-install": "Systempaket installiert",
    "service-restart": "Systemdienst neu gestartet",
    "rm": "App-Reste entfernt",
    "Aufräumen": "Unbenutzte Pakete entfernt",
}


class HistoryService(QObject):
    timelineDone = Signal("QVariant")

    def timeline_async(self) -> None:
        """Lädt den Verlauf im Hintergrund (dnf5 history dauert zu lange für die UI)."""
        from .util import AsyncTask
        task = AsyncTask(self.timeline)
        task.signals.done.connect(self.timelineDone.emit)
        task.signals.error.connect(lambda _e: self.timelineDone.emit([]))
        self._timeline_task = task
        task.start()

    def timeline(self) -> list[dict]:
        """Vereinigte Timeline über alle Paketmanager (neueste zuerst)."""
        events = []
        fam = distro_family()
        pm_txs: list[dict] = []
        try:
            if fam == "apt":
                p = Path("/var/log/apt/history.log")
                if p.is_file():
                    pm_txs = parse_apt_history(p.read_text(encoding="utf-8", errors="replace"))[:40]
            elif fam == "pacman":
                p = Path("/var/log/pacman.log")
                if p.is_file():
                    pm_txs = parse_pacman_history(p.read_text(encoding="utf-8", errors="replace"))[:40]
            elif fam == "dnf":
                r = run(["dnf5", "history", "list"], timeout=60)
                if r.returncode == 0:
                    pm_txs = parse_dnf5_history(r.stdout)[:40]
        except Exception:  # noqa: BLE001
            pm_txs = []

        for tx in pm_txs:
            ts = self._parse_date(tx["date"])
            disp_date = datetime.fromtimestamp(ts).strftime("%d.%m.%Y %H:%M") if ts else tx["date"]
            action = tx["action"]
            title = _DNF_ACTION_TITLES.get(action)
            if not title:
                codes = [c.strip() for c in action.split(",") if c.strip()]
                if "U" in codes:
                    title = "Systempakete aktualisiert"
                elif "I" in codes:
                    title = "Pakete installiert"
                elif "E" in codes:
                    title = "Pakete entfernt"
                else:
                    title = f"Aktion: {action}"
            events.append({
                "ts": ts,
                "date": disp_date,
                "kind": system_pm_label(),
                "source_type": "system",
                "title": title,
                "count": tx.get("count", 0),
                "detail": tx["detail"][:120],
            })
        for e in read_own_log():
            ts = e.get("ts", 0)
            src = e.get("source", "Unbekannt")
            title = e.get("title") or _OWN_LOG_TITLES.get(src, f"{src} aktualisiert")
            events.append({
                "ts": ts,
                "date": datetime.fromtimestamp(ts).strftime("%d.%m.%Y %H:%M") if ts else "–",
                "kind": "Kernwacht",
                "source_type": "kernwacht",
                "title": title,
                "count": e.get("count", 0),
                "detail": e.get("detail", ""),
            })
        events.sort(key=lambda e: -(e.get("ts") or 0))
        return events[:100]

    @staticmethod
    def _parse_date(s: str) -> int:
        for fmt in ("%Y-%m-%d %H:%M:%S", "%d.%m.%Y %H:%M"):
            try:
                return int(datetime.strptime(s, fmt).timestamp())
            except ValueError:
                continue
        return 0