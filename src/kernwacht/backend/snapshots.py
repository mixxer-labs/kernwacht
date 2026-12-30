"""System- & Paket-Snapshots (Versionshistorie + exakter Diff).

Erfasst den installierten Software-Stand (Flatpak-Apps, Systempakete,
Kernwacht-Version, Kernel, Pin-Regeln) als kompakte JSON-Datei unter
~/.local/state/kernwacht/snapshots/ – ohne Root-Rechte.

Dadurch lässt sich jederzeit exakt vergleichen, welche Apps oder Pakete
seit einem früheren Zeitpunkt neu installiert, aktualisiert oder entfernt
wurden.
"""
from __future__ import annotations

import json
import os
import re
import time
from datetime import datetime
from pathlib import Path

from .util import (STATE_DIR, AsyncTask, QObject, Signal, Slot,
                   distro_family, distro_pretty_name, run, save_json)

SNAPSHOT_DIR = STATE_DIR / "snapshots"
MAX_SNAPSHOTS = 30
_ID_RE = re.compile(r"^[0-9]{10,14}(?:-[a-z0-9]+)?$")


def _safe_snapshot_path(snap_id: str, base: Path | None = None) -> Path | None:
    sid = str(snap_id or "").strip()
    if not _ID_RE.match(sid):
        return None
    d = Path(base) if base else SNAPSHOT_DIR
    return d / f"{sid}.json"


def _collect_flatpaks() -> dict[str, str]:
    out: dict[str, str] = {}
    for scope in ("user", "system"):
        try:
            r = run(["flatpak", "list", "--app", f"--{scope}",
                     "--columns=application,version"], timeout=30)
            if r.returncode != 0:
                continue
            for line in r.stdout.splitlines():
                parts = line.split("\t")
                if len(parts) >= 1 and parts[0].strip():
                    aid = parts[0].strip()
                    ver = parts[1].strip() if len(parts) > 1 else ""
                    out[f"flatpak:{scope}:{aid}"] = ver
        except Exception:  # noqa: BLE001
            continue
    return out


def _collect_system_pkgs() -> dict[str, str]:
    fam = distro_family()
    out: dict[str, str] = {}
    try:
        if fam in ("dnf", "zypper"):
            r = run(["rpm", "-qa", "--qf", "%{NAME}\t%{EVR}\n"], timeout=45)
            if r.returncode == 0:
                for line in r.stdout.splitlines():
                    p = line.split("\t")
                    if len(p) == 2 and p[0].strip():
                        out[p[0].strip()] = p[1].strip()
        elif fam == "apt":
            r = run(["dpkg-query", "-W", "-f=${Package}\t${Version}\n"], timeout=45)
            if r.returncode == 0:
                for line in r.stdout.splitlines():
                    p = line.split("\t")
                    if len(p) == 2 and p[0].strip():
                        out[p[0].strip()] = p[1].strip()
        elif fam == "pacman":
            r = run(["pacman", "-Q"], timeout=45)
            if r.returncode == 0:
                for line in r.stdout.splitlines():
                    p = line.split()
                    if len(p) >= 2:
                        out[p[0]] = p[1]
    except Exception:  # noqa: BLE001
        pass
    return out


def create_snapshot(label: str = "", trigger: str = "manual",
                    base_dir: Path | None = None,
                    packages: dict[str, str] | None = None,
                    flatpaks: dict[str, str] | None = None,
                    kernwacht_version: str | None = None) -> dict:
    """Erzeugt einen neuen Snapshot und räumt ältere (> MAX_SNAPSHOTS) auf."""
    from .. import __version__ as _ver
    from .version_pins import load_pins

    d = Path(base_dir) if base_dir else SNAPSHOT_DIR
    d.mkdir(parents=True, exist_ok=True)
    ts = int(time.time())
    sid = f"{ts}-{trigger[:8]}" if re.fullmatch(r"[a-z0-9]+", trigger[:8]) else str(ts)
    pkgs = dict(packages) if packages is not None else _collect_system_pkgs()
    fps = dict(flatpaks) if flatpaks is not None else _collect_flatpaks()
    snap = {
        "id": sid,
        "ts": ts,
        "date": datetime.fromtimestamp(ts).strftime("%d.%m.%Y %H:%M"),
        "label": str(label or ("Vor Update" if trigger == "preupdate" else "Manueller Snapshot")).strip(),
        "trigger": str(trigger or "manual"),
        "kernwacht_version": kernwacht_version or _ver,
        "kernel": os.uname().release,
        "distro": distro_pretty_name(),
        "pkg_count": len(pkgs),
        "flatpak_count": len(fps),
        "packages": pkgs,
        "flatpaks": fps,
        "pins_count": len(load_pins().get("held", {})) + len(load_pins().get("skipped", {})),
    }
    save_json(d / f"{sid}.json", snap)
    _prune_snapshots(d)
    return {k: v for k, v in snap.items() if k not in ("packages", "flatpaks")}


def _prune_snapshots(d: Path) -> None:
    files = sorted(d.glob("*.json"), reverse=True)
    for old in files[MAX_SNAPSHOTS:]:
        try:
            old.unlink(missing_ok=True)
        except OSError:
            pass


def list_snapshots(base_dir: Path | None = None) -> list[dict]:
    """Metadaten aller gespeicherten Snapshots (neueste zuerst)."""
    d = Path(base_dir) if base_dir else SNAPSHOT_DIR
    if not d.is_dir():
        return []
    out: list[dict] = []
    for f in sorted(d.glob("*.json"), reverse=True):
        try:
            data = json.loads(f.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        if not isinstance(data, dict) or not data.get("id"):
            continue
        out.append({
            "id": str(data["id"]),
            "ts": int(data.get("ts") or 0),
            "date": str(data.get("date") or ""),
            "label": str(data.get("label") or "Snapshot"),
            "trigger": str(data.get("trigger") or "manual"),
            "kernwacht_version": str(data.get("kernwacht_version") or ""),
            "kernel": str(data.get("kernel") or ""),
            "distro": str(data.get("distro") or ""),
            "pkg_count": int(data.get("pkg_count") or len(data.get("packages") or {})),
            "flatpak_count": int(data.get("flatpak_count") or len(data.get("flatpaks") or {})),
            "pins_count": int(data.get("pins_count") or 0),
        })
    out.sort(key=lambda s: -s["ts"])
    return out


def load_snapshot(snap_id: str, base_dir: Path | None = None) -> dict | None:
    p = _safe_snapshot_path(snap_id, base_dir)
    if p is None or not p.is_file():
        return None
    try:
        data = json.loads(p.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else None
    except (OSError, ValueError):
        return None


def delete_snapshot(snap_id: str, base_dir: Path | None = None) -> bool:
    p = _safe_snapshot_path(snap_id, base_dir)
    if p is None or not p.is_file():
        return False
    try:
        p.unlink()
        return True
    except OSError:
        return False


def diff_snapshots(older: dict, newer: dict) -> dict:
    """Vergleicht zwei Snapshots und gibt hinzugefügte, aktualisierte und
    entfernte Pakete/Flatpaks zurück."""
    def _diff_map(a: dict, b: dict, kind: str) -> tuple[list[dict], list[dict], list[dict]]:
        added, upgraded, removed = [], [], []
        keys_a, keys_b = set(a.keys()), set(b.keys())
        for k in sorted(keys_b - keys_a):
            added.append({"name": k, "kind": kind, "old": "", "new": str(b[k])})
        for k in sorted(keys_a - keys_b):
            removed.append({"name": k, "kind": kind, "old": str(a[k]), "new": ""})
        for k in sorted(keys_a & keys_b):
            va, vb = str(a[k]), str(b[k])
            if va != vb:
                upgraded.append({"name": k, "kind": kind, "old": va, "new": vb})
        return added, upgraded, removed

    fp_add, fp_upd, fp_rem = _diff_map(
        older.get("flatpaks") or {}, newer.get("flatpaks") or {}, "Flatpak")
    pk_add, pk_upd, pk_rem = _diff_map(
        older.get("packages") or {}, newer.get("packages") or {}, "System")

    return {
        "from_label": str(older.get("label") or older.get("date") or ""),
        "to_label": str(newer.get("label") or newer.get("date") or ""),
        "from_date": str(older.get("date") or ""),
        "to_date": str(newer.get("date") or ""),
        "kernel_changed": str(older.get("kernel") or "") != str(newer.get("kernel") or ""),
        "old_kernel": str(older.get("kernel") or ""),
        "new_kernel": str(newer.get("kernel") or ""),
        "added": fp_add + pk_add,
        "upgraded": fp_upd + pk_upd,
        "removed": fp_rem + pk_rem,
        "counts": {
            "added": len(fp_add) + len(pk_add),
            "upgraded": len(fp_upd) + len(pk_upd),
            "removed": len(fp_rem) + len(pk_rem),
        },
    }


class SnapshotService(QObject):
    """QML-Dienst für Snapshots und Versions-Vergleiche."""

    snapshotsChanged = Signal()
    snapshotCreated = Signal("QVariant")
    diffReady = Signal("QVariant")

    def __init__(self, parent=None, base_dir: Path | None = None):
        super().__init__(parent)
        self._base_dir = Path(base_dir) if base_dir else SNAPSHOT_DIR
        self._busy = False
        self._task = None

    @Slot(result="QVariantList")
    def listAll(self):
        return list_snapshots(self._base_dir)

    @Slot(str, str)
    def createAsync(self, label: str = "", trigger: str = "manual") -> None:
        if self._busy:
            return
        self._busy = True
        task = AsyncTask(lambda: create_snapshot(label=label, trigger=trigger,
                                                 base_dir=self._base_dir))
        task.signals.done.connect(self._on_created)
        task.signals.error.connect(self._on_create_err)
        self._task = task
        task.start()

    @Slot(object)
    def _on_created(self, meta) -> None:
        self._busy = False
        self.snapshotsChanged.emit()
        self.snapshotCreated.emit(meta)

    @Slot(str)
    def _on_create_err(self, _msg: str) -> None:
        self._busy = False
        self.snapshotCreated.emit({"error": "Snapshot konnte nicht erstellt werden."})

    @Slot(str, result=bool)
    def deleteById(self, snap_id: str) -> bool:
        ok = delete_snapshot(snap_id, self._base_dir)
        if ok:
            self.snapshotsChanged.emit()
        return ok

    @Slot(str, str)
    def compareAsync(self, older_id: str, newer_id: str) -> None:
        def _do():
            a = load_snapshot(older_id, self._base_dir)
            b = load_snapshot(newer_id, self._base_dir)
            if not a or not b:
                return {"error": "Mindestens ein Snapshot konnte nicht geladen werden."}
            if int(a.get("ts") or 0) > int(b.get("ts") or 0):
                a, b = b, a
            return diff_snapshots(a, b)

        task = AsyncTask(_do)
        task.signals.done.connect(self.diffReady.emit)
        task.signals.error.connect(lambda e: self.diffReady.emit({"error": e}))
        self._diff_task = task
        task.start()
