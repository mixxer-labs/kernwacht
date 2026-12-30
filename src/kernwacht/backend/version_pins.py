"""Benutzerlokale Versionsverwaltung: Updates überspringen, Apps pausieren,
Begründungen speichern sowie Export/Import von Pin-Regeln.

Speichert unter ~/.local/state/kernwacht/pinned.json (ohne Root, jederzeit
umkehrbar). Vollständig abwärtskompatibel zum Format aus v4/v5.
"""
from __future__ import annotations

import json
import time
from pathlib import Path

from .util import STATE_DIR, ensure_dirs, load_json, save_json

PIN_FILE = STATE_DIR / "pinned.json"


def _empty() -> dict:
    return {"skipped": {}, "held": {}, "meta": {}}


def _normalize(data) -> dict:
    if not isinstance(data, dict):
        return _empty()
    skipped = data.get("skipped") if isinstance(data.get("skipped"), dict) else {}
    held = data.get("held") if isinstance(data.get("held"), dict) else {}
    meta_raw = data.get("meta") if isinstance(data.get("meta"), dict) else {}
    meta: dict[str, dict] = {}
    for k, v in meta_raw.items():
        ks = str(k).strip()
        if not ks or not isinstance(v, dict):
            continue
        meta[ks] = {
            "label": str(v.get("label") or "").strip(),
            "reason": str(v.get("reason") or "").strip(),
            "source": str(v.get("source") or "").strip(),
            "pinned_at": int(v.get("pinned_at") or 0),
        }
    return {
        "skipped": {str(k): str(v) for k, v in skipped.items() if str(k).strip()},
        "held": {str(k): str(v) for k, v in held.items() if str(k).strip()},
        "meta": meta,
    }


def _guess_source(key: str) -> str:
    if ":" in key:
        return key.split(":", 1)[0]
    return "system"


def load_pins(path: Path | None = None) -> dict:
    p = Path(path) if path else PIN_FILE
    return _normalize(load_json(p, _empty()))


def save_pins(data: dict, path: Path | None = None) -> None:
    p = Path(path) if path else PIN_FILE
    ensure_dirs()
    save_json(p, _normalize(data))


def item_pin_key(item: dict) -> str:
    """Stabiler Schlüssel für ein Update-Item über mehrere Prüfungen hinweg."""
    if not isinstance(item, dict):
        return ""
    if item.get("id"):
        return str(item["id"])
    src = str(item.get("source") or "").strip().lower()
    if item.get("ref"):
        return f"flatpak-runtime:{item.get('scope', 'user')}:{item['ref']}"
    if item.get("app_id"):
        return f"flatpak:{item.get('scope', 'user')}:{item['app_id']}"
    name = str(item.get("name") or "").strip()
    if not name:
        return ""
    return f"{src}:{name}" if src else f"pkg:{name}"


def item_pin_version(item: dict) -> str:
    if not isinstance(item, dict):
        return ""
    return str(item.get("version") or item.get("release") or item.get("build") or "").strip()


def skip_version(key: str, version: str, label: str = "", reason: str = "",
                 source: str = "", path: Path | None = None) -> dict:
    key = str(key or "").strip()
    ver = str(version or "").strip()
    data = load_pins(path)
    if not key:
        return data
    if ver:
        data["skipped"][key] = ver
    else:
        data["held"][key] = label or key
    data["meta"][key] = {
        "label": str(label or key).strip(),
        "reason": str(reason or "").strip(),
        "source": str(source or _guess_source(key)).strip(),
        "pinned_at": int(time.time()),
    }
    save_pins(data, path)
    return data


def hold_item(key: str, label: str = "", reason: str = "", source: str = "",
              path: Path | None = None) -> dict:
    key = str(key or "").strip()
    data = load_pins(path)
    if not key:
        return data
    data["held"][key] = str(label or key).strip()
    data["skipped"].pop(key, None)
    data["meta"][key] = {
        "label": str(label or key).strip(),
        "reason": str(reason or "").strip(),
        "source": str(source or _guess_source(key)).strip(),
        "pinned_at": int(time.time()),
    }
    save_pins(data, path)
    return data


def unpin_item(key: str, path: Path | None = None) -> dict:
    key = str(key or "").strip()
    data = load_pins(path)
    data["skipped"].pop(key, None)
    data["held"].pop(key, None)
    data["meta"].pop(key, None)
    save_pins(data, path)
    return data


def clear_pins(kind: str = "all", path: Path | None = None) -> dict:
    """Entfernt 'all' | 'skipped' | 'held' Pin-Regeln."""
    data = load_pins(path)
    if kind in ("all", "skipped"):
        for k in list(data["skipped"].keys()):
            data["meta"].pop(k, None)
        data["skipped"] = {}
    if kind in ("all", "held"):
        for k in list(data["held"].keys()):
            data["meta"].pop(k, None)
        data["held"] = {}
    save_pins(data, path)
    return data


def list_entries(path: Path | None = None) -> list[dict]:
    """Liefert angereicherte Pin-Einträge für das Version-Center."""
    pins = load_pins(path)
    meta = pins.get("meta", {})
    out: list[dict] = []
    for key, label in sorted(pins.get("held", {}).items()):
        m = meta.get(key, {})
        out.append({
            "key": key,
            "label": m.get("label") or label or key,
            "version": "",
            "reason": "held",
            "note": m.get("reason", ""),
            "source": m.get("source") or _guess_source(key),
            "pinned_at": int(m.get("pinned_at") or 0),
        })
    for key, ver in sorted(pins.get("skipped", {}).items()):
        m = meta.get(key, {})
        out.append({
            "key": key,
            "label": m.get("label") or key,
            "version": ver,
            "reason": "skipped",
            "note": m.get("reason", ""),
            "source": m.get("source") or _guess_source(key),
            "pinned_at": int(m.get("pinned_at") or 0),
        })
    out.sort(key=lambda e: (-e["pinned_at"], e["label"].lower()))
    return out


def export_pins_json(path: Path | None = None) -> str:
    return json.dumps(load_pins(path), ensure_ascii=False, indent=2)


def import_pins_json(raw_json: str, merge: bool = True,
                     path: Path | None = None) -> dict:
    """Importiert Pin-Regeln aus JSON. Gibt Statistiken zurück."""
    parsed = json.loads(raw_json)
    incoming = _normalize(parsed)
    target = load_pins(path) if merge else _empty()
    target["skipped"].update(incoming["skipped"])
    target["held"].update(incoming["held"])
    target["meta"].update(incoming["meta"])
    save_pins(target, path)
    return {
        "imported_skipped": len(incoming["skipped"]),
        "imported_held": len(incoming["held"]),
        "total": len(target["skipped"]) + len(target["held"]),
    }


def is_pinned(item: dict, pins: dict | None = None) -> tuple[bool, str]:
    """Gibt (pinned, reason) zurück: reason ist 'held' | 'skipped' | ''."""
    pins = _normalize(pins if pins is not None else load_pins())
    key = item_pin_key(item)
    if not key:
        return (False, "")
    if key in pins["held"]:
        return (True, "held")
    ver = item_pin_version(item)
    skipped_ver = pins["skipped"].get(key)
    if skipped_ver and (not ver or skipped_ver == ver):
        return (True, "skipped")
    return (False, "")


def apply_pins(items: list[dict], pins: dict | None = None) -> tuple[list[dict], list[dict]]:
    """Teilt eine Item-Liste in (aktiv, pausiert/übersprungen)."""
    pins = _normalize(pins if pins is not None else load_pins())
    active: list[dict] = []
    pinned: list[dict] = []
    for raw in items or []:
        it = dict(raw)
        key = item_pin_key(it)
        flag, reason = is_pinned(it, pins)
        it["pin_key"] = key
        if flag:
            it["pinned"] = True
            it["pin_reason"] = reason
            pinned.append(it)
        else:
            it["pinned"] = False
            it["pin_reason"] = ""
            active.append(it)
    return active, pinned
